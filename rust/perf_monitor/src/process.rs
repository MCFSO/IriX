//! 本机 Java 进程的原生指标。
//!
//! 这里只做无侵入的进程观测（CPU 时间、RSS、线程数），不 suspend JVM，也不读取
//! 进程内存。CPU 使用率由相邻两次采样的 CPU 时间差计算，避免常驻后台线程。

use std::collections::HashMap;
use std::collections::VecDeque;
use std::sync::{Mutex, OnceLock};
use std::time::Instant;

pub use platform::{process_image, process_memory_details, process_stats};

/// 目标 PID 是否仍然存活。
///
/// 以进程表快照为准，而不是 PID 缓存或 OpenProcess 句柄；进程退出后缓存里的
/// JVM 映射可能仍指向旧 PID，诊断入口必须先调用本函数拦截陈旧 PID。
pub fn process_exists(pid: u32) -> bool {
    pid > 0 && platform::process_table().iter().any(|node| node.pid == pid)
}

struct ProcessNode {
    pid: u32,
    parent_pid: u32,
    name: String,
}

fn is_java_process_name(name: &str) -> bool {
    let name = name.to_ascii_lowercase();
    matches!(name.as_str(), "java" | "java.exe" | "javaw" | "javaw.exe")
}

fn candidate_pids(root_pid: u32, table: Vec<ProcessNode>) -> Vec<u32> {
    let by_pid: HashMap<u32, &ProcessNode> = table.iter().map(|node| (node.pid, node)).collect();
    let mut children: HashMap<u32, Vec<u32>> = HashMap::new();
    for node in &table {
        if node.pid != node.parent_pid {
            children.entry(node.parent_pid).or_default().push(node.pid);
        }
    }
    let root_is_java = by_pid
        .get(&root_pid)
        .is_some_and(|node| is_java_process_name(&node.name));
    let mut candidates = Vec::new();
    if root_is_java {
        candidates.push(root_pid);
    }
    let mut queue = VecDeque::from([root_pid]);
    let mut visited = std::collections::HashSet::from([root_pid]);
    while let Some(pid) = queue.pop_front() {
        let Some(child_pids) = children.get(&pid) else {
            continue;
        };
        for child_pid in child_pids {
            if !visited.insert(*child_pid) {
                continue;
            }
            queue.push_back(*child_pid);
            if let Some(node) = by_pid.get(child_pid) {
                if is_java_process_name(&node.name) {
                    candidates.push(*child_pid);
                }
            }
        }
    }
    if candidates.is_empty() {
        candidates.push(root_pid);
    }
    candidates
}

fn pid_cache() -> &'static Mutex<HashMap<u32, u32>> {
    static CACHE: OnceLock<Mutex<HashMap<u32, u32>>> = OnceLock::new();
    CACHE.get_or_init(|| Mutex::new(HashMap::new()))
}

/// 把 ServerProcessManager 的根 PID（可能是 `cmd.exe` / Java shim / 启动脚本）
/// 解析为真正加载了 JVM 的后代 Java 进程。直接运行 JDK `java` 时就是原 PID。
pub fn jvm_candidates(root_pid: u32) -> Vec<u32> {
    let table = platform::process_table();
    candidate_pids(root_pid, table)
}

pub fn remember_jvm_pid(source_pid: u32, target_pid: u32) {
    if let Ok(mut cache) = pid_cache().lock() {
        cache.insert(source_pid, target_pid);
        cache.insert(target_pid, target_pid);
    }
}

/// sample/start/stop 等操作使用的目标 PID。probe 会把 attach 成功的目标写入缓存；
/// 缓存未命中时退回到进程树中最深的 Java 后代。
pub fn resolve_jvm_pid(source_pid: u32) -> u32 {
    if let Ok(cache) = pid_cache().lock() {
        if let Some(target_pid) = cache.get(&source_pid) {
            return *target_pid;
        }
    }
    let candidates = jvm_candidates(source_pid);
    let target_pid = *candidates.last().unwrap_or(&source_pid);
    remember_jvm_pid(source_pid, target_pid);
    target_pid
}

#[derive(Debug, Clone)]
pub struct ProcessStats {
    pub cpu_seconds: f64,
    pub rss_bytes: u64,
    pub thread_count: Option<u32>,
}

#[derive(Debug, Clone, Default)]
pub struct ProcessMemoryDetails {
    pub rss_bytes: u64,
    pub peak_rss_bytes: Option<u64>,
    pub virtual_bytes: Option<u64>,
    pub commit_bytes: Option<u64>,
    pub peak_commit_bytes: Option<u64>,
    pub swap_bytes: Option<u64>,
    pub page_faults: Option<u64>,
}

#[derive(Clone, Copy)]
struct CpuPoint {
    at: Instant,
    cpu_seconds: f64,
}

fn cpu_cache() -> &'static Mutex<HashMap<u32, CpuPoint>> {
    static CACHE: OnceLock<Mutex<HashMap<u32, CpuPoint>>> = OnceLock::new();
    CACHE.get_or_init(|| Mutex::new(HashMap::new()))
}

/// 由 Rust 保存上次 CPU 时间点，返回占整机逻辑核心容量的百分比（0–100）。
pub fn cpu_percent(pid: u32, cpu_seconds: f64) -> Option<f64> {
    let now = Instant::now();
    let mut cache = cpu_cache().lock().ok()?;
    let previous = cache.insert(
        pid,
        CpuPoint {
            at: now,
            cpu_seconds,
        },
    );
    let previous = previous?;
    let elapsed = now.duration_since(previous.at).as_secs_f64();
    if elapsed < 0.05 {
        return None;
    }
    let delta_cpu = (cpu_seconds - previous.cpu_seconds).max(0.0);
    let cores = std::thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(1) as f64;
    Some(((delta_cpu / elapsed / cores) * 100.0).clamp(0.0, 100.0))
}

#[cfg(windows)]
mod platform {
    use super::ProcessNode;
    use super::ProcessStats;
    use crate::{ApiError, ApiResult};
    use std::ffi::OsString;
    use std::os::windows::ffi::OsStringExt;
    use std::path::PathBuf;
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Diagnostics::ToolHelp::{
        CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W,
        TH32CS_SNAPPROCESS,
    };
    use windows_sys::Win32::System::ProcessStatus::{
        GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS,
    };
    use windows_sys::Win32::System::Threading::{
        GetProcessTimes, OpenProcess, QueryFullProcessImageNameW, PROCESS_QUERY_INFORMATION,
        PROCESS_QUERY_LIMITED_INFORMATION, PROCESS_VM_READ,
    };

    pub fn process_table() -> Vec<ProcessNode> {
        let mut result = Vec::new();
        unsafe {
            let snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
            if snapshot.is_null() {
                return result;
            }
            let mut entry: PROCESSENTRY32W = std::mem::zeroed();
            entry.dwSize = std::mem::size_of::<PROCESSENTRY32W>() as u32;
            if Process32FirstW(snapshot, &mut entry) != 0 {
                loop {
                    let length = entry
                        .szExeFile
                        .iter()
                        .position(|unit| *unit == 0)
                        .unwrap_or(entry.szExeFile.len());
                    let name = OsString::from_wide(&entry.szExeFile[..length])
                        .to_string_lossy()
                        .into_owned();
                    result.push(ProcessNode {
                        pid: entry.th32ProcessID,
                        parent_pid: entry.th32ParentProcessID,
                        name,
                    });
                    if Process32NextW(snapshot, &mut entry) == 0 {
                        break;
                    }
                }
            }
            CloseHandle(snapshot);
        }
        result
    }

    fn filetime_ticks(low: u32, high: u32) -> u64 {
        ((high as u64) << 32) | low as u64
    }

    unsafe fn handle_cpu_and_memory(handle: *mut core::ffi::c_void) -> Option<(f64, u64)> {
        let mut creation = Default::default();
        let mut exit = Default::default();
        let mut kernel = Default::default();
        let mut user = Default::default();
        if GetProcessTimes(handle, &mut creation, &mut exit, &mut kernel, &mut user) == 0 {
            return None;
        }
        let ticks = filetime_ticks(kernel.dwLowDateTime, kernel.dwHighDateTime)
            .saturating_add(filetime_ticks(user.dwLowDateTime, user.dwHighDateTime));
        let cpu_seconds = ticks as f64 / 10_000_000.0;

        let mut counters: PROCESS_MEMORY_COUNTERS = std::mem::zeroed();
        counters.cb = std::mem::size_of::<PROCESS_MEMORY_COUNTERS>() as u32;
        if GetProcessMemoryInfo(handle, &mut counters, counters.cb) == 0 {
            return None;
        }
        Some((cpu_seconds, counters.WorkingSetSize as u64))
    }

    pub fn process_image(pid: u32) -> Option<PathBuf> {
        unsafe {
            let handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
            if handle.is_null() {
                return None;
            }
            let mut buffer = vec![0u16; 32768];
            let mut length = buffer.len() as u32;
            let ok = QueryFullProcessImageNameW(handle, 0, buffer.as_mut_ptr(), &mut length);
            CloseHandle(handle);
            if ok == 0 || length == 0 {
                return None;
            }
            Some(PathBuf::from(OsString::from_wide(
                &buffer[..length as usize],
            )))
        }
    }

    pub fn process_stats(pid: u32) -> ApiResult<ProcessStats> {
        unsafe {
            let mut handle = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, 0, pid);
            if handle.is_null() {
                // 某些受限进程不允许 PROCESS_VM_READ，但仍可通过 LIMITED 读取 CPU。
                handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | PROCESS_VM_READ, 0, pid);
            }
            if handle.is_null() {
                return Err(ApiError::new(
                    "process_not_found",
                    format!("无法打开进程 {pid}，实例可能已停止或 PID 已变化"),
                ));
            }
            let cpu_and_memory = handle_cpu_and_memory(handle);
            if cpu_and_memory.is_none() {
                let limited_handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
                let fallback = if !limited_handle.is_null() {
                    handle_cpu_and_memory(limited_handle)
                } else {
                    None
                };
                if !limited_handle.is_null() {
                    CloseHandle(limited_handle);
                }
                CloseHandle(handle);
                return match fallback {
                    Some((cpu_seconds, rss_bytes)) => Ok(ProcessStats {
                        cpu_seconds,
                        rss_bytes,
                        thread_count: None,
                    }),
                    None => Err(ApiError::new(
                        "process_not_found",
                        format!("读取进程 {pid} 的原生指标失败，实例可能已停止"),
                    )),
                };
            }
            let (cpu_seconds, rss_bytes) = cpu_and_memory.unwrap();
            CloseHandle(handle);
            Ok(ProcessStats {
                cpu_seconds,
                rss_bytes,
                thread_count: None,
            })
        }
    }

    pub fn process_memory_details(pid: u32) -> Option<super::ProcessMemoryDetails> {
        unsafe {
            let mut handle = OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, 0, pid);
            if handle.is_null() {
                handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
            }
            if handle.is_null() {
                return None;
            }
            let mut counters: PROCESS_MEMORY_COUNTERS = std::mem::zeroed();
            counters.cb = std::mem::size_of::<PROCESS_MEMORY_COUNTERS>() as u32;
            let ok = GetProcessMemoryInfo(handle, &mut counters, counters.cb);
            CloseHandle(handle);
            if ok == 0 {
                return None;
            }
            Some(super::ProcessMemoryDetails {
                rss_bytes: counters.WorkingSetSize as u64,
                peak_rss_bytes: Some(counters.PeakWorkingSetSize as u64),
                virtual_bytes: None,
                commit_bytes: Some(counters.PagefileUsage as u64),
                peak_commit_bytes: Some(counters.PeakPagefileUsage as u64),
                swap_bytes: None,
                page_faults: Some(counters.PageFaultCount as u64),
            })
        }
    }
}

#[cfg(target_os = "linux")]
mod platform {
    use super::ProcessNode;
    use super::ProcessStats;
    use crate::{ApiError, ApiResult};
    use std::fs;
    use std::path::PathBuf;

    pub fn process_table() -> Vec<ProcessNode> {
        let mut result = Vec::new();
        let Ok(entries) = fs::read_dir("/proc") else {
            return result;
        };
        for entry in entries.flatten() {
            let Some(pid) = entry.file_name().to_string_lossy().parse::<u32>().ok() else {
                continue;
            };
            let Ok(stat) = fs::read_to_string(format!("/proc/{pid}/stat")) else {
                continue;
            };
            let Some(open_paren) = stat.find('(') else {
                continue;
            };
            let Some(close_paren) = stat.rfind(')') else {
                continue;
            };
            if close_paren <= open_paren {
                continue;
            }
            let name = stat[open_paren + 1..close_paren].to_string();
            let fields: Vec<&str> = stat[close_paren + 1..].split_whitespace().collect();
            let Some(parent_pid) = fields.get(1).and_then(|value| value.parse::<u32>().ok()) else {
                continue;
            };
            result.push(ProcessNode {
                pid,
                parent_pid,
                name,
            });
        }
        result
    }

    pub fn process_image(pid: u32) -> Option<PathBuf> {
        fs::read_link(format!("/proc/{pid}/exe")).ok()
    }

    pub fn process_stats(pid: u32) -> ApiResult<ProcessStats> {
        let stat = fs::read_to_string(format!("/proc/{pid}/stat")).map_err(|_| {
            ApiError::new(
                "process_not_found",
                format!("无法读取进程 {pid}，实例可能已停止或 PID 已变化"),
            )
        })?;
        let close_paren = stat.rfind(')').ok_or_else(|| {
            ApiError::new(
                "process_not_found",
                format!("无法解析进程 {pid} 的原生指标"),
            )
        })?;
        let fields: Vec<&str> = stat[close_paren + 1..].split_whitespace().collect();
        if fields.len() < 22 {
            return Err(ApiError::new(
                "process_not_found",
                format!("无法解析进程 {pid} 的原生指标"),
            ));
        }
        let utime: f64 = fields[11].parse().unwrap_or(0.0);
        let stime: f64 = fields[12].parse().unwrap_or(0.0);
        let threads: Option<u32> = fields[17].parse().ok();
        let rss_pages: f64 = fields[21].parse().unwrap_or(0.0);
        let ticks_per_second = unsafe { libc::sysconf(libc::_SC_CLK_TCK) }.max(1) as f64;
        let page_size = unsafe { libc::sysconf(libc::_SC_PAGESIZE) }.max(1) as f64;
        Ok(ProcessStats {
            cpu_seconds: (utime + stime) / ticks_per_second,
            rss_bytes: (rss_pages * page_size).max(0.0) as u64,
            thread_count: threads,
        })
    }

    fn parse_status_kb(status: &str, key: &str) -> Option<u64> {
        let line = status.lines().find(|line| line.trim_start().starts_with(key))?;
        let rest = line.split_once(':')?.1.trim();
        let number: String = rest.chars().take_while(|ch| ch.is_ascii_digit()).collect();
        let kb: u64 = number.parse().ok()?;
        Some(kb.saturating_mul(1024))
    }

    pub fn process_memory_details(pid: u32) -> Option<super::ProcessMemoryDetails> {
        let status = fs::read_to_string(format!("/proc/{pid}/status")).ok()?;
        let rss_bytes = parse_status_kb(&status, "VmRSS:")?;
        let peak_rss_bytes = parse_status_kb(&status, "VmHWM:");
        let virtual_bytes = parse_status_kb(&status, "VmSize:");
        let swap_bytes = parse_status_kb(&status, "VmSwap:");
        let page_faults = fs::read_to_string(format!("/proc/{pid}/stat"))
            .ok()
            .and_then(|stat| {
                let close = stat.rfind(')')?;
                let fields: Vec<&str> = stat[close + 1..].split_whitespace().collect();
                let minflt: u64 = fields.get(7)?.parse().ok()?;
                let majflt: u64 = fields.get(9)?.parse().ok()?;
                Some(minflt.saturating_add(majflt))
            });
        Some(super::ProcessMemoryDetails {
            rss_bytes,
            peak_rss_bytes,
            virtual_bytes,
            commit_bytes: None,
            peak_commit_bytes: None,
            swap_bytes,
            page_faults,
        })
    }
}

#[cfg(target_os = "macos")]
mod platform {
    use super::ProcessNode;
    use super::ProcessStats;
    use crate::jdk::run_tool;
    use crate::{ApiError, ApiResult};
    use std::path::{Path, PathBuf};
    use std::time::Duration;

    /// 通过 `ps` 取输出。复用 `jdk::run_tool` 的 ECHILD 容忍逻辑：同进程的
    /// Dart VM 回收子进程后退出状态不可得，但只要 stdout 有内容就仍可解析。
    fn run_ps(args: &[&str], timeout: Duration) -> ApiResult<String> {
        let args: Vec<String> = args.iter().map(|arg| (*arg).to_string()).collect();
        let output = run_tool(Path::new("ps"), &args, timeout)?;
        if !output.success && output.stdout.trim().is_empty() {
            let summary = output.error_summary();
            return Err(ApiError::new(
                "tool_failed",
                if summary.is_empty() {
                    "ps 未返回任何进程信息".to_string()
                } else {
                    format!("ps 执行失败：{summary}")
                },
            ));
        }
        Ok(output.stdout)
    }

    pub fn process_table() -> Vec<ProcessNode> {
        let Ok(text) = run_ps(&["-axo", "pid=,ppid=,comm="], Duration::from_secs(5)) else {
            return Vec::new();
        };
        let mut result = Vec::new();
        for line in text.lines() {
            let line = line.trim();
            let mut fields = line.splitn(3, char::is_whitespace);
            let Some(pid) = fields.next().and_then(|value| value.parse::<u32>().ok()) else {
                continue;
            };
            let Some(parent_pid) = fields.next().and_then(|value| value.parse::<u32>().ok()) else {
                continue;
            };
            let name = fields
                .next()
                .unwrap_or("")
                .trim()
                .rsplit('/')
                .next()
                .unwrap_or("")
                .to_string();
            result.push(ProcessNode {
                pid,
                parent_pid,
                name,
            });
        }
        result
    }

    pub fn process_image(pid: u32) -> Option<PathBuf> {
        let pid_text = pid.to_string();
        let text = run_ps(&["-p", &pid_text, "-o", "comm="], Duration::from_secs(3)).ok()?;
        let path = text.trim().to_string();
        if path.is_empty() {
            None
        } else {
            Some(PathBuf::from(path))
        }
    }

    fn parse_ps_time(text: &str) -> f64 {
        // ps 的 time= 形如 [[dd-]hh:]mm:ss[.cc]。
        let (days, rest) = match text.split_once('-') {
            Some((days, rest)) => (days.parse::<f64>().unwrap_or(0.0), rest),
            None => (0.0, text),
        };
        let parts: Vec<&str> = rest.split(':').collect();
        let mut seconds = days * 86400.0;
        for part in parts {
            seconds = seconds * 60.0 + part.parse::<f64>().unwrap_or(0.0);
        }
        seconds
    }

    pub fn process_stats(pid: u32) -> ApiResult<ProcessStats> {
        let pid_text = pid.to_string();
        let text = run_ps(
            &["-p", &pid_text, "-o", "time=,rss="],
            Duration::from_secs(3),
        )
        .map_err(|error| {
            ApiError::new(
                "process_not_found",
                format!(
                    "无法读取进程 {pid}，实例可能已停止或 PID 已变化（{}）",
                    error.message
                ),
            )
        })?;
        let mut fields = text.split_whitespace();
        let cpu = fields.next().map(parse_ps_time).unwrap_or(0.0);
        let rss_kb: f64 = fields.next().and_then(|v| v.parse().ok()).unwrap_or(0.0);
        Ok(ProcessStats {
            cpu_seconds: cpu,
            rss_bytes: (rss_kb * 1024.0).max(0.0) as u64,
            thread_count: None,
        })
    }

    pub fn process_memory_details(pid: u32) -> Option<super::ProcessMemoryDetails> {
        let pid_text = pid.to_string();
        let text = run_ps(
            &["-p", &pid_text, "-o", "rss=,vsz="],
            Duration::from_secs(3),
        )
        .ok()?;
        let mut fields = text.split_whitespace();
        let rss_kb: f64 = fields.next()?.parse().ok()?;
        let vsz_kb: f64 = fields.next().and_then(|value| value.parse().ok()).unwrap_or(0.0);
        Some(super::ProcessMemoryDetails {
            rss_bytes: (rss_kb * 1024.0).max(0.0) as u64,
            peak_rss_bytes: None,
            virtual_bytes: (vsz_kb > 0.0).then_some((vsz_kb * 1024.0).max(0.0) as u64),
            commit_bytes: None,
            peak_commit_bytes: None,
            swap_bytes: None,
            page_faults: None,
        })
    }
}

#[cfg(not(any(windows, target_os = "linux", target_os = "macos")))]
compile_error!("xmc_perf_monitor only supports Windows, Linux and macOS");

#[cfg(test)]
mod tests {
    use super::*;

    fn node(pid: u32, parent_pid: u32, name: &str) -> ProcessNode {
        ProcessNode {
            pid,
            parent_pid,
            name: name.to_string(),
        }
    }

    #[test]
    fn finds_real_jvm_behind_shell_and_java_shim() {
        // cmd.exe (10) -> java.exe shim (11) -> JDK java.exe (12)
        let table = vec![
            node(10, 1, "cmd.exe"),
            node(11, 10, "java.exe"),
            node(12, 11, "java.exe"),
        ];
        assert_eq!(candidate_pids(10, table), vec![11, 12]);
    }

    #[test]
    fn direct_java_is_its_own_candidate() {
        let table = vec![node(20, 1, "java"), node(21, 1, "notepad.exe")];
        assert_eq!(candidate_pids(20, vec![node(20, 1, "java")]), vec![20]);
        let _ = table;
    }

    #[test]
    fn non_java_root_falls_back_to_root_for_an_actionable_error() {
        let table = vec![node(30, 1, "cmd.exe")];
        assert_eq!(candidate_pids(30, table), vec![30]);
        assert_eq!(candidate_pids(999, vec![]), vec![999]);
    }

    #[test]
    fn process_exists_checks_current_and_rejects_zero() {
        assert!(process_exists(std::process::id()));
        assert!(!process_exists(0));
    }
}
