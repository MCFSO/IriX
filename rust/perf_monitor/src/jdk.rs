//! JDK 工具定位与无 shell 的子进程执行。
//!
//! 采集只调用目标 Java 进程同目录（或用户实例指定的 JDK）里的 `jcmd` / `jfr` /
//! `jstat`。所有参数都作为独立 argv 传递，不经过 cmd/PowerShell，也没有命令拼接。

use crate::{ApiError, ApiResult};
use serde_json::{json, Value};
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitStatus, Stdio};
use std::sync::mpsc::{self, Receiver, TryRecvError};
use std::time::{Duration, Instant};

#[derive(Debug)]
pub struct ToolOutput {
    pub success: bool,
    pub stdout: String,
    pub stderr: String,
}

fn is_echild(error: &std::io::Error) -> bool {
    #[cfg(unix)]
    {
        error.raw_os_error() == Some(libc::ECHILD)
    }
    #[cfg(not(unix))]
    {
        let _ = error;
        false
    }
}

impl ToolOutput {
    pub fn error_summary(&self) -> String {
        let stdout = self.stdout.trim();
        let stderr = self.stderr.trim();
        let detail = if !stderr.is_empty() { stderr } else { stdout };
        let detail = detail.replace(['\r', '\n'], " ");
        let detail = detail.trim();
        if detail.is_empty() {
            return String::new();
        }
        detail.chars().take(500).collect()
    }
}

fn hidden_command(program: &Path) -> Command {
    let mut command = Command::new(program);
    command
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        // CREATE_NO_WINDOW：从 GUI 进程调用控制台工具时不闪烁黑框。
        command.creation_flags(0x0800_0000);
    }
    command
}

fn spawn_reader(mut reader: impl Read + Send + 'static) -> Receiver<Vec<u8>> {
    let (sender, receiver) = mpsc::channel();
    std::thread::spawn(move || {
        let mut bytes = Vec::new();
        let _ = reader.read_to_end(&mut bytes);
        let _ = sender.send(bytes);
    });
    receiver
}

fn poll_reader(receiver: &Receiver<Vec<u8>>) -> Option<Vec<u8>> {
    match receiver.try_recv() {
        Ok(bytes) => Some(bytes),
        Err(TryRecvError::Empty) => None,
        // 读取线程异常退出：按空输出处理，避免永久等待。
        Err(TryRecvError::Disconnected) => Some(Vec::new()),
    }
}

/// 执行 JDK 工具并强制超时。stdout/stderr 各用线程消费，避免管道写满时死锁。
///
/// 同进程内若有运行时（如 Dart VM）通过全局 SIGCHLD 处理器回收子进程，
/// `try_wait` 会返回 `ECHILD`（退出状态不可得）。此时改为只等待输出管道 EOF，
/// 由调用方依据输出内容判断结果；超时约束在两种路径下都保持生效。
pub fn run_tool(program: &Path, args: &[String], timeout: Duration) -> ApiResult<ToolOutput> {
    let mut child = hidden_command(program).args(args).spawn().map_err(|e| {
        ApiError::new(
            "tool_failed",
            format!("无法启动 {}：{e}", program.display()),
        )
    })?;
    let stdout = child
        .stdout
        .take()
        .map(spawn_reader)
        .ok_or_else(|| ApiError::new("tool_failed", "无法读取 JDK 工具输出"))?;
    let stderr = child
        .stderr
        .take()
        .map(spawn_reader)
        .ok_or_else(|| ApiError::new("tool_failed", "无法读取 JDK 工具错误输出"))?;
    let deadline = Instant::now() + timeout;
    let mut status: Option<ExitStatus> = None;
    let mut status_known = false;
    let mut stdout_bytes: Option<Vec<u8>> = None;
    let mut stderr_bytes: Option<Vec<u8>> = None;
    loop {
        if !status_known {
            match child.try_wait() {
                Ok(Some(exit)) => {
                    status = Some(exit);
                    status_known = true;
                }
                Ok(None) => {}
                Err(e) if is_echild(&e) => {
                    // 子进程已被外部回收，退出状态不可得；继续等输出管道 EOF。
                    status_known = true;
                }
                Err(e) => {
                    let _ = child.kill();
                    let _ = child.wait();
                    return Err(ApiError::new(
                        "tool_failed",
                        format!("等待 {} 时失败：{e}", program.display()),
                    ));
                }
            }
        }
        if stdout_bytes.is_none() {
            stdout_bytes = poll_reader(&stdout);
        }
        if stderr_bytes.is_none() {
            stderr_bytes = poll_reader(&stderr);
        }
        if status_known && stdout_bytes.is_some() && stderr_bytes.is_some() {
            break;
        }
        if Instant::now() >= deadline {
            let _ = child.kill();
            let _ = child.wait();
            return Err(ApiError::new(
                "tool_timeout",
                format!("{} 响应超时（{} 秒）", program.display(), timeout.as_secs()),
            ));
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    Ok(ToolOutput {
        success: status.is_some_and(|exit| exit.success()),
        stdout: String::from_utf8_lossy(stdout_bytes.as_deref().unwrap_or_default()).into_owned(),
        stderr: String::from_utf8_lossy(stderr_bytes.as_deref().unwrap_or_default()).into_owned(),
    })
}

#[derive(Debug, Clone)]
pub struct JdkTools {
    pub java_executable: Option<PathBuf>,
    pub jcmd: PathBuf,
    pub jfr: Option<PathBuf>,
    pub jstat: Option<PathBuf>,
}

fn tool_filename(base: &str) -> String {
    if cfg!(windows) {
        format!("{base}.exe")
    } else {
        base.to_string()
    }
}

fn sibling_tool(java: &Path, base: &str) -> Option<PathBuf> {
    let candidate = java.parent()?.join(tool_filename(base));
    candidate.is_file().then_some(candidate)
}

fn search_path(executable: &str) -> Option<PathBuf> {
    let path = std::env::var_os("PATH")?;
    for directory in std::env::split_paths(&path) {
        let candidate = directory.join(executable);
        if candidate.is_file() {
            return Some(candidate);
        }
    }
    None
}

fn clean_hint(hint: Option<&str>) -> Option<String> {
    let hint = hint?.trim().trim_matches('"').trim_matches('\'');
    if hint.is_empty() {
        None
    } else {
        Some(hint.to_string())
    }
}

fn resolve_hint(hint: Option<&str>) -> Option<PathBuf> {
    let hint = clean_hint(hint)?;
    let path = PathBuf::from(&hint);
    if path.is_file() {
        return Some(path);
    }
    if path.is_dir() {
        let bin = path.join("bin");
        for name in ["java", "java.exe", "javaw", "javaw.exe"] {
            let candidate = bin.join(name);
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }
    if path.components().count() == 1 {
        let direct = search_path(&hint);
        if direct.is_some() {
            return direct;
        }
        // 传入的可能是去掉扩展名的 java / javaw。
        for name in ["java.exe", "javaw.exe"] {
            if let Some(found) = search_path(name) {
                return Some(found);
            }
        }
    }
    None
}

fn candidate_bases(pid: u32, hint: Option<&str>) -> Vec<PathBuf> {
    let mut bases = Vec::new();
    if pid != 0 {
        if let Some(image) = crate::process::process_image(pid) {
            bases.push(image);
        }
    }
    if let Some(hint_path) = resolve_hint(hint) {
        bases.push(hint_path);
    }
    if let Some(java_home) = std::env::var_os("JAVA_HOME") {
        let bin = PathBuf::from(java_home).join("bin");
        for name in ["java", "java.exe", "javaw.exe"] {
            let candidate = bin.join(name);
            if candidate.is_file() {
                bases.push(candidate);
                break;
            }
        }
    }
    bases
}

fn tools_from_bases(bases: &[PathBuf]) -> JdkTools {
    let mut java_executable = None;
    let mut jcmd = None;
    let mut jfr = None;
    let mut jstat = None;
    for base in bases {
        if jcmd.is_none() {
            if let Some(path) = sibling_tool(base, "jcmd") {
                jcmd = Some(path);
                java_executable = Some(base.clone());
                // 同一个 base 优先一并取齐三个工具。
                jfr = sibling_tool(base, "jfr");
                jstat = sibling_tool(base, "jstat");
            }
        } else {
            if jfr.is_none() {
                jfr = sibling_tool(base, "jfr");
            }
            if jstat.is_none() {
                jstat = sibling_tool(base, "jstat");
            }
        }
    }
    if jcmd.is_none() {
        if let Some(found) = search_path(&tool_filename("jcmd")) {
            // PATH 上直接找到 jcmd 时，同目录通常也有 java/jfr/jstat。
            let sibling_java = found
                .parent()
                .map(|dir| dir.join(tool_filename("java")))
                .filter(|path| path.is_file());
            jcmd = Some(found);
            java_executable = sibling_java;
        }
    }
    if jfr.is_none() {
        jfr = search_path(&tool_filename("jfr"));
    }
    if jstat.is_none() {
        jstat = search_path(&tool_filename("jstat"));
    }
    JdkTools {
        java_executable,
        jcmd: jcmd.unwrap_or_default(),
        jfr,
        jstat,
    }
}

pub fn locate_tools(pid: u32, hint: Option<&str>) -> ApiResult<JdkTools> {
    let bases = candidate_bases(pid, hint);
    let tools = tools_from_bases(&bases);
    if tools.jcmd.as_os_str().is_empty() {
        return Err(ApiError::new(
            "tools_not_found",
            "未找到 jcmd/jfr/jstat。性能监测器需要实例使用完整 JDK（建议 JDK 17+），而不是精简 JRE。",
        ));
    }
    Ok(tools)
}

pub fn locate_tools_for_file(hint: Option<&str>) -> ApiResult<JdkTools> {
    let bases = candidate_bases(0, hint);
    let tools = tools_from_bases(&bases);
    if tools.jcmd.as_os_str().is_empty() {
        return Err(ApiError::new(
            "tools_not_found",
            "未找到 JDK 工具（jfr/jcmd）。请确认实例使用完整 JDK，或通过 JAVA_HOME/PATH 提供 JDK 17+。",
        ));
    }
    Ok(tools)
}

fn tool_string(path: &Option<PathBuf>) -> Option<String> {
    path.as_ref().map(|p| p.to_string_lossy().into_owned())
}

/// 从 `jcmd <pid> VM.version` 输出中提取 JDK 版本，例如 `JDK 21.0.11`。
pub fn parse_vm_version(text: &str) -> Option<(String, u32)> {
    for line in text.lines() {
        let line = line.trim();
        let candidate_line = line
            .strip_prefix("JDK ")
            .or_else(|| line.strip_prefix("OpenJDK "))
            .or_else(|| line.strip_prefix("java version "));
        let Some(candidate_line) = candidate_line else {
            continue;
        };
        let candidate = candidate_line
            .trim()
            .trim_matches('"')
            .split_whitespace()
            .next()
            .unwrap_or("");
        // 排除 "OpenJDK 64-Bit Server VM ..." 这类并非版本号的行。
        if !candidate.chars().next().is_some_and(|c| c.is_ascii_digit()) || candidate.contains('-')
        {
            continue;
        }
        let version: String = candidate
            .chars()
            .take_while(|c| c.is_ascii_digit() || *c == '.' || *c == '_')
            .collect();
        if version.is_empty() || (!version.contains('.') && version.len() > 2) {
            continue;
        }
        let normalized = version.split('_').next().unwrap_or(&version);
        let mut parts = normalized.split('.');
        let first: u32 = parts.next()?.parse().ok()?;
        let major = if first == 1 {
            parts.next()?.parse().ok()?
        } else {
            first
        };
        if major > 0 {
            return Some((version, major));
        }
    }
    None
}

pub fn probe(pid: u32, hint: Option<&str>) -> ApiResult<Value> {
    // ServerProcessManager 记录的是启动的根进程 PID。Windows 的 `java.exe` 可能是
    // Oracle javapath shim，`cmd /c start.bat` 等脚本还会再包一层；这些进程没有
    // 加载 jvm.dll，直接 Attach 会报 "jvm.dll not loaded by target process"。
    // 按进程树依次尝试自身与 Java 后代，成功的那个才是真正的 JVM。
    let candidates = crate::process::jvm_candidates(pid);
    let mut last_error = None;
    for candidate_pid in candidates {
        let tools = match locate_tools(candidate_pid, hint) {
            Ok(tools) => tools,
            Err(error) => {
                last_error = Some(error);
                continue;
            }
        };
        let version = match run_tool(
            &tools.jcmd,
            &[candidate_pid.to_string(), "VM.version".to_string()],
            Duration::from_secs(6),
        ) {
            Ok(output) => output,
            Err(error) => {
                last_error = Some(error);
                continue;
            }
        };
        let mut combined = version.stdout.clone();
        combined.push('\n');
        combined.push_str(&version.stderr);
        let Some((jdk_version, jdk_major)) = parse_vm_version(&combined) else {
            let summary = version.error_summary();
            last_error = Some(ApiError::new(
                "tool_failed",
                if summary.is_empty() {
                    "无法通过 JDK Attach 读取目标 Java 实例版本；请确认实例仍在运行且对当前用户可见。"
                        .to_string()
                } else {
                    format!("无法连接目标 Java 实例：{summary}")
                },
            ));
            continue;
        };
        crate::process::remember_jvm_pid(pid, candidate_pid);
        let supported = jdk_major >= 14 && tools.jfr.is_some() && tools.jstat.is_some();
        return Ok(json!({
            "pid": candidate_pid,
            "sourcePid": pid,
            "javaExecutable": tools.java_executable.as_ref().map(|p| p.to_string_lossy().into_owned()),
            "jcmdPath": tools.jcmd.to_string_lossy(),
            "jfrPath": tool_string(&tools.jfr),
            "jstatPath": tool_string(&tools.jstat),
            "jdkVersion": jdk_version,
            "jdkMajor": jdk_major,
            "supported": supported,
            "imageName": tools.java_executable
                .as_ref()
                .and_then(|p| p.file_name())
                .map(|n| n.to_string_lossy().into_owned()),
        }));
    }
    Err(last_error.unwrap_or_else(|| {
        ApiError::new(
            "process_not_found",
            "未找到可附加的 Java 进程，实例可能已停止或 PID 已变化",
        )
    }))
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct JstatStats {
    pub heap_used_bytes: u64,
    pub heap_committed_bytes: u64,
    pub metaspace_used_bytes: u64,
    pub young_gc_count: u64,
    pub young_gc_time_ms: f64,
    pub full_gc_count: u64,
    pub full_gc_time_ms: f64,
    pub concurrent_gc_count: u64,
    pub concurrent_gc_time_ms: f64,
    pub gc_count: u64,
    pub gc_time_ms: f64,
}

fn parse_number(text: &str) -> Option<f64> {
    let normalized = text.trim().replace(',', ".");
    normalized.parse::<f64>().ok().filter(|v| v.is_finite())
}

/// 解析 `jstat -gc <pid>` 的表头 + 数值行。按列名读取，不绑死列位置。
pub fn parse_jstat_gc(text: &str) -> Option<JstatStats> {
    let non_empty: Vec<&str> = text
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect();
    let header_index = non_empty.iter().position(|line| {
        let mut tokens = line.split_whitespace();
        let first = tokens.next();
        first == Some("S0C") && line.contains("EU") && line.contains("OU")
    })?;
    let header: Vec<&str> = non_empty[header_index].split_whitespace().collect();
    let values = non_empty.get(header_index + 1)?;
    let values: Vec<&str> = values.split_whitespace().collect();
    if values.len() < header.len() {
        return None;
    }
    let get = |name: &str| -> f64 {
        header
            .iter()
            .position(|h| *h == name)
            .and_then(|index| values.get(index))
            .and_then(|value| parse_number(value))
            .unwrap_or(0.0)
    };
    // jstat -gc 的容量/用量单位为 KB，时间为秒。
    let heap_used_kb = get("S0U") + get("S1U") + get("EU") + get("OU");
    let heap_committed_kb = get("S0C") + get("S1C") + get("EC") + get("OC");
    if !header.iter().any(|name| *name == "EU") || heap_committed_kb <= 0.0 {
        return None;
    }
    let young_count = get("YGC") as u64;
    let full_count = get("FGC") as u64;
    let concurrent_count = get("CGC") as u64;
    let young_ms = get("YGCT") * 1000.0;
    let full_ms = get("FGCT") * 1000.0;
    let concurrent_ms = get("CGCT") * 1000.0;
    let gc_time_ms = if header.iter().any(|name| *name == "GCT") {
        get("GCT") * 1000.0
    } else {
        young_ms + full_ms + concurrent_ms
    };
    Some(JstatStats {
        heap_used_bytes: (heap_used_kb * 1024.0).max(0.0) as u64,
        heap_committed_bytes: (heap_committed_kb * 1024.0).max(0.0) as u64,
        metaspace_used_bytes: (get("MU") * 1024.0).max(0.0) as u64,
        young_gc_count: young_count,
        young_gc_time_ms: young_ms,
        full_gc_count: full_count,
        full_gc_time_ms: full_ms,
        concurrent_gc_count: concurrent_count,
        concurrent_gc_time_ms: concurrent_ms,
        gc_count: young_count + full_count + concurrent_count,
        gc_time_ms,
    })
}

pub fn read_jstat(pid: u32, jstat: &Path) -> ApiResult<JstatStats> {
    let output = run_tool(
        jstat,
        &["-gc".to_string(), pid.to_string()],
        Duration::from_secs(5),
    )?;
    // 即使子进程状态已被外部（Dart VM SIGCHLD）回收，只要输出是可解析的 jstat 表即成功。
    if let Some(stats) = parse_jstat_gc(&output.stdout) {
        return Ok(stats);
    }
    if !output.success {
        let summary = output.error_summary();
        return Err(ApiError::new(
            "tool_failed",
            if summary.is_empty() {
                "jstat 无法读取该 Java 进程的 GC 指标".to_string()
            } else {
                format!("jstat 读取失败：{summary}")
            },
        ));
    }
    Err(ApiError::new(
        "tool_failed",
        "当前 JVM 的 jstat -gc 输出无法识别（可能不是 HotSpot JVM）",
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_jdk_version_forms() {
        assert_eq!(
            parse_vm_version("123:\nJDK 21.0.11\nJava HotSpot(TM) 64-Bit Server VM"),
            Some(("21.0.11".to_string(), 21))
        );
        assert_eq!(
            parse_vm_version("java version \"17.0.9\"\nJava(TM) SE"),
            Some(("17.0.9".to_string(), 17))
        );
        assert_eq!(
            parse_vm_version("JDK 1.8.0_392\nJava HotSpot"),
            Some(("1.8.0_392".to_string(), 8))
        );
        assert_eq!(
            parse_vm_version("OpenJDK 64-Bit Server VM warning: something"),
            None
        );
    }

    #[test]
    fn parses_jstat_columns_by_name() {
        let text = "    S0C         S1C         S0U         S1U          EC           EU           OC           OU          MC         MU       CCSC      CCSU     YGC     YGCT     FGC    FGCT     CGC    CGCT       GCT   \n        0.0      9216.0         0.0      8745.1      72704.0      30720.0      49152.0       8146.9     3968.0     3816.8     448.0     350.5      4     0.009     2     0.100     1     0.010     0.119\n";
        let stats = parse_jstat_gc(text).expect("jstat output should parse");
        assert_eq!(stats.young_gc_count, 4);
        assert_eq!(stats.full_gc_count, 2);
        assert_eq!(stats.concurrent_gc_count, 1);
        assert_eq!(stats.gc_count, 7);
        assert!((stats.gc_time_ms - 119.0).abs() < 0.001);
        let expected_used = ((8745.1 + 30720.0 + 8146.9) * 1024.0) as u64;
        assert_eq!(stats.heap_used_bytes, expected_used);
        let expected_committed = ((0.0 + 9216.0 + 72704.0 + 49152.0) * 1024.0) as u64;
        assert_eq!(stats.heap_committed_bytes, expected_committed);
        assert!(parse_jstat_gc("not a jstat table").is_none());
    }
}
