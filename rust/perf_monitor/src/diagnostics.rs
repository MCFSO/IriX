//! JVM 性能诊断：线程转储、堆对象直方图、VM 运行状态。
//!
//! 全部通过目标 JVM 同 JDK 的 `jcmd` / `jstat` 读取，参数以独立 argv 传递，
//! 不注入代理、不重启实例。输出在 Rust 侧解析为紧凑结构，避免把大段文本送进 Dart。

use crate::{jdk, process, ApiError, ApiResult};
use serde::Serialize;
use serde_json::Value;
use std::time::Duration;

fn tool_text(output: &jdk::ToolOutput) -> String {
    if output.stdout.trim().is_empty() {
        output.stderr.clone()
    } else if output.stderr.trim().is_empty() {
        output.stdout.clone()
    } else {
        format!("{}\n{}", output.stdout, output.stderr)
    }
}

fn compact_preview(text: &str, limit: usize) -> String {
    let collapsed = text.split_whitespace().collect::<Vec<_>>().join(" ");
    collapsed.chars().take(limit).collect()
}

fn looks_like_jcmd_error(text: &str) -> bool {
    let lowered = text.to_lowercase();
    lowered.contains("attachnotsupportedexception")
        || lowered.contains("attachnotsupported")
        || lowered.contains("com.sun.tools.attach")
        || lowered.contains("unable to open socket file")
        || lowered.contains("process not found")
        || lowered.contains("no such process")
        || lowered.contains("拒绝访问")
        || lowered.contains("access denied")
}

fn ensure_target_alive(pid: u32) -> ApiResult<u32> {
    if !process::process_exists(pid) {
        return Err(ApiError::new(
            "process_not_found",
            format!(
                "目标进程 {pid} 已退出，实例可能已停止或 PID 已变化；请重新连接实例后再采集"
            ),
        ));
    }
    let resolved = process::resolve_jvm_pid(pid);
    if resolved != pid && !process::process_exists(resolved) {
        return Err(ApiError::new(
            "process_not_found",
            format!(
                "目标 Java 进程 {resolved} 已退出，实例可能已停止或 PID 已变化；请重新连接实例后再采集"
            ),
        ));
    }
    Ok(resolved)
}

fn run_jcmd_text(
    pid: u32,
    hint: Option<&str>,
    command: &str,
    extra: &[&str],
    timeout: Duration,
) -> ApiResult<String> {
    let resolved = ensure_target_alive(pid)?;
    let tools = jdk::locate_tools(resolved, hint)?;
    let mut arguments = vec![resolved.to_string(), command.to_string()];
    arguments.extend(extra.iter().map(|arg| arg.to_string()));
    let output = jdk::run_tool(&tools.jcmd, &arguments, timeout)?;
    let text = tool_text(&output);
    if !output.success && looks_like_jcmd_error(&text) {
        return Err(ApiError::new(
            "tool_failed",
            format!(
                "jcmd 无法连接目标 JVM：{}",
                compact_preview(&text, 300)
            ),
        ));
    }
    Ok(text)
}

fn strip_jcmd_pid_prefix(text: &str, pid: u32) -> String {
    let trimmed = text.trim();
    let prefix = format!("{pid}:");
    if let Some(rest) = trimmed.strip_prefix(&prefix) {
        return rest.trim_start_matches(['\r', '\n']).to_string();
    }
    if let Some((first, rest)) = trimmed.split_once('\n') {
        if first.trim().ends_with(':')
            && first
                .trim()
                .trim_end_matches(':')
                .chars()
                .all(|ch| ch.is_ascii_digit())
        {
            return rest.to_string();
        }
    }
    trimmed.to_string()
}

// ===== 线程转储 =====

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct ThreadInfo {
    pub name: String,
    pub daemon: bool,
    pub priority: Option<i32>,
    pub state: String,
    pub top_frame: Option<String>,
    pub frames: Vec<String>,
    pub locks: Vec<String>,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct ThreadDumpResult {
    pub total_threads: usize,
    pub runnable: usize,
    pub blocked: usize,
    pub waiting: usize,
    pub timed_waiting: usize,
    pub other: usize,
    pub deadlocks: usize,
    pub deadlock_threads: Vec<String>,
    pub threads: Vec<ThreadInfo>,
}

fn parse_thread_header_name(header: &str) -> String {
    let Some(start) = header.find('"') else {
        return header.trim().to_string();
    };
    let mut name = String::new();
    let mut chars = header[start + 1..].chars().peekable();
    while let Some(ch) = chars.next() {
        if ch == '\\' {
            if let Some(next) = chars.next() {
                name.push(next);
            }
        } else if ch == '"' {
            break;
        } else {
            name.push(ch);
        }
    }
    name
}

fn parse_priority(header: &str) -> Option<i32> {
    let index = header.find("prio=")?;
    let digits: String = header[index + 5..]
        .chars()
        .take_while(|ch| ch.is_ascii_digit() || *ch == '-')
        .collect();
    digits.parse().ok()
}

fn parse_thread_block(lines: &[&str]) -> Option<ThreadInfo> {
    let header = lines.first()?.trim();
    if !header.starts_with('"') {
        return None;
    }
    let name = parse_thread_header_name(header);
    let daemon = header.contains(" daemon ") || header.contains(" daemon\t") || header.ends_with(" daemon");
    let priority = parse_priority(header);
    let mut state = "UNKNOWN".to_string();
    let mut frames = Vec::new();
    let mut locks = Vec::new();
    let mut in_locks = false;
    let mut top_frame: Option<String> = None;
    for line in lines.iter().skip(1) {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        if let Some(rest) = trimmed.strip_prefix("java.lang.Thread.State:") {
            state = rest
                .split_whitespace()
                .next()
                .unwrap_or("UNKNOWN")
                .to_string();
            continue;
        }
        if trimmed.starts_with("Locked ownable synchronizers:") {
            in_locks = true;
            continue;
        }
        if trimmed.starts_with("at ") || trimmed.starts_with("- ") {
            if in_locks {
                locks.push(trimmed.to_string());
            } else {
                if top_frame.is_none() && trimmed.starts_with("at ") {
                    top_frame = Some(trimmed.to_string());
                }
                frames.push(trimmed.to_string());
            }
        } else if trimmed == "..." && !in_locks {
            frames.push(trimmed.to_string());
        }
    }
    Some(ThreadInfo {
        name,
        daemon,
        priority,
        state,
        top_frame,
        frames,
        locks,
    })
}

pub fn parse_thread_dump(text: &str) -> ThreadDumpResult {
    let lines: Vec<&str> = text.lines().collect();
    let mut threads = Vec::new();
    let mut i = 0usize;
    while i < lines.len() {
        let line = lines[i];
        let trimmed = line.trim_start();
        if trimmed.starts_with('"') && line.contains("prio=") {
            let start = i;
            i += 1;
            while i < lines.len() {
                let next = lines[i];
                let next_trimmed = next.trim_start();
                if next_trimmed.starts_with('"') && next.contains("prio=") {
                    break;
                }
                if next.trim_start().starts_with("JNI global refs")
                    || next.trim_start().starts_with("Heap")
                    || next.trim_start().starts_with("Found ")
                {
                    break;
                }
                i += 1;
            }
            let block = &lines[start..i];
            if let Some(info) = parse_thread_block(block) {
                threads.push(info);
            }
            continue;
        }
        i += 1;
    }

    // 死锁信息
    let mut deadlock_threads = Vec::new();
    let mut deadlocks = 0usize;
    if let Some(found_index) = text.find("Found one Java-level deadlock") {
        deadlocks = 1;
        for line in text[found_index..].lines().skip(1) {
            let trimmed = line.trim();
            if trimmed.starts_with('"') {
                let name = parse_thread_header_name(trimmed);
                if !name.is_empty() && !deadlock_threads.contains(&name) {
                    deadlock_threads.push(name);
                }
            } else if trimmed.starts_with("Found ") && trimmed.contains("deadlock") {
                break;
            } else if trimmed.starts_with("=====") || trimmed.is_empty() {
                continue;
            }
        }
    }
    // "Found N deadlocks." 兜底
    if deadlocks == 0 {
        for line in text.lines() {
            let trimmed = line.trim();
            if trimmed.starts_with("Found ") && trimmed.contains("deadlock") {
                let digits: String = trimmed
                    .trim_start_matches("Found ")
                    .chars()
                    .take_while(|ch| ch.is_ascii_digit())
                    .collect();
                if let Ok(count) = digits.parse::<usize>() {
                    deadlocks = deadlocks.max(count);
                }
            }
        }
    }

    let mut runnable = 0usize;
    let mut blocked = 0usize;
    let mut waiting = 0usize;
    let mut timed_waiting = 0usize;
    let mut other = 0usize;
    for thread in &threads {
        match thread.state.as_str() {
            "RUNNABLE" => runnable += 1,
            "BLOCKED" => blocked += 1,
            "WAITING" => waiting += 1,
            "TIMED_WAITING" => timed_waiting += 1,
            _ => other += 1,
        }
    }
    ThreadDumpResult {
        total_threads: threads.len(),
        runnable,
        blocked,
        waiting,
        timed_waiting,
        other,
        deadlocks,
        deadlock_threads,
        threads,
    }
}

pub fn thread_dump(args: &Value) -> ApiResult<Value> {
    let pid = crate::required_pid(args)?;
    let hint = crate::optional_str(args, "runtimeHint");
    let text = run_jcmd_text(
        pid,
        hint,
        "Thread.print",
        &["-l"],
        Duration::from_secs(12),
    )?;
    if !text.contains("Full thread dump") && !text.contains("\"main\"") && !text.contains("prio=") {
        let summary = text.trim().replace(['\r', '\n'], " ");
        return Err(ApiError::new(
            "tool_failed",
            if summary.is_empty() {
                "jcmd 未返回线程转储".to_string()
            } else {
                format!(
                    "无法读取线程转储：{}",
                    summary.chars().take(300).collect::<String>()
                )
            },
        ));
    }
    let parsed = parse_thread_dump(&text);
    if parsed.threads.is_empty() {
        return Err(ApiError::new(
            "tool_failed",
            "线程转储中没有识别到任何 Java 线程",
        ));
    }
    serde_json::to_value(parsed)
        .map_err(|e| ApiError::new("internal_error", format!("无法序列化线程转储：{e}")))
}

// ===== 堆直方图 =====

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct HeapHistogramEntry {
    pub rank: usize,
    pub class_name: String,
    pub module: Option<String>,
    pub instances: u64,
    pub bytes: u64,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct HeapHistogramResult {
    pub total_instances: u64,
    pub total_bytes: u64,
    pub class_count: usize,
    pub truncated: bool,
    pub entries: Vec<HeapHistogramEntry>,
}

const MAX_HISTOGRAM_ENTRIES: usize = 300;

fn split_class_module(raw: &str) -> (String, Option<String>) {
    if let Some(stripped) = raw.strip_suffix(')') {
        if let Some(index) = stripped.rfind(" (") {
            let class_name = stripped[..index].trim();
            let module = stripped[index + 2..].trim();
            if !class_name.is_empty() && !module.is_empty() {
                return (class_name.to_string(), Some(module.to_string()));
            }
        }
    }
    (raw.trim().to_string(), None)
}

pub fn parse_heap_histogram(text: &str) -> HeapHistogramResult {
    let mut entries = Vec::new();
    let mut total_instances = 0u64;
    let mut total_bytes = 0u64;
    let mut class_count = 0usize;
    let mut in_table = false;
    for raw_line in text.lines() {
        let line = raw_line.trim();
        if line.is_empty() {
            continue;
        }
        if line.starts_with("num") && line.contains("#instances") {
            in_table = true;
            continue;
        }
        if line.starts_with("---") {
            continue;
        }
        if line.starts_with("Total") {
            let numbers: Vec<&str> = line.split_whitespace().collect();
            if numbers.len() >= 3 {
                total_instances = numbers[1].parse().unwrap_or(total_instances);
                total_bytes = numbers[2].parse().unwrap_or(total_bytes);
            }
            break;
        }
        if !in_table {
            continue;
        }
        let tokens: Vec<&str> = line.split_whitespace().collect();
        if tokens.len() < 4 {
            continue;
        }
        let Some(rank_text) = tokens[0].strip_suffix(':') else {
            continue;
        };
        let Ok(rank) = rank_text.parse::<usize>() else {
            continue;
        };
        let Ok(instances) = tokens[1].parse::<u64>() else {
            continue;
        };
        let Ok(bytes) = tokens[2].parse::<u64>() else {
            continue;
        };
        let raw_class = tokens[3..].join(" ");
        let (class_name, module) = split_class_module(&raw_class);
        class_count += 1;
        if entries.len() < MAX_HISTOGRAM_ENTRIES {
            entries.push(HeapHistogramEntry {
                rank,
                class_name,
                module,
                instances,
                bytes,
            });
        }
    }
    HeapHistogramResult {
        total_instances,
        total_bytes,
        class_count,
        truncated: class_count > entries.len(),
        entries,
    }
}

pub fn heap_histogram(args: &Value) -> ApiResult<Value> {
    let pid = crate::required_pid(args)?;
    let hint = crate::optional_str(args, "runtimeHint");
    // -all：不先触发 Full GC，避免诊断动作本身造成停顿。
    let text = run_jcmd_text(
        pid,
        hint,
        "GC.class_histogram",
        &["-all"],
        Duration::from_secs(20),
    )?;
    let parsed = parse_heap_histogram(&text);
    if parsed.entries.is_empty() {
        let summary = text.trim().replace(['\r', '\n'], " ");
        return Err(ApiError::new(
            "tool_failed",
            if summary.is_empty() {
                "jcmd 未返回堆直方图".to_string()
            } else {
                format!(
                    "无法读取堆直方图：{}",
                    summary.chars().take(300).collect::<String>()
                )
            },
        ));
    }
    serde_json::to_value(parsed)
        .map_err(|e| ApiError::new("internal_error", format!("无法序列化堆直方图：{e}")))
}

// ===== VM 运行状态 =====

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct CommandLineInfo {
    pub jvm_args: Option<String>,
    pub java_command: Option<String>,
    pub java_class_path: Option<String>,
    pub launcher_type: Option<String>,
    pub raw: String,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct SystemProperty {
    pub key: String,
    pub value: String,
}

#[derive(Debug, Clone, Serialize, PartialEq, Default)]
#[serde(rename_all = "camelCase")]
pub struct OsMemoryInfo {
    pub rss_bytes: u64,
    pub peak_rss_bytes: Option<u64>,
    pub virtual_bytes: Option<u64>,
    pub commit_bytes: Option<u64>,
    pub peak_commit_bytes: Option<u64>,
    pub swap_bytes: Option<u64>,
    pub page_faults: Option<u64>,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct NativeMemoryCategory {
    pub name: String,
    pub reserved_bytes: u64,
    pub committed_bytes: u64,
}

#[derive(Debug, Clone, Serialize, PartialEq, Default)]
#[serde(rename_all = "camelCase")]
pub struct SpaceUsage {
    pub used_bytes: u64,
    pub committed_bytes: u64,
    pub capacity_bytes: Option<u64>,
    pub reserved_bytes: Option<u64>,
}

#[derive(Debug, Clone, Serialize, PartialEq, Default)]
#[serde(rename_all = "camelCase")]
pub struct MetaspaceInfo {
    pub loaders: Option<u64>,
    pub classes: Option<u64>,
    pub shared_classes: Option<u64>,
    pub non_class: SpaceUsage,
    pub class_space: SpaceUsage,
    pub total: SpaceUsage,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct CodeHeapSegment {
    pub name: String,
    pub size_bytes: u64,
    pub used_bytes: u64,
    pub max_used_bytes: u64,
    pub free_bytes: u64,
}

#[derive(Debug, Clone, Serialize, PartialEq, Default)]
#[serde(rename_all = "camelCase")]
pub struct CodeCacheInfo {
    pub size_bytes: u64,
    pub used_bytes: u64,
    pub max_used_bytes: u64,
    pub free_bytes: u64,
    pub blobs: Option<u64>,
    pub nmethods: Option<u64>,
    pub adapters: Option<u64>,
    pub full_count: Option<u64>,
    pub compilation_enabled: Option<bool>,
    pub segments: Vec<CodeHeapSegment>,
}

#[derive(Debug, Clone, Serialize, PartialEq, Default)]
#[serde(rename_all = "camelCase")]
pub struct NativeMemoryInfo {
    pub os: Option<OsMemoryInfo>,
    pub nmt_enabled: bool,
    pub nmt_total_reserved_bytes: Option<u64>,
    pub nmt_total_committed_bytes: Option<u64>,
    pub nmt_categories: Vec<NativeMemoryCategory>,
    pub java_heap_used_bytes: Option<u64>,
    pub java_heap_committed_bytes: Option<u64>,
    pub metaspace: Option<MetaspaceInfo>,
    pub code_cache: Option<CodeCacheInfo>,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct VmDiagnostics {
    pub version: Option<String>,
    pub uptime_ms: Option<u64>,
    pub flags: Vec<String>,
    pub command_line: Option<CommandLineInfo>,
    pub heap_info: Option<String>,
    pub heap_total_bytes: Option<u64>,
    pub heap_used_bytes: Option<u64>,
    pub classes_loaded: Option<u64>,
    pub classes_unloaded: Option<u64>,
    pub class_bytes_loaded: Option<u64>,
    pub class_bytes_unloaded: Option<u64>,
    pub class_load_time_ms: Option<f64>,
    pub compiler_compiled: Option<u64>,
    pub compiler_failed: Option<u64>,
    pub compiler_invalid: Option<u64>,
    pub compiler_time_ms: Option<f64>,
    pub compiler_failed_method: Option<String>,
    pub code_cache: Option<String>,
    pub classloader_stats: Option<String>,
    pub memory: NativeMemoryInfo,
    pub system_properties: Vec<SystemProperty>,
    pub warnings: Vec<String>,
}

pub fn parse_uptime_ms(text: &str) -> Option<u64> {
    let line = text
        .lines()
        .map(str::trim)
        .find(|line| !line.is_empty() && !line.ends_with(':'))?;
    let mut parts = line.split_whitespace();
    let number = parts.next()?.replace(',', ".");
    let value: f64 = number.parse().ok()?;
    let unit = parts.next().unwrap_or("s").to_lowercase();
    let ms = if unit.starts_with("ms") {
        value
    } else if unit.starts_with('s') {
        value * 1000.0
    } else if unit.starts_with('m') {
        value * 60_000.0
    } else if unit.starts_with('h') {
        value * 3_600_000.0
    } else {
        value * 1000.0
    };
    (ms.is_finite() && ms >= 0.0).then_some(ms.round() as u64)
}

pub fn parse_vm_flags(text: &str) -> Vec<String> {
    text.split_whitespace()
        .filter(|token| token.starts_with('-'))
        .map(|token| token.to_string())
        .collect()
}

pub fn parse_command_line(text: &str) -> Option<CommandLineInfo> {
    let raw = text.trim().to_string();
    if raw.is_empty() {
        return None;
    }
    let mut info = CommandLineInfo {
        jvm_args: None,
        java_command: None,
        java_class_path: None,
        launcher_type: None,
        raw,
    };
    for line in text.lines() {
        let line = line.trim();
        if let Some(rest) = line.strip_prefix("jvm_args:") {
            info.jvm_args = Some(rest.trim().to_string());
        } else if let Some(rest) = line.strip_prefix("java_command:") {
            info.java_command = Some(rest.trim().to_string());
        } else if let Some(rest) = line.strip_prefix("java_class_path (initial):") {
            info.java_class_path = Some(rest.trim().to_string());
        } else if let Some(rest) = line.strip_prefix("Launcher Type:") {
            info.launcher_type = Some(rest.trim().to_string());
        }
    }
    Some(info)
}

fn parse_kilobytes_after(line: &str, key: &str) -> Option<u64> {
    let index = line.find(key)?;
    let rest = line[index + key.len()..].trim_start();
    let digits: String = rest.chars().take_while(|ch| ch.is_ascii_digit()).collect();
    if digits.is_empty() {
        return None;
    }
    let after_digits = rest[digits.len()..].trim_start();
    if !after_digits.starts_with('K') && !after_digits.starts_with('k') {
        return None;
    }
    digits.parse::<u64>().ok().map(|value| value.saturating_mul(1024))
}

pub fn parse_heap_info(text: &str) -> (Option<u64>, Option<u64>) {
    let mut total = None;
    let mut used = None;
    for line in text.lines() {
        if total.is_none() {
            total = parse_kilobytes_after(line, "total ");
        }
        if used.is_none() {
            used = parse_kilobytes_after(line, "used ");
        }
    }
    (used, total)
}

pub fn parse_jstat_class(text: &str) -> Option<(u64, u64, u64, u64, f64)> {
    let lines: Vec<&str> = text
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect();
    let header_index = lines
        .iter()
        .position(|line| line.starts_with("Loaded") && line.contains("Unloaded"))?;
    let values: Vec<&str> = lines.get(header_index + 1)?.split_whitespace().collect();
    if values.len() < 5 {
        return None;
    }
    let loaded = values[0].parse::<u64>().ok()?;
    let bytes_loaded = values[1].replace(',', ".").parse::<f64>().ok()?;
    let unloaded = values[2].parse::<u64>().ok()?;
    let bytes_unloaded = values[3].replace(',', ".").parse::<f64>().ok()?;
    let time_sec = values[4].replace(',', ".").parse::<f64>().ok()?;
    Some((
        loaded,
        unloaded,
        (bytes_loaded.max(0.0) * 1024.0).round() as u64,
        (bytes_unloaded.max(0.0) * 1024.0).round() as u64,
        time_sec * 1000.0,
    ))
}

pub struct JstatCompiler {
    pub compiled: u64,
    pub failed: u64,
    pub invalid: u64,
    pub time_ms: f64,
    pub failed_method: Option<String>,
}

pub fn parse_jstat_compiler(text: &str) -> Option<JstatCompiler> {
    let lines: Vec<&str> = text
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect();
    let header_index = lines
        .iter()
        .position(|line| line.starts_with("Compiled") && line.contains("Failed"))?;
    let values: Vec<&str> = lines.get(header_index + 1)?.split_whitespace().collect();
    if values.len() < 4 {
        return None;
    }
    let compiled = values[0].parse::<u64>().ok()?;
    let failed = values[1].parse::<u64>().ok()?;
    let invalid = values[2].parse::<u64>().ok()?;
    let time_sec = values[3].replace(',', ".").parse::<f64>().ok()?;
    let failed_method = if values.len() > 5 {
        Some(values[5..].join(" "))
    } else {
        None
    };
    Some(JstatCompiler {
        compiled,
        failed,
        invalid,
        time_ms: time_sec * 1000.0,
        failed_method,
    })
}

fn parse_size_text(text: &str) -> Option<u64> {
    let trimmed = text.trim();
    let bytes = trimmed.as_bytes();
    let mut num_end = 0usize;
    while num_end < bytes.len() && (bytes[num_end].is_ascii_digit() || bytes[num_end] == b'.') {
        num_end += 1;
    }
    if num_end == 0 {
        return None;
    }
    let number: f64 = trimmed[..num_end].parse().ok()?;
    let unit_text = trimmed[num_end..].trim_start();
    let unit: String = unit_text
        .chars()
        .take_while(|ch| ch.is_ascii_alphabetic())
        .collect::<String>()
        .to_ascii_lowercase();
    let multiplier = match unit.as_str() {
        "" | "b" | "byte" | "bytes" => 1.0,
        "k" | "kb" | "kib" => 1024.0,
        "m" | "mb" | "mib" => 1024.0 * 1024.0,
        "g" | "gb" | "gib" => 1024.0 * 1024.0 * 1024.0,
        "t" | "tb" | "tib" => 1024.0 * 1024.0 * 1024.0 * 1024.0,
        _ => return None,
    };
    if !number.is_finite() || number < 0.0 {
        return None;
    }
    Some((number * multiplier).round() as u64)
}

fn token_value<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    line.split(|ch: char| ch.is_whitespace() || ch == ',' || ch == '(' || ch == ')')
        .filter_map(|token| token.split_once('='))
        .find(|(name, _)| name.trim() == key)
        .map(|(_, value)| value.trim())
}

fn size_token(line: &str, key: &str) -> Option<u64> {
    token_value(line, key).and_then(parse_size_text)
}

fn number_token(line: &str, key: &str) -> Option<u64> {
    token_value(line, key).and_then(|value| value.trim_end_matches(',').parse().ok())
}

fn parse_leading_digits(text: &str) -> Option<u64> {
    let digits: String = text.chars().take_while(|ch| ch.is_ascii_digit()).collect();
    if digits.is_empty() {
        None
    } else {
        digits.parse().ok()
    }
}

fn size_before_keyword(segment: &str, keyword: &str) -> Option<u64> {
    let trimmed = segment.trim().trim_end_matches(',');
    if !trimmed.ends_with(keyword) {
        return None;
    }
    let mut before = trimmed[..trimmed.len() - keyword.len()].trim_end();
    if before.ends_with(')') {
        if let Some(open) = before.rfind('(') {
            before = before[..open].trim_end();
        }
    }
    if let Some((_, rest)) = before.rsplit_once(':') {
        before = rest.trim();
    }
    parse_size_text(before)
}

fn usage_value(line: &str, keyword: &str) -> Option<u64> {
    line.split(',')
        .find_map(|segment| size_before_keyword(segment, keyword))
}

pub fn parse_metaspace(text: &str) -> Option<MetaspaceInfo> {
    let mut info = MetaspaceInfo::default();
    let mut found = false;
    let mut in_usage = false;
    let mut in_virtual = false;
    for raw_line in text.lines() {
        let line = raw_line.trim();
        if line.starts_with("Total Usage") {
            in_usage = true;
            in_virtual = false;
            found = true;
            let tokens: Vec<&str> = line.split_whitespace().collect();
            for (index, token) in tokens.iter().enumerate() {
                let clean = token.trim_matches(|ch| ch == ',' || ch == ':' || ch == ')');
                if clean == "loaders" && index > 0 {
                    info.loaders = parse_leading_digits(tokens[index - 1]);
                } else if clean == "classes" && index > 0 {
                    info.classes = parse_leading_digits(tokens[index - 1]);
                } else if token.starts_with('(') && index + 1 < tokens.len() && tokens[index + 1].starts_with("shared") {
                    info.shared_classes = parse_leading_digits(token.trim_start_matches('('));
                }
            }
            continue;
        }
        if line.starts_with("Chunk freelists")
            || line.starts_with("Internal statistics")
            || line.starts_with("Settings:")
        {
            in_usage = false;
            in_virtual = false;
            continue;
        }
        if line == "Virtual space:" {
            in_usage = false;
            in_virtual = true;
            continue;
        }
        if in_usage {
            let target = if line.starts_with("Non-Class:") {
                Some(&mut info.non_class)
            } else if line.starts_with("Class:") {
                Some(&mut info.class_space)
            } else if line.starts_with("Both:") {
                Some(&mut info.total)
            } else {
                None
            };
            if let Some(space) = target {
                found = true;
                space.capacity_bytes = usage_value(line, "capacity");
                space.committed_bytes = usage_value(line, "committed").unwrap_or(0);
                space.used_bytes = usage_value(line, "used").unwrap_or(0);
            }
        } else if in_virtual {
            let target = if line.starts_with("Non-class space:") {
                Some(&mut info.non_class)
            } else if line.starts_with("Class space:") {
                Some(&mut info.class_space)
            } else if line.starts_with("Both:") {
                Some(&mut info.total)
            } else {
                None
            };
            if let Some(space) = target {
                if let Some(reserved) = usage_value(line, "reserved") {
                    space.reserved_bytes = Some(reserved);
                }
                if space.committed_bytes == 0 {
                    if let Some(committed) = usage_value(line, "committed") {
                        space.committed_bytes = committed;
                    }
                }
            }
        }
    }
    found.then_some(info)
}

pub fn parse_code_cache(text: &str) -> Option<CodeCacheInfo> {
    let mut segments = Vec::new();
    let mut summary: Option<CodeCacheInfo> = None;
    for raw_line in text.lines() {
        let line = raw_line.trim();
        if line.starts_with("CodeHeap '") {
            if let Some(name_end) = line[10..].find('\'') {
                let name = line[10..10 + name_end].to_string();
                segments.push(CodeHeapSegment {
                    name,
                    size_bytes: size_token(line, "size").unwrap_or(0),
                    used_bytes: size_token(line, "used").unwrap_or(0),
                    max_used_bytes: size_token(line, "max_used").unwrap_or(0),
                    free_bytes: size_token(line, "free").unwrap_or(0),
                });
            }
        } else if line.starts_with("CodeCache:") {
            summary = Some(CodeCacheInfo {
                size_bytes: size_token(line, "size").unwrap_or(0),
                used_bytes: size_token(line, "used").unwrap_or(0),
                max_used_bytes: size_token(line, "max_used").unwrap_or(0),
                free_bytes: size_token(line, "free").unwrap_or(0),
                ..CodeCacheInfo::default()
            });
        } else if line.contains("total_blobs=") {
            if let Some(info) = summary.as_mut() {
                info.blobs = number_token(line, "total_blobs");
                info.nmethods = number_token(line, "nmethods");
                info.adapters = number_token(line, "adapters");
                info.full_count = number_token(line, "full_count");
            }
        } else if line.starts_with("Compilation:") {
            if let Some(info) = summary.as_mut() {
                info.compilation_enabled = Some(!line.contains("disabled"));
            }
        }
    }
    if let Some(mut info) = summary {
        info.segments = segments;
        return Some(info);
    }
    if !segments.is_empty() {
        let total: CodeCacheInfo = segments.iter().fold(CodeCacheInfo::default(), |mut acc, seg| {
            acc.size_bytes += seg.size_bytes;
            acc.used_bytes += seg.used_bytes;
            acc.max_used_bytes += seg.max_used_bytes;
            acc.free_bytes += seg.free_bytes;
            acc
        });
        let mut info = total;
        info.segments = segments;
        return Some(info);
    }
    None
}

pub fn parse_nmt_summary(
    text: &str,
) -> (Option<u64>, Option<u64>, Vec<NativeMemoryCategory>) {
    let mut total_reserved = None;
    let mut total_committed = None;
    let mut categories = Vec::new();
    for raw_line in text.lines() {
        let line = raw_line.trim();
        if line.starts_with("Total:") {
            total_reserved = size_token(line, "reserved");
            total_committed = size_token(line, "committed");
        } else if line.starts_with('-') {
            if let Some(open) = line.find("(reserved=") {
                let name = line[1..open].trim().to_string();
                if !name.is_empty() {
                    categories.push(NativeMemoryCategory {
                        name,
                        reserved_bytes: size_token(line, "reserved").unwrap_or(0),
                        committed_bytes: size_token(line, "committed").unwrap_or(0),
                    });
                }
            }
        }
    }
    (total_reserved, total_committed, categories)
}

pub fn vm_info(args: &Value) -> ApiResult<Value> {
    let pid = crate::required_pid(args)?;
    let hint = crate::optional_str(args, "runtimeHint");
    let resolved = ensure_target_alive(pid)?;
    let tools = jdk::locate_tools(resolved, hint)?;
    let mut warnings: Vec<String> = Vec::new();

    let run = |command: &str,
               extra: &[&str],
               timeout_secs: u64,
               warnings: &mut Vec<String>|
     -> Option<String> {
        let mut arguments = vec![resolved.to_string(), command.to_string()];
        arguments.extend(extra.iter().map(|arg| arg.to_string()));
        match jdk::run_tool(&tools.jcmd, &arguments, Duration::from_secs(timeout_secs)) {
            Ok(output) => {
                let combined = tool_text(&output);
                if looks_like_jcmd_error(&combined) || (!output.success && combined.trim().is_empty()) {
                    warnings.push(format!(
                        "{command} 失败：{}",
                        if combined.trim().is_empty() {
                            "无输出".to_string()
                        } else {
                            compact_preview(&combined, 220)
                        }
                    ));
                    None
                } else if output.success || !combined.trim().is_empty() {
                    Some(strip_jcmd_pid_prefix(&combined, resolved))
                } else {
                    warnings.push(format!("{command} 无输出"));
                    None
                }
            }
            Err(error) => {
                warnings.push(format!("{command} 失败：{}", error.message));
                None
            }
        }
    };

    let version = run("VM.version", &[], 5, &mut warnings).map(|text| text.trim().to_string());
    let uptime_text = run("VM.uptime", &[], 5, &mut warnings);
    let uptime_ms = uptime_text.as_deref().and_then(parse_uptime_ms);
    let flags_text = run("VM.flags", &[], 5, &mut warnings);
    let flags = flags_text
        .as_deref()
        .map(parse_vm_flags)
        .unwrap_or_default();
    let command_text = run("VM.command_line", &[], 5, &mut warnings);
    let command_line = command_text.as_deref().and_then(parse_command_line);
    let heap_text = run("GC.heap_info", &[], 6, &mut warnings);
    let (heap_used_bytes, heap_total_bytes) = heap_text
        .as_deref()
        .map(parse_heap_info)
        .unwrap_or((None, None));
    let code_cache = run("Compiler.codecache", &[], 6, &mut warnings)
        .map(|text| text.trim().to_string())
        .filter(|text| !text.is_empty());
    let classloader_stats = run("VM.classloader_stats", &[], 6, &mut warnings)
        .map(|text| text.trim().to_string())
        .filter(|text| !text.is_empty());
    let metaspace_text = run("VM.metaspace", &[], 6, &mut warnings)
        .map(|text| text.trim().to_string())
        .filter(|text| !text.is_empty());

    let system_properties = run("VM.system_properties", &[], 6, &mut warnings)
        .map(|text| {
            let mut props: Vec<SystemProperty> = crate::bytecode::parse_properties_text(&text)
                .into_iter()
                .map(|(key, value)| SystemProperty { key, value })
                .collect();
            props.sort_by(|a, b| a.key.cmp(&b.key));
            props
        })
        .unwrap_or_default();

    // Native Memory Tracking 需要启动参数开启；未开启时仍用 OS + JVM 已知区域提供实测拆解。
    let nmt_text = {
        let arguments = vec![
            resolved.to_string(),
            "VM.native_memory".to_string(),
            "summary".to_string(),
        ];
        jdk::run_tool(&tools.jcmd, &arguments, Duration::from_secs(8))
            .ok()
            .and_then(|output| {
                let text = strip_jcmd_pid_prefix(&tool_text(&output), resolved);
                let lowered = text.to_lowercase();
                if text.trim().is_empty()
                    || looks_like_jcmd_error(&text)
                    || lowered.contains("native memory tracking is not enabled")
                    || lowered.contains("nmt is not enabled")
                    || lowered.contains("not enabled")
                {
                    None
                } else {
                    Some(text.trim().to_string())
                }
            })
    };
    let (nmt_total_reserved_bytes, nmt_total_committed_bytes, nmt_categories) =
        match nmt_text.as_deref() {
            Some(text) => parse_nmt_summary(text),
            None => (None, None, Vec::new()),
        };
    let nmt_enabled =
        nmt_text.is_some() && (nmt_total_reserved_bytes.is_some() || !nmt_categories.is_empty());
    let os_memory = crate::process::process_memory_details(resolved).map(|details| OsMemoryInfo {
        rss_bytes: details.rss_bytes,
        peak_rss_bytes: details.peak_rss_bytes,
        virtual_bytes: details.virtual_bytes,
        commit_bytes: details.commit_bytes,
        peak_commit_bytes: details.peak_commit_bytes,
        swap_bytes: details.swap_bytes,
        page_faults: details.page_faults,
    });
    let memory = NativeMemoryInfo {
        os: os_memory,
        nmt_enabled,
        nmt_total_reserved_bytes,
        nmt_total_committed_bytes,
        nmt_categories,
        java_heap_used_bytes: heap_used_bytes,
        java_heap_committed_bytes: heap_total_bytes,
        metaspace: metaspace_text.as_deref().and_then(parse_metaspace),
        code_cache: code_cache.as_deref().and_then(parse_code_cache),
    };

    let mut classes_loaded = None;
    let mut classes_unloaded = None;
    let mut class_bytes_loaded = None;
    let mut class_bytes_unloaded = None;
    let mut class_load_time_ms = None;
    let mut compiler_compiled = None;
    let mut compiler_failed = None;
    let mut compiler_invalid = None;
    let mut compiler_time_ms = None;
    let mut compiler_failed_method = None;
    if let Some(jstat) = tools.jstat.as_ref() {
        let output = jdk::run_tool(
            jstat,
            &["-class".to_string(), resolved.to_string()],
            Duration::from_secs(5),
        );
        match output {
            Ok(output) => {
                if let Some((loaded, unloaded, bytes_loaded, bytes_unloaded, time_ms)) =
                    parse_jstat_class(&output.stdout)
                {
                    classes_loaded = Some(loaded);
                    classes_unloaded = Some(unloaded);
                    class_bytes_loaded = Some(bytes_loaded);
                    class_bytes_unloaded = Some(bytes_unloaded);
                    class_load_time_ms = Some((time_ms * 100.0).round() / 100.0);
                } else {
                    warnings.push("jstat -class 输出无法解析".to_string());
                }
            }
            Err(error) => warnings.push(format!("jstat -class 失败：{}", error.message)),
        }
        match jdk::run_tool(
            jstat,
            &["-compiler".to_string(), resolved.to_string()],
            Duration::from_secs(5),
        ) {
            Ok(output) => {
                if let Some(compiler) = parse_jstat_compiler(&output.stdout) {
                    compiler_compiled = Some(compiler.compiled);
                    compiler_failed = Some(compiler.failed);
                    compiler_invalid = Some(compiler.invalid);
                    compiler_time_ms = Some((compiler.time_ms * 100.0).round() / 100.0);
                    compiler_failed_method = compiler.failed_method;
                }
            }
            Err(error) => warnings.push(format!("jstat -compiler 失败：{}", error.message)),
        }
    } else {
        warnings.push("未找到 jstat，无法读取类加载与编译器统计".to_string());
    }

    let result = VmDiagnostics {
        version,
        uptime_ms,
        flags,
        command_line,
        heap_info: heap_text.map(|text| text.trim().to_string()),
        heap_total_bytes,
        heap_used_bytes,
        classes_loaded,
        classes_unloaded,
        class_bytes_loaded,
        class_bytes_unloaded,
        class_load_time_ms,
        compiler_compiled,
        compiler_failed,
        compiler_invalid,
        compiler_time_ms,
        compiler_failed_method,
        code_cache,
        classloader_stats,
        memory,
        system_properties,
        warnings,
    };
    if result.version.is_none()
        && result.uptime_ms.is_none()
        && result.flags.is_empty()
        && result.command_line.is_none()
        && result.heap_info.is_none()
    {
        return Err(ApiError::new(
            "tool_failed",
            format!(
                "无法读取 JVM 运行信息：{}",
                result.warnings.join("；")
            ),
        ));
    }
    serde_json::to_value(result)
        .map_err(|e| ApiError::new("internal_error", format!("无法序列化 VM 信息：{e}")))
}

// ===== JVM 性能计数器 =====

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct PerfCounterEntry {
    pub key: String,
    pub value: String,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct PerfCountersResult {
    pub count: usize,
    pub entries: Vec<PerfCounterEntry>,
}

pub fn parse_perf_counters(text: &str) -> PerfCountersResult {
    let mut entries = Vec::new();
    for line in text.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some((key, value)) = line.split_once('=') {
            let key = key.trim();
            if key.is_empty() {
                continue;
            }
            entries.push(PerfCounterEntry {
                key: key.to_string(),
                value: value.trim().to_string(),
            });
        }
    }
    entries.sort_by(|a, b| a.key.cmp(&b.key));
    PerfCountersResult {
        count: entries.len(),
        entries,
    }
}

pub fn perf_counters(args: &Value) -> ApiResult<Value> {
    let pid = crate::required_pid(args)?;
    let hint = crate::optional_str(args, "runtimeHint");
    let text = run_jcmd_text(pid, hint, "PerfCounter.print", &[], Duration::from_secs(10))?;
    let parsed = parse_perf_counters(&text);
    if parsed.entries.is_empty() {
        let summary = text.trim().replace(['\r', '\n'], " ");
        return Err(ApiError::new(
            "tool_failed",
            if summary.is_empty() {
                "jcmd 未返回性能计数器".to_string()
            } else {
                format!(
                    "无法读取性能计数器：{}",
                    summary.chars().take(300).collect::<String>()
                )
            },
        ));
    }
    serde_json::to_value(parsed)
        .map_err(|e| ApiError::new("internal_error", format!("无法序列化性能计数器：{e}")))
}

#[cfg(test)]
mod tests {
    use super::*;

    const SAMPLE_THREAD_DUMP: &str = r#"2026-12-22 12:00:00
Full thread dump OpenJDK 64-Bit Server VM (21.0.5+11 mixed mode, sharing):

"Server thread" #23 prio=5 os_prio=0 cpu=123.45ms elapsed=67.89s tid=0x000001 nid=0x1234 waiting on condition  [0x00007f]
   java.lang.Thread.State: TIMED_WAITING (parking)
        at jdk.internal.misc.Unsafe.park(java.base@21.0.5/Native Method)
        - parking to wait for  <0x0000000712345678> (a java.util.concurrent.locks.AbstractQueuedSynchronizer$ConditionObject)
        at java.util.concurrent.locks.LockSupport.parkNanos(java.base@21.0.5/LockSupport.java:269)
        at net.minecraft.server.MinecraftServer.tickServer(MinecraftServer.java:1234)

"Worker-B" #24 daemon prio=5 os_prio=0 cpu=12.00ms elapsed=67.00s tid=0x000002 nid=0x1235 waiting for monitor entry  [0x00007e]
   java.lang.Thread.State: BLOCKED (on object monitor)
        at com.example.World.copyChunk(World.java:18)
        - waiting to lock <0x0000000712345678> (a java.lang.Object)

"main" #1 prio=5 os_prio=0 cpu=5.00ms elapsed=70.00s tid=0x000003 nid=0x1236 runnable  [0x00007d]
   java.lang.Thread.State: RUNNABLE
        at java.net.PlainSocketImpl.socketAccept(java.base@21.0.5/PlainSocketImpl.java:)

JNI global refs: 25, weak refs: 0

Found one Java-level deadlock:
=============================
"Worker-B":
  waiting to lock monitor 0x1 (object 0x2, a java.lang.Object),
  which is held by "Server thread"
"Server thread":
  waiting to lock monitor 0x3 (object 0x4, a java.lang.Object),
  which is held by "Worker-B"

Found 1 deadlock.
"#;

    #[test]
    fn parses_thread_dump_with_states_and_deadlock() {
        let parsed = parse_thread_dump(SAMPLE_THREAD_DUMP);
        assert_eq!(parsed.total_threads, 3);
        assert_eq!(parsed.runnable, 1);
        assert_eq!(parsed.blocked, 1);
        assert_eq!(parsed.timed_waiting, 1);
        assert_eq!(parsed.waiting, 0);
        assert_eq!(parsed.deadlocks, 1);
        assert_eq!(parsed.deadlock_threads, vec!["Worker-B", "Server thread"]);
        let server = &parsed.threads[0];
        assert_eq!(server.name, "Server thread");
        assert!(!server.daemon);
        assert_eq!(server.priority, Some(5));
        assert_eq!(server.state, "TIMED_WAITING");
        assert!(server.top_frame.as_deref().unwrap().contains("Unsafe.park"));
        assert!(server.frames.iter().any(|line| line.contains("MinecraftServer.tickServer")));
        let worker = &parsed.threads[1];
        assert!(worker.daemon);
        assert_eq!(worker.state, "BLOCKED");
        assert!(worker.frames.iter().any(|line| line.contains("waiting to lock")));
    }

    const SAMPLE_HISTOGRAM: &str = r#" num     #instances         #bytes  class name (module)
-------------------------------------------------------
   1:        123456       12345678  [B (java.base@21.0.5)
   2:         50000        4000000  java.lang.String (java.base@21.0.5)
   3:         10000         800000  com.example.Chunk
Total         183456       17145678
"#;

    #[test]
    fn parses_heap_histogram() {
        let parsed = parse_heap_histogram(SAMPLE_HISTOGRAM);
        assert_eq!(parsed.class_count, 3);
        assert_eq!(parsed.total_instances, 183456);
        assert_eq!(parsed.total_bytes, 17145678);
        assert_eq!(parsed.entries[0].class_name, "[B");
        assert_eq!(parsed.entries[0].module.as_deref(), Some("java.base@21.0.5"));
        assert_eq!(parsed.entries[0].instances, 123456);
        assert_eq!(parsed.entries[2].bytes, 800000);
        assert!(!parsed.truncated);
    }

    #[test]
    fn parses_vm_diagnostic_fields() {
        assert_eq!(parse_uptime_ms("1234.567 s\n"), Some(1_234_567));
        assert_eq!(parse_uptime_ms("2500 ms"), Some(2500));
        assert_eq!(
            parse_vm_flags("-XX:ActiveProcessorCount=8 -Xmx4g -XX:+UseG1GC"),
            vec![
                "-XX:ActiveProcessorCount=8".to_string(),
                "-Xmx4g".to_string(),
                "-XX:+UseG1GC".to_string()
            ]
        );
        let heap = " garbage-first heap   total 4194304K, used 524288K [0x00000000, 0x100000000)\n  region size 2048K, 4 young (8192K), 2 survivors (4096K)\n Metaspace       used 12345K, committed 12800K";
        assert_eq!(parse_heap_info(heap), (Some(524288 * 1024), Some(4194304 * 1024)));
        let jstat = "Loaded  Bytes  Unloaded  Bytes     Time\n  1234  2345.6      12    34.5       0.12\n";
        let (loaded, unloaded, bytes_loaded, bytes_unloaded, time_ms) =
            parse_jstat_class(jstat).unwrap();
        assert_eq!(loaded, 1234);
        assert_eq!(unloaded, 12);
        assert_eq!(bytes_loaded, (2345.6_f64 * 1024.0).round() as u64);
        assert_eq!(bytes_unloaded, (34.5_f64 * 1024.0).round() as u64);
        assert!((time_ms - 120.0).abs() < 0.001);
        let cl = parse_command_line("jvm_args: -Xmx4g\njava_command: server.jar\nLauncher Type: SUN_STANDARD\n").unwrap();
        assert_eq!(cl.jvm_args.as_deref(), Some("-Xmx4g"));
        assert_eq!(cl.java_command.as_deref(), Some("server.jar"));
        assert_eq!(cl.launcher_type.as_deref(), Some("SUN_STANDARD"));
    }

    #[test]
    fn parses_jstat_compiler_and_perf_counters() {
        let text = "Compiled Failed Invalid   Time   FailedType FailedMethod\n    1234      1       0     2.50           0\n";
        let parsed = parse_jstat_compiler(text).unwrap();
        assert_eq!(parsed.compiled, 1234);
        assert_eq!(parsed.failed, 1);
        assert_eq!(parsed.invalid, 0);
        assert!((parsed.time_ms - 2500.0).abs() < 0.001);
        assert!(parsed.failed_method.is_none());

        let counters = parse_perf_counters(
            "# comment\njava.threads.live=42\nsun.gc.generation.0.space.0.used=1024\njava.rt.vmArgs=-Xmx4g\ninvalid\n",
        );
        assert_eq!(counters.count, 3);
        assert_eq!(counters.entries[0].key, "java.rt.vmArgs");
        assert_eq!(counters.entries[0].value, "-Xmx4g");
        assert_eq!(counters.entries[1].key, "java.threads.live");
        assert_eq!(counters.entries[1].value, "42");
    }

    #[test]
    fn parses_native_memory_views() {
        let nmt = "Native Memory Tracking:\n\nTotal: reserved=1234567KB, committed=123456KB\n-                 Java Heap (reserved=262144KB, committed=204800KB)\n                            (mmap: reserved=262144KB, committed=204800KB)\n-                     Class (reserved=1048576KB, committed=40960KB)\n-                    Thread (reserved=12345KB, committed=12345KB)\n";
        let (reserved, committed, categories) = parse_nmt_summary(nmt);
        assert_eq!(reserved, Some(1234567 * 1024));
        assert_eq!(committed, Some(123456 * 1024));
        assert_eq!(categories.len(), 3);
        assert_eq!(categories[0].name, "Java Heap");
        assert_eq!(categories[0].committed_bytes, 204800 * 1024);
        assert_eq!(categories[1].name, "Class");

        let metaspace = "Total Usage - 2 loaders, 573 classes (559 shared):\n  Non-Class:    2 chunks,      4.00 MB capacity,  196.00 KB (  5%) committed,   142.87 KB (  3%) used,    53.13 KB (  1%) free\n      Class:    2 chunks,    258.00 KB capacity,   66.00 KB ( 26%) committed,     7.50 KB (  3%) used,    58.50 KB ( 23%) free\n       Both:    4 chunks,      4.26 MB capacity,  262.00 KB (  6%) committed,   150.37 KB (  3%) used,   111.63 KB (  3%) free\n\nVirtual space:\n  Non-class space:       64.00 MB reserved,     256.00 KB ( <1%) committed,  1 nodes.\n      Class space:        1.00 GB reserved,     128.00 KB ( <1%) committed,  1 nodes.\n             Both:        1.06 GB reserved,     384.00 KB ( <1%) committed.\n";
        let parsed = parse_metaspace(metaspace).expect("metaspace should parse");
        assert_eq!(parsed.loaders, Some(2));
        assert_eq!(parsed.classes, Some(573));
        assert_eq!(parsed.shared_classes, Some(559));
        assert_eq!(parsed.non_class.capacity_bytes, Some((4.0 * 1024.0 * 1024.0) as u64));
        assert_eq!(parsed.non_class.committed_bytes, 196 * 1024);
        assert_eq!(parsed.non_class.used_bytes, (142.87_f64 * 1024.0).round() as u64);
        assert_eq!(parsed.class_space.used_bytes, (7.5_f64 * 1024.0).round() as u64);
        assert_eq!(parsed.non_class.reserved_bytes, Some((64.0 * 1024.0 * 1024.0) as u64));
        assert_eq!(parsed.class_space.reserved_bytes, Some(1024 * 1024 * 1024));

        let cache = "CodeHeap 'non-profiled nmethods': size=119168Kb used=18Kb max_used=18Kb free=119150Kb\n bounds [0x0, 0x1, 0x2]\nCodeHeap 'profiled nmethods': size=119104Kb used=92Kb max_used=92Kb free=119011Kb\nCodeHeap 'non-nmethods': size=7488Kb used=1139Kb max_used=2271Kb free=6348Kb\nCodeCache: size=245760Kb, used=1249Kb, max_used=2381Kb, free=244509Kb\n total_blobs=381, nmethods=74, adapters=212, full_count=0\nCompilation: enabled, stopped_count=0, restarted_count=0\n";
        let parsed_cache = parse_code_cache(cache).expect("code cache should parse");
        assert_eq!(parsed_cache.size_bytes, 245760 * 1024);
        assert_eq!(parsed_cache.used_bytes, 1249 * 1024);
        assert_eq!(parsed_cache.blobs, Some(381));
        assert_eq!(parsed_cache.nmethods, Some(74));
        assert_eq!(parsed_cache.adapters, Some(212));
        assert_eq!(parsed_cache.compilation_enabled, Some(true));
        assert_eq!(parsed_cache.segments.len(), 3);
        assert_eq!(parsed_cache.segments[0].name, "non-profiled nmethods");
    }

    #[test]
    fn detects_jcmd_attach_errors_but_not_normal_output() {
        assert!(looks_like_jcmd_error(
            "com.sun.tools.attach.AttachNotSupportedException: 拒绝访问。\n\tat jdk.attach/sun.tools.attach.VirtualMachineImpl.<init>"
        ));
        assert!(looks_like_jcmd_error("Process not found"));
        assert!(!looks_like_jcmd_error(
            "Full thread dump OpenJDK 64-Bit Server VM (21.0.5+11 mixed mode):"
        ));
        assert!(!looks_like_jcmd_error("Native Memory Tracking://nTotal: reserved=123KB, committed=45KB"));
    }
}
