//! 性能监测器 Rust FFI（`xmc_perf_monitor`）。
//!
//! 入口：`perf_request(op, argsJson) -> *mut c_char`，返回
//! `{"ok":true,"data":...}` 或 `{"ok":false,"code":"...","error":"..."}`，
//! Dart 侧使用 `free_string` 释放返回值。
//!
//! 职责边界：
//! - Rust 定位目标 JVM 使用的 JDK 工具、调用 jcmd/jfr/jstat、读取 OS 级进程指标；
//! - Rust 解析 jstat 与 JFR JSON，生成精简后的聚合结果；
//! - Rust 管理 `.jfr` 记录的创建、列举、删除以及调用外部 JMC。
//! Flutter 只负责 UI 和调度（在后台 isolate 中调用这些同步 FFI 操作）。

mod agent;
mod analyze;
mod bytecode;
mod diagnostics;
mod jdk;
mod process;

use serde_json::{json, Value};
use std::ffi::{c_char, CStr, CString};
use std::fs;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::{Component, Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, UNIX_EPOCH};

pub type ApiResult<T> = Result<T, ApiError>;

const MAX_RECORDING_SIZE_BYTES: u64 = 64 * 1024 * 1024;
const MIN_RECORDING_DURATION_SECONDS: u64 = 10;
const MAX_RECORDING_DURATION_SECONDS: u64 = 600;

#[derive(Debug, Clone)]
pub struct ApiError {
    pub code: String,
    pub message: String,
}

impl ApiError {
    pub fn new(code: &str, message: impl Into<String>) -> Self {
        Self {
            code: code.to_string(),
            message: message.into(),
        }
    }
}

fn error_response(error: ApiError) -> Value {
    json!({ "ok": false, "code": error.code, "error": error.message })
}

fn required_pid(args: &Value) -> ApiResult<u32> {
    args.get("pid")
        .and_then(Value::as_u64)
        .filter(|pid| *pid > 0 && *pid <= u32::MAX as u64)
        .map(|pid| pid as u32)
        .ok_or_else(|| ApiError::new("invalid_arguments", "pid 无效或未提供"))
}

fn optional_str<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key).and_then(Value::as_str)
}

fn required_str<'a>(args: &'a Value, key: &str) -> ApiResult<&'a str> {
    optional_str(args, key)
        .map(str::trim)
        .filter(|text| !text.is_empty())
        .ok_or_else(|| ApiError::new("invalid_arguments", format!("缺少参数 {key}")))
}

fn required_u64(args: &Value, key: &str) -> ApiResult<u64> {
    args.get(key)
        .and_then(Value::as_u64)
        .ok_or_else(|| ApiError::new("invalid_arguments", format!("缺少参数 {key}")))
}

fn round2(value: f64) -> f64 {
    (value * 100.0).round() / 100.0
}

fn safe_instance_component(instance_id: &str) -> String {
    let mut clean = String::new();
    for ch in instance_id.chars().take(40) {
        if ch.is_ascii_alphanumeric() || ch == '-' || ch == '_' {
            clean.push(ch);
        } else {
            clean.push('_');
        }
    }
    if clean.is_empty() {
        "instance".to_string()
    } else {
        clean
    }
}

fn validate_jvm_name(name: &str) -> ApiResult<()> {
    if !name.starts_with("irix-")
        || name.len() > 140
        || !name
            .chars()
            .all(|ch| ch.is_ascii_alphanumeric() || ch == '-' || ch == '_')
    {
        return Err(ApiError::new("invalid_arguments", "JFR 记录名称不合法"));
    }
    Ok(())
}

fn validate_file_name(file_name: &str) -> ApiResult<()> {
    let path = Path::new(file_name);
    let mut components = path.components();
    let single =
        matches!(components.next(), Some(Component::Normal(_))) && components.next().is_none();
    if !single
        || !file_name.ends_with(".jfr")
        || file_name.len() > 180
        || file_name.contains('/')
        || file_name.contains('\\')
        || file_name.contains('\0')
    {
        return Err(ApiError::new("invalid_arguments", "JFR 记录文件名不合法"));
    }
    Ok(())
}

fn recording_path(args: &Value) -> ApiResult<(PathBuf, String)> {
    let instance_dir = PathBuf::from(required_str(args, "instanceDir")?);
    let file_name = required_str(args, "fileName")?.to_string();
    validate_file_name(&file_name)?;
    let path = instance_dir.join(&file_name);
    if !path.is_file() {
        return Err(ApiError::new(
            "recording_not_found",
            "找不到该 JFR 记录文件，可能已被移动或删除",
        ));
    }
    Ok((path, file_name))
}

fn parse_started_recording_id(stdout: &str) -> Option<u64> {
    let index = stdout.find("Started recording ")?;
    let rest = stdout[index + "Started recording ".len()..].trim_start();
    let digits: String = rest.chars().take_while(|ch| ch.is_ascii_digit()).collect();
    digits.parse().ok()
}

fn sample(pid: u32, runtime_hint: Option<&str>) -> ApiResult<Value> {
    let pid = process::resolve_jvm_pid(pid);
    let os_stats = process::process_stats(pid)?;
    let cpu_percent = process::cpu_percent(pid, os_stats.cpu_seconds);
    let tools = jdk::locate_tools(pid, runtime_hint)?;
    let mut warnings: Vec<String> = Vec::new();
    let jstat = match tools.jstat.as_deref() {
        Some(jstat) => match jdk::read_jstat(pid, jstat) {
            Ok(stats) => Some(stats),
            Err(error) => {
                warnings.push(error.message);
                None
            }
        },
        None => {
            warnings.push("未找到 jstat，无法读取堆内存与 GC 指标".to_string());
            None
        }
    };
    let mut data = json!({
        "pid": pid,
        "cpuPercent": cpu_percent.map(round2),
        "rssBytes": os_stats.rss_bytes,
        "threadCount": os_stats.thread_count,
        "heapUsedBytes": Value::Null,
        "heapCommittedBytes": Value::Null,
        "metaspaceUsedBytes": Value::Null,
        "youngGcCount": Value::Null,
        "youngGcTimeMs": Value::Null,
        "fullGcCount": Value::Null,
        "fullGcTimeMs": Value::Null,
        "concurrentGcCount": Value::Null,
        "concurrentGcTimeMs": Value::Null,
        "gcCount": Value::Null,
        "gcTimeMs": Value::Null,
    });
    if let Some(stats) = jstat {
        data["heapUsedBytes"] = json!(stats.heap_used_bytes);
        data["heapCommittedBytes"] = json!(stats.heap_committed_bytes);
        data["metaspaceUsedBytes"] = json!(stats.metaspace_used_bytes);
        data["youngGcCount"] = json!(stats.young_gc_count);
        data["youngGcTimeMs"] = json!(round2(stats.young_gc_time_ms));
        data["fullGcCount"] = json!(stats.full_gc_count);
        data["fullGcTimeMs"] = json!(round2(stats.full_gc_time_ms));
        data["concurrentGcCount"] = json!(stats.concurrent_gc_count);
        data["concurrentGcTimeMs"] = json!(round2(stats.concurrent_gc_time_ms));
        data["gcCount"] = json!(stats.gc_count);
        data["gcTimeMs"] = json!(round2(stats.gc_time_ms));
    }
    if !warnings.is_empty() {
        data["warning"] = json!(warnings.join("；"));
    }
    Ok(data)
}

fn start_recording(args: &Value) -> ApiResult<Value> {
    let pid = process::resolve_jvm_pid(required_pid(args)?);
    let runtime_hint = optional_str(args, "runtimeHint");
    let tools = jdk::locate_tools(pid, runtime_hint)?;
    let instance_dir = PathBuf::from(required_str(args, "instanceDir")?);
    let instance_id = required_str(args, "instanceId")?;
    let timestamp_ms = required_u64(args, "timestampMs")?;
    let duration_seconds = required_u64(args, "durationSeconds")?;
    if timestamp_ms == 0 {
        return Err(ApiError::new("invalid_arguments", "timestampMs 无效"));
    }
    if !(MIN_RECORDING_DURATION_SECONDS..=MAX_RECORDING_DURATION_SECONDS)
        .contains(&duration_seconds)
    {
        return Err(ApiError::new(
            "invalid_arguments",
            format!(
                "JFR 记录时长必须在 {}–{} 秒之间",
                MIN_RECORDING_DURATION_SECONDS, MAX_RECORDING_DURATION_SECONDS
            ),
        ));
    }
    fs::create_dir_all(&instance_dir).map_err(|e| {
        ApiError::new(
            "io_error",
            format!("无法创建性能记录目录 {}：{e}", instance_dir.display()),
        )
    })?;
    let safe_instance = safe_instance_component(instance_id);

    for attempt in 2..=100u32 {
        let suffix = if attempt == 2 {
            String::new()
        } else {
            format!("-{}", attempt - 1)
        };
        let file_name = format!("{timestamp_ms}-profile{suffix}.jfr");
        let file_path = instance_dir.join(&file_name);
        if file_path.exists() {
            continue;
        }
        let jvm_name = format!("irix-{safe_instance}-{timestamp_ms}{suffix}");
        // jcmd 会把除 pid 以外的所有 argv 再用空格拼成一条诊断命令发给目标 JVM
        // （见 JDK sun.tools.jcmd.Arguments），所以带空格的路径必须在参数内部保留
        // 一层引号，不能依赖 OS 命令行转义——否则 JFR.start 会把路径截断在空格处。
        let file_path_text = file_path.to_string_lossy();
        let filename_argument = if file_path_text.chars().any(char::is_whitespace) {
            format!("filename=\"{}\"", file_path_text.replace('"', "\\\""))
        } else {
            format!("filename={file_path_text}")
        };
        let arguments = vec![
            pid.to_string(),
            "JFR.start".to_string(),
            format!("name={jvm_name}"),
            "settings=profile".to_string(),
            filename_argument,
            format!("duration={duration_seconds}s"),
            "disk=true".to_string(),
            "dumponexit=true".to_string(),
            format!("maxsize={}M", MAX_RECORDING_SIZE_BYTES / (1024 * 1024)),
        ];
        let output = jdk::run_tool(&tools.jcmd, &arguments, Duration::from_secs(8))?;
        let recording_id = parse_started_recording_id(&output.stdout);
        // 子进程可能被同进程的 Dart VM SIGCHLD 处理器先回收（ECHILD），此时
        // output.success=false，但 JFR.start 的 "Started recording N" 标记仍是成功证据。
        if !output.success && recording_id.is_none() {
            let summary = output.error_summary();
            return Err(ApiError::new(
                "tool_failed",
                if summary.is_empty() {
                    "无法启动 JFR 记录；目标 JVM 可能已停止或没有可用录制槽位".to_string()
                } else {
                    format!("JFR 记录启动失败：{summary}")
                },
            ));
        }
        return Ok(json!({
            "pid": pid,
            "jvmName": jvm_name,
            "jvmRecordingId": recording_id,
            "fileName": file_name,
            "filePath": file_path.to_string_lossy(),
            "startedAtMs": timestamp_ms,
            "durationSeconds": duration_seconds,
            "maxSizeBytes": MAX_RECORDING_SIZE_BYTES,
        }));
    }
    Err(ApiError::new(
        "io_error",
        "无法为 JFR 记录生成不重复的文件名",
    ))
}

fn stop_recording(args: &Value) -> ApiResult<Value> {
    let pid = process::resolve_jvm_pid(required_pid(args)?);
    let jvm_name = required_str(args, "jvmName")?;
    validate_jvm_name(jvm_name)?;
    let tools = jdk::locate_tools(pid, optional_str(args, "runtimeHint"))?;
    let output = jdk::run_tool(
        &tools.jcmd,
        &[
            pid.to_string(),
            "JFR.stop".to_string(),
            format!("name={jvm_name}"),
        ],
        Duration::from_secs(8),
    )?;
    let combined = format!("{} {}", output.stdout, output.stderr).to_lowercase();
    if !output.success && !combined.contains("stopped recording") {
        if combined.contains("not found") || combined.contains("could not find") {
            return Err(ApiError::new(
                "recording_not_found",
                "目标 JVM 中没有找到该活动记录，可能已自动结束",
            ));
        }
        let summary = output.error_summary();
        return Err(ApiError::new(
            "tool_failed",
            if summary.is_empty() {
                "停止 JFR 记录失败".to_string()
            } else {
                format!("停止 JFR 记录失败：{summary}")
            },
        ));
    }
    Ok(json!({ "stopped": true, "jvmName": jvm_name }))
}

fn list_recordings(args: &Value) -> ApiResult<Value> {
    let instance_dir = PathBuf::from(required_str(args, "instanceDir")?);
    if !instance_dir.is_dir() {
        return Ok(json!({
            "directory": instance_dir.to_string_lossy(),
            "recordings": [],
        }));
    }
    let entries = fs::read_dir(&instance_dir).map_err(|e| {
        ApiError::new(
            "io_error",
            format!("无法读取性能记录目录 {}：{e}", instance_dir.display()),
        )
    })?;
    let mut recordings: Vec<Value> = Vec::new();
    for entry in entries.flatten() {
        let path = entry.path();
        let file_name = match path.file_name().and_then(|name| name.to_str()) {
            Some(name) if name.ends_with(".jfr") => name.to_string(),
            _ => continue,
        };
        if validate_file_name(&file_name).is_err() {
            continue;
        }
        let metadata = match entry.metadata() {
            Ok(metadata) if metadata.is_file() => metadata,
            _ => continue,
        };
        let modified_ms = metadata
            .modified()
            .ok()
            .and_then(|time| time.duration_since(UNIX_EPOCH).ok())
            .map(|duration| duration.as_millis() as u64)
            .unwrap_or(0);
        recordings.push(json!({
            "fileName": file_name,
            "filePath": path.to_string_lossy(),
            "sizeBytes": metadata.len(),
            "modifiedMs": modified_ms,
        }));
    }
    recordings.sort_by(|a, b| {
        let am = a["modifiedMs"].as_u64().unwrap_or(0);
        let bm = b["modifiedMs"].as_u64().unwrap_or(0);
        bm.cmp(&am).then_with(|| {
            a["fileName"]
                .as_str()
                .unwrap_or("")
                .cmp(b["fileName"].as_str().unwrap_or(""))
        })
    });
    Ok(json!({
        "directory": instance_dir.to_string_lossy(),
        "recordings": recordings,
    }))
}

fn analyze_recording(args: &Value) -> ApiResult<Value> {
    let (file_path, file_name) = recording_path(args)?;
    let metadata = fs::metadata(&file_path)
        .map_err(|e| ApiError::new("io_error", format!("无法读取 JFR 记录元数据：{e}")))?;
    let file_size = metadata.len();
    if file_size == 0 {
        return Err(ApiError::new(
            "analysis_failed",
            "JFR 记录文件为空，录制可能尚未完成",
        ));
    }
    if file_size > analyze::MAX_ANALYZE_BYTES_PUBLIC {
        return Err(ApiError::new(
            "analysis_failed",
            "JFR 记录文件超过 256 MB，无法在应用内分析；请使用 JMC 打开",
        ));
    }
    let tools = jdk::locate_tools_for_file(optional_str(args, "runtimeHint"))?;
    let jfr = tools.jfr.ok_or_else(|| {
        ApiError::new(
            "tools_not_found",
            "当前 JDK 中没有 jfr 命令行工具，无法分析 JFR 记录",
        )
    })?;
    let arguments = vec![
        "print".to_string(),
        "--json".to_string(),
        "--events".to_string(),
        analyze::analyze_events_filter().to_string(),
        "--stack-depth".to_string(),
        "20".to_string(),
        file_path.to_string_lossy().into_owned(),
    ];
    let output = jdk::run_tool(&jfr, &arguments, Duration::from_secs(60))?;
    let analysis = match analyze::analyze_jfr_json(&output.stdout, &file_name, file_size) {
        Ok(analysis) => analysis,
        Err(parse_error) => {
            if !output.success {
                let summary = output.error_summary();
                return Err(ApiError::new(
                    "analysis_failed",
                    if summary.is_empty() {
                        "jfr 无法读取该记录文件".to_string()
                    } else {
                        format!("JFR 记录分析失败：{summary}")
                    },
                ));
            }
            return Err(parse_error);
        }
    };
    serde_json::to_value(analysis)
        .map_err(|e| ApiError::new("analysis_failed", format!("无法序列化聚合结果：{e}")))
}

fn delete_recording(args: &Value) -> ApiResult<Value> {
    let (path, file_name) = recording_path(args)?;
    fs::remove_file(&path)
        .map_err(|e| ApiError::new("io_error", format!("无法删除 JFR 记录 {file_name}：{e}")))?;
    Ok(json!({ "deleted": true, "fileName": file_name }))
}

fn find_in_path(file_name: &str) -> Option<PathBuf> {
    let path = std::env::var_os("PATH")?;
    std::env::split_paths(&path)
        .map(|directory| directory.join(file_name))
        .find(|candidate| candidate.is_file())
}

fn locate_jmc() -> Option<PathBuf> {
    let exe = if cfg!(windows) { "jmc.exe" } else { "jmc" };
    if let Some(home) = std::env::var_os("JMC_HOME") {
        let home = PathBuf::from(home);
        for candidate in [home.join("bin").join(exe), home.join(exe)] {
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }
    for base_name in ["jmc", "jmc.exe"] {
        if let Some(found) = find_in_path(base_name) {
            return Some(found);
        }
    }
    #[cfg(windows)]
    {
        for root in [
            std::env::var_os("ProgramFiles").map(PathBuf::from),
            std::env::var_os("ProgramFiles(x86)").map(PathBuf::from),
        ]
        .into_iter()
        .flatten()
        {
            for parent in ["Java", "Eclipse Adoptium", "AdoptOpenJDK", "Microsoft"] {
                let dir = root.join(parent);
                let Ok(entries) = fs::read_dir(&dir) else {
                    continue;
                };
                for entry in entries.flatten() {
                    let name = entry.file_name().to_string_lossy().to_lowercase();
                    if name.contains("jmc") {
                        for candidate in
                            [entry.path().join("bin").join(exe), entry.path().join(exe)]
                        {
                            if candidate.is_file() {
                                return Some(candidate);
                            }
                        }
                    }
                }
            }
        }
    }
    None
}

fn open_in_jmc(args: &Value) -> ApiResult<Value> {
    let (path, file_name) = recording_path(args)?;
    let jmc = locate_jmc().ok_or_else(|| {
        ApiError::new(
            "jmc_not_found",
            "未检测到 JDK Mission Control。可安装 JMC 并将其 bin 目录加入 PATH，或设置 JMC_HOME。",
        )
    })?;
    Command::new(&jmc)
        .arg(&path)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| {
            ApiError::new(
                "tool_failed",
                format!("无法启动 JMC（{}）：{e}", jmc.display()),
            )
        })?;
    Ok(json!({
        "launched": true,
        "fileName": file_name,
        "jmcPath": jmc.to_string_lossy(),
    }))
}

fn open_recordings_directory(args: &Value) -> ApiResult<Value> {
    let instance_dir = PathBuf::from(required_str(args, "instanceDir")?);
    if !instance_dir.is_dir() {
        return Err(ApiError::new(
            "recording_not_found",
            "该实例还没有性能记录目录",
        ));
    }
    #[cfg(windows)]
    let (program, arguments) = (
        "explorer.exe".to_string(),
        vec![instance_dir.to_string_lossy().into_owned()],
    );
    #[cfg(target_os = "macos")]
    let (program, arguments) = (
        "open".to_string(),
        vec![instance_dir.to_string_lossy().into_owned()],
    );
    #[cfg(target_os = "linux")]
    let (program, arguments) = (
        "xdg-open".to_string(),
        vec![instance_dir.to_string_lossy().into_owned()],
    );
    Command::new(&program)
        .args(&arguments)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|e| ApiError::new("tool_failed", format!("无法打开记录目录：{e}")))?;
    Ok(json!({
        "opened": true,
        "directory": instance_dir.to_string_lossy(),
    }))
}

fn dispatch(op: &str, args: &Value) -> ApiResult<Value> {
    if !args.is_object() {
        return Err(ApiError::new("invalid_arguments", "args 必须是 JSON 对象"));
    }
    match op {
        "probe" => jdk::probe(required_pid(args)?, optional_str(args, "runtimeHint")),
        "sample" => sample(required_pid(args)?, optional_str(args, "runtimeHint")),
        "start_recording" => start_recording(args),
        "stop_recording" => stop_recording(args),
        "list_recordings" => list_recordings(args),
        "analyze_recording" => analyze_recording(args),
        "delete_recording" => delete_recording(args),
        "open_in_jmc" => open_in_jmc(args),
        "open_recordings_directory" => open_recordings_directory(args),
        "read_bytecode" => bytecode::read_bytecode(args),
        "diagnose_threads" => diagnostics::thread_dump(args),
        "diagnose_heap_histogram" => diagnostics::heap_histogram(args),
        "diagnose_vm" => diagnostics::vm_info(args),
        "diagnose_perf_counters" => diagnostics::perf_counters(args),
        _ => Err(ApiError::new(
            "invalid_arguments",
            format!("未知操作：{op}"),
        )),
    }
}

fn into_c_string(value: &Value) -> *mut c_char {
    let text = serde_json::to_string(value).unwrap_or_else(|_| {
        "{\"ok\":false,\"code\":\"internal_error\",\"error\":\"Rust 响应序列化失败\"}".to_string()
    });
    // JSON 中的 NUL 会被转义成 \\u0000，因此序列化结果不会包含内嵌 NUL。
    CString::new(text)
        .unwrap_or_else(|_| {
            CString::new(
                "{\"ok\":false,\"code\":\"internal_error\",\"error\":\"Rust 响应包含非法字符\"}",
            )
            .unwrap()
        })
        .into_raw()
}

/// 原生 JVMTI 代理入口：仅当 `read_bytecode` 在磁盘上找不到 class（隐藏类或
/// 自定义类加载器在内存中定义的类）时，由 `jcmd JVMTI.agent_load` 把本动态库
/// 临时加载到目标 JVM 中，读取常量池与方法字节码后写出重建的 class 文件。
///
/// # Safety
/// `jvm` 与 `options` 由 JVM Attach 机制传入；本函数不注册事件、不启动线程。
#[no_mangle]
pub unsafe extern "system" fn Agent_OnAttach(
    jvm: *mut *const std::ffi::c_void,
    options: *const c_char,
    _reserved: *mut std::ffi::c_void,
) -> i32 {
    agent::on_attach(jvm, options)
}

/// 性能监测器唯一 FFI 入口。
///
/// # Safety
/// `op` 与 `args_json` 必须是有效的 NUL 结尾 UTF-8 C 字符串（可为 null）。
#[no_mangle]
pub unsafe extern "C" fn perf_request(op: *const c_char, args_json: *const c_char) -> *mut c_char {
    let result = catch_unwind(AssertUnwindSafe(|| {
        let op = if op.is_null() {
            return Err(ApiError::new("invalid_arguments", "操作名不能为空"));
        } else {
            CStr::from_ptr(op)
                .to_str()
                .map_err(|_| ApiError::new("invalid_arguments", "操作名不是有效的 UTF-8"))?
        };
        let args_text = if args_json.is_null() {
            "{}"
        } else {
            CStr::from_ptr(args_json)
                .to_str()
                .map_err(|_| ApiError::new("invalid_arguments", "参数不是有效的 UTF-8"))?
        };
        let args: Value = serde_json::from_str(args_text)
            .map_err(|e| ApiError::new("invalid_arguments", format!("参数 JSON 解析失败：{e}")))?;
        dispatch(op, &args)
    }));
    match result {
        Ok(Ok(data)) => into_c_string(&json!({ "ok": true, "data": data })),
        Ok(Err(error)) => into_c_string(&error_response(error)),
        Err(_) => into_c_string(&error_response(ApiError::new(
            "internal_error",
            "Rust 性能监测器内部异常（已隔离，未影响 Java 实例）",
        ))),
    }
}

/// 释放 `perf_request` 返回的字符串。
///
/// # Safety
/// `ptr` 必须是 `perf_request` 返回且尚未释放的指针，或 null。
#[no_mangle]
pub unsafe extern "C" fn free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_started_recording_id() {
        assert_eq!(
            parse_started_recording_id(
                "1234:\nStarted recording 2. Use jcmd 1234 JFR.dump name=irix-a to copy."
            ),
            Some(2)
        );
        assert_eq!(parse_started_recording_id("nothing here"), None);
    }

    #[test]
    fn validates_record_file_names() {
        assert!(validate_file_name("1766326295000-profile.jfr").is_ok());
        assert!(validate_file_name("../secret.jfr").is_err());
        assert!(validate_file_name("a/b.jfr").is_err());
        assert!(validate_file_name("/tmp/secret.jfr").is_err());
        assert!(validate_file_name("record.txt").is_err());
        assert!(validate_file_name("..").is_err());
        // 跨平台统一拒绝两种路径分隔符，避免同一文件名在 Windows 上逃逸目录。
        assert!(validate_file_name("a\\b.jfr").is_err());
    }

    #[test]
    fn sanitizes_instance_id_for_jfr_name() {
        assert_eq!(safe_instance_component("abc-123_x"), "abc-123_x");
        assert_eq!(safe_instance_component("../evil"), "___evil");
        assert_eq!(safe_instance_component(""), "instance");
        assert!(validate_jvm_name("irix-abc-1766326295000").is_ok());
        assert!(validate_jvm_name("other-name").is_err());
        assert!(validate_jvm_name("irix-abc; rm").is_err());
    }
}
