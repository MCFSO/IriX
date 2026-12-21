//! JFR 记录聚合。
//!
//! JDK 自带的 `jfr print --json` 先把标准 JFR 记录解码成 JSON，本模块再在 Rust 中
//! 一次遍历完成热点方法、分配热点、GC 暂停等聚合。返回 Flutter 的只是很小的汇总
//! JSON，不把上万条 JSON 事件或栈帧送进 Dart。

use crate::{ApiError, ApiResult};
use serde::Serialize;
use serde_json::Value;
use std::collections::HashMap;

const CPU_EVENTS: &str = "jdk.ExecutionSample,jdk.NativeMethodSample,jdk.ObjectAllocationSample,jdk.ObjectAllocationInNewTLAB,jdk.ObjectAllocationOutsideTLAB,jdk.JavaMonitorEnter,jdk.ThreadPark,jdk.CPULoad,jdk.GarbageCollection,jdk.GCPhasePause,jdk.GCHeapSummary,jdk.JavaThreadStatistics,jdk.ResidentSetSize";
const MAX_ANALYZE_BYTES: u64 = 256 * 1024 * 1024;

pub const MAX_ANALYZE_BYTES_PUBLIC: u64 = MAX_ANALYZE_BYTES;

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct HotMethod {
    pub class_name: String,
    pub method_name: String,
    pub frame_type: String,
    pub line_number: Option<i64>,
    pub samples: u64,
    pub percent: f64,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AllocationClass {
    pub class_name: String,
    pub bytes: u64,
    pub percent: f64,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AllocationSite {
    pub class_name: String,
    pub class_method: String,
    pub method_name: String,
    pub line_number: Option<i64>,
    pub bytes: u64,
    pub percent: f64,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct CpuThreadHotspot {
    pub name: String,
    pub samples: u64,
    pub percent: f64,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct AllocationThreadHotspot {
    pub name: String,
    pub bytes: u64,
    pub percent: f64,
}

#[derive(Debug, Clone, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct ProfileAnalysis {
    pub file_name: String,
    pub file_size_bytes: u64,
    pub cpu_sample_count: u64,
    pub top_methods: Vec<HotMethod>,
    pub allocation_total_bytes: u64,
    pub top_classes: Vec<AllocationClass>,
    pub top_sites: Vec<AllocationSite>,
    pub top_cpu_threads: Vec<CpuThreadHotspot>,
    pub top_allocation_threads: Vec<AllocationThreadHotspot>,
    pub gc_count: u64,
    pub gc_pause_ms: f64,
    pub max_gc_pause_ms: f64,
    pub jvm_cpu_percent: Option<f64>,
    pub threads_active: Option<u64>,
    pub threads_peak: Option<u64>,
    pub rss_peak_bytes: Option<u64>,
    pub heap_used_bytes: Option<u64>,
    pub monitor_enter_count: u64,
    pub monitor_enter_ms: f64,
    pub thread_park_count: u64,
    pub thread_park_ms: f64,
}

#[derive(Debug, Clone)]
struct FrameInfo {
    class_name: String,
    method_name: String,
    frame_type: String,
    line_number: Option<i64>,
}

#[derive(Default)]
struct MethodAccumulator {
    samples: u64,
    line_counts: HashMap<i64, u64>,
}

#[derive(Default)]
struct AllocationAccumulator {
    event_count: u64,
    total_bytes: u64,
    classes: HashMap<String, u64>,
    sites: HashMap<(String, String, String, Option<i64>), u64>,
    threads: HashMap<String, u64>,
}

impl AllocationAccumulator {
    fn add_event(&mut self, values: &Value, weight: u64) {
        self.event_count += 1;
        let class_name = normalize_class(string_at(values, &["objectClass", "name"]).unwrap_or(""));
        self.total_bytes = self.total_bytes.saturating_add(weight);
        *self.classes.entry(class_name.clone()).or_insert(0) += weight;
        *self
            .threads
            .entry(thread_name(values, "eventThread"))
            .or_insert(0) += weight;
        if let Some(frame) = top_frame(values) {
            let info = frame_info(frame);
            let key = (
                class_name,
                info.class_name,
                info.method_name,
                info.line_number,
            );
            *self.sites.entry(key).or_insert(0) += weight;
        }
    }
}

fn normalize_class(name: &str) -> String {
    if name.is_empty() {
        "<unknown>".to_string()
    } else {
        name.replace('/', ".")
    }
}

fn string_at<'a>(value: &'a Value, pointers: &[&str]) -> Option<&'a str> {
    let mut current = value;
    for pointer in pointers {
        current = current.get(*pointer)?;
    }
    current.as_str()
}

fn u64_at(value: &Value, pointers: &[&str]) -> Option<u64> {
    let mut current = value;
    for pointer in pointers {
        current = current.get(*pointer)?;
    }
    if let Some(v) = current.as_u64() {
        return Some(v);
    }
    current
        .as_i64()
        .and_then(|v| if v >= 0 { Some(v as u64) } else { None })
        .or_else(|| current.as_f64().filter(|v| *v >= 0.0).map(|v| v as u64))
}

fn f64_at(value: &Value, pointers: &[&str]) -> Option<f64> {
    let mut current = value;
    for pointer in pointers {
        current = current.get(*pointer)?;
    }
    current
        .as_f64()
        .or_else(|| current.as_str().and_then(|s| s.parse().ok()))
        .filter(|v| v.is_finite())
}

fn round2(value: f64) -> f64 {
    (value * 100.0).round() / 100.0
}

fn top_frame(values: &Value) -> Option<&Value> {
    values.get("stackTrace")?.get("frames")?.as_array()?.first()
}

/// 事件的线程名：优先 Java 线程名，其次 OS 线程名（GC/JVM 内部线程可能没有 Java 名）。
fn thread_name(values: &Value, field: &str) -> String {
    let Some(thread) = values.get(field) else {
        return "<unknown>".to_string();
    };
    string_at(thread, &["javaName"])
        .filter(|name| !name.is_empty())
        .or_else(|| string_at(thread, &["osName"]).filter(|name| !name.is_empty()))
        .unwrap_or("<unknown>")
        .to_string()
}

fn frame_info(frame: &Value) -> FrameInfo {
    let method = frame.get("method").unwrap_or(&Value::Null);
    let method_type = method.get("type").unwrap_or(&Value::Null);
    FrameInfo {
        class_name: normalize_class(
            method_type
                .get("name")
                .and_then(Value::as_str)
                .unwrap_or(""),
        ),
        method_name: method
            .get("name")
            .and_then(Value::as_str)
            .unwrap_or("<unknown>")
            .to_string(),
        frame_type: frame
            .get("type")
            .and_then(Value::as_str)
            .unwrap_or("Unknown")
            .to_string(),
        line_number: frame
            .get("lineNumber")
            .and_then(Value::as_i64)
            .filter(|line| *line > 0),
    }
}

/// JFR 的 duration 字段是 ISO-8601 时间段，例如 `PT0.0028971S`。
pub fn parse_iso8601_duration_seconds(text: &str) -> Option<f64> {
    let text = text.trim();
    if text.is_empty() || text.starts_with('-') {
        return None;
    }
    let mut total = 0.0;
    let mut number = String::new();
    let mut saw_unit = false;
    for ch in text.chars() {
        if ch.is_ascii_digit() || ch == '.' {
            number.push(ch);
            continue;
        }
        let multiplier = match ch {
            'D' => 86_400.0,
            'H' => 3_600.0,
            'M' => 60.0,
            'S' => 1.0,
            'P' | 'T' => {
                number.clear();
                continue;
            }
            _ => return None,
        };
        let value: f64 = number.parse().ok()?;
        number.clear();
        total += value * multiplier;
        saw_unit = true;
    }
    if !number.is_empty() || !saw_unit {
        return None;
    }
    Some(total.max(0.0))
}

fn duration_ms(values: &Value, field: &str) -> f64 {
    values
        .get(field)
        .and_then(Value::as_str)
        .and_then(parse_iso8601_duration_seconds)
        .map(|seconds| seconds * 1000.0)
        .unwrap_or(0.0)
}

/// 对 `jfr print --json --events ...` 的完整输出做聚合。
pub fn analyze_jfr_json(
    json_text: &str,
    file_name: &str,
    file_size_bytes: u64,
) -> ApiResult<ProfileAnalysis> {
    let root: Value = serde_json::from_str(json_text).map_err(|e| {
        ApiError::new(
            "analysis_failed",
            format!("JFR 工具返回的 JSON 无法解析：{e}"),
        )
    })?;
    let events = root
        .get("recording")
        .and_then(|recording| recording.get("events"))
        .and_then(Value::as_array)
        .ok_or_else(|| ApiError::new("analysis_failed", "JFR 工具输出中没有 recording.events"))?;
    Ok(aggregate_events(events, file_name, file_size_bytes))
}

fn aggregate_events(events: &[Value], file_name: &str, file_size_bytes: u64) -> ProfileAnalysis {
    let mut cpu_sample_count: u64 = 0;
    let mut methods: HashMap<(String, String, String), MethodAccumulator> = HashMap::new();
    let mut cpu_threads: HashMap<String, u64> = HashMap::new();
    // profile 配置在 JDK 16+ 使用 ObjectAllocationSample；较旧的 JDK 只有 TLAB 事件。
    // 两套事件分开累计，若存在 ObjectAllocationSample 则优先用它，避免重复计数。
    let mut sampled_allocations = AllocationAccumulator::default();
    let mut tlab_allocations = AllocationAccumulator::default();

    let mut gc_count = 0u64;
    let mut gc_pause_ms = 0.0;
    let mut max_gc_pause_ms = 0.0f64;
    let mut phase_count = 0u64;
    let mut phase_pause_ms = 0.0;
    let mut phase_max_pause_ms = 0.0f64;

    let mut jvm_cpu_percent: Option<f64> = None;
    let mut threads_active: Option<u64> = None;
    let mut threads_peak: Option<u64> = None;
    let mut rss_peak_bytes: Option<u64> = None;
    let mut heap_used_bytes: Option<u64> = None;
    let mut monitor_enter_count = 0u64;
    let mut monitor_enter_ms = 0.0;
    let mut thread_park_count = 0u64;
    let mut thread_park_ms = 0.0;

    for event in events {
        let kind = event.get("type").and_then(Value::as_str).unwrap_or("");
        let values = match event.get("values") {
            Some(v) => v,
            None => continue,
        };
        match kind {
            "jdk.ExecutionSample" | "jdk.NativeMethodSample" => {
                cpu_sample_count += 1;
                *cpu_threads
                    .entry(thread_name(values, "sampledThread"))
                    .or_insert(0) += 1;
                if let Some(frame) = top_frame(values) {
                    let info = frame_info(frame);
                    let key = (
                        info.class_name.clone(),
                        info.method_name.clone(),
                        info.frame_type.clone(),
                    );
                    let accumulator = methods.entry(key).or_default();
                    accumulator.samples += 1;
                    if let Some(line) = info.line_number {
                        *accumulator.line_counts.entry(line).or_insert(0) += 1;
                    }
                } else {
                    let key = (
                        "<unknown>".to_string(),
                        "<no stack trace>".to_string(),
                        "Unknown".to_string(),
                    );
                    methods.entry(key).or_default().samples += 1;
                }
            }
            "jdk.ObjectAllocationSample" => {
                let weight = u64_at(values, &["weight"]).unwrap_or(0);
                sampled_allocations.add_event(values, weight);
            }
            "jdk.ObjectAllocationInNewTLAB" => {
                let weight = u64_at(values, &["tlabSize"]).unwrap_or(0);
                tlab_allocations.add_event(values, weight);
            }
            "jdk.ObjectAllocationOutsideTLAB" => {
                let weight = u64_at(values, &["allocationSize"]).unwrap_or(0);
                tlab_allocations.add_event(values, weight);
            }
            "jdk.GarbageCollection" => {
                let pause = duration_ms(values, "duration");
                gc_count += 1;
                gc_pause_ms += pause;
                max_gc_pause_ms = max_gc_pause_ms.max(pause);
            }
            "jdk.GCPhasePause" => {
                let pause = duration_ms(values, "duration");
                phase_count += 1;
                phase_pause_ms += pause;
                phase_max_pause_ms = phase_max_pause_ms.max(pause);
            }
            "jdk.CPULoad" => {
                let user = f64_at(values, &["jvmUser"]).unwrap_or(0.0);
                let system = f64_at(values, &["jvmSystem"]).unwrap_or(0.0);
                jvm_cpu_percent = Some(((user + system) * 100.0).clamp(0.0, 100.0));
            }
            "jdk.JavaThreadStatistics" => {
                if let Some(value) = u64_at(values, &["activeCount"]) {
                    threads_active = Some(value);
                }
                if let Some(value) = u64_at(values, &["peakCount"]) {
                    threads_peak = Some(value);
                }
            }
            "jdk.ResidentSetSize" => {
                if let Some(value) = u64_at(values, &["peak"]).or_else(|| u64_at(values, &["size"]))
                {
                    rss_peak_bytes = Some(value);
                }
            }
            "jdk.GCHeapSummary" => {
                if let Some(value) = u64_at(values, &["heapUsed"]) {
                    heap_used_bytes = Some(value);
                }
            }
            "jdk.JavaMonitorEnter" => {
                let wait = duration_ms(values, "duration");
                monitor_enter_count += 1;
                monitor_enter_ms += wait;
            }
            "jdk.ThreadPark" => {
                let wait = duration_ms(values, "duration");
                thread_park_count += 1;
                thread_park_ms += wait;
            }
            _ => {}
        }
    }

    if gc_count == 0 {
        gc_count = phase_count;
        gc_pause_ms = phase_pause_ms;
        max_gc_pause_ms = phase_max_pause_ms;
    }

    let allocation = if sampled_allocations.event_count > 0 {
        sampled_allocations
    } else {
        tlab_allocations
    };
    let allocation_total_bytes = allocation.total_bytes;
    let classes = allocation.classes;
    let sites = allocation.sites;
    let allocation_threads = allocation.threads;

    let mut top_methods: Vec<HotMethod> = methods
        .into_iter()
        .map(|((class_name, method_name, frame_type), accumulator)| {
            let line_number = accumulator
                .line_counts
                .into_iter()
                .max_by_key(|(line, count)| (*count, *line))
                .map(|(line, _)| line);
            HotMethod {
                class_name,
                method_name,
                frame_type,
                line_number,
                samples: accumulator.samples,
                percent: if cpu_sample_count > 0 {
                    round2(accumulator.samples as f64 / cpu_sample_count as f64 * 100.0)
                } else {
                    0.0
                },
            }
        })
        .collect();
    top_methods.sort_by(|a, b| {
        b.samples
            .cmp(&a.samples)
            .then_with(|| a.class_name.cmp(&b.class_name))
            .then_with(|| a.method_name.cmp(&b.method_name))
    });
    top_methods.truncate(12);

    let mut top_cpu_threads: Vec<CpuThreadHotspot> = cpu_threads
        .into_iter()
        .map(|(name, samples)| CpuThreadHotspot {
            name,
            samples,
            percent: if cpu_sample_count > 0 {
                round2(samples as f64 / cpu_sample_count as f64 * 100.0)
            } else {
                0.0
            },
        })
        .collect();
    top_cpu_threads.sort_by(|a, b| b.samples.cmp(&a.samples).then_with(|| a.name.cmp(&b.name)));
    top_cpu_threads.truncate(6);

    let mut top_allocation_threads: Vec<AllocationThreadHotspot> = allocation_threads
        .into_iter()
        .map(|(name, bytes)| AllocationThreadHotspot {
            name,
            bytes,
            percent: if allocation_total_bytes > 0 {
                round2(bytes as f64 / allocation_total_bytes as f64 * 100.0)
            } else {
                0.0
            },
        })
        .collect();
    top_allocation_threads.sort_by(|a, b| b.bytes.cmp(&a.bytes).then_with(|| a.name.cmp(&b.name)));
    top_allocation_threads.truncate(6);

    let mut top_classes: Vec<AllocationClass> = classes
        .into_iter()
        .map(|(class_name, bytes)| AllocationClass {
            class_name,
            bytes,
            percent: if allocation_total_bytes > 0 {
                round2(bytes as f64 / allocation_total_bytes as f64 * 100.0)
            } else {
                0.0
            },
        })
        .collect();
    top_classes.sort_by(|a, b| {
        b.bytes
            .cmp(&a.bytes)
            .then_with(|| a.class_name.cmp(&b.class_name))
    });
    top_classes.truncate(8);

    let mut top_sites: Vec<AllocationSite> = sites
        .into_iter()
        .map(
            |((class_name, class_method, method_name, line_number), bytes)| AllocationSite {
                class_name,
                class_method,
                method_name,
                line_number,
                bytes,
                percent: if allocation_total_bytes > 0 {
                    round2(bytes as f64 / allocation_total_bytes as f64 * 100.0)
                } else {
                    0.0
                },
            },
        )
        .collect();
    top_sites.sort_by(|a, b| {
        b.bytes
            .cmp(&a.bytes)
            .then_with(|| a.class_method.cmp(&b.class_method))
            .then_with(|| a.method_name.cmp(&b.method_name))
    });
    top_sites.truncate(8);

    ProfileAnalysis {
        file_name: file_name.to_string(),
        file_size_bytes,
        cpu_sample_count,
        top_methods,
        allocation_total_bytes,
        top_classes,
        top_sites,
        top_cpu_threads,
        top_allocation_threads,
        gc_count,
        gc_pause_ms: round2(gc_pause_ms),
        max_gc_pause_ms: round2(max_gc_pause_ms),
        jvm_cpu_percent: jvm_cpu_percent.map(round2),
        threads_active,
        threads_peak,
        rss_peak_bytes,
        heap_used_bytes,
        monitor_enter_count,
        monitor_enter_ms: round2(monitor_enter_ms),
        thread_park_count,
        thread_park_ms: round2(thread_park_ms),
    }
}

pub fn analyze_events_filter() -> &'static str {
    CPU_EVENTS
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn frame(class_name: &str, method: &str, line: i64, kind: &str) -> Value {
        json!({
            "method": {
                "name": method,
                "type": { "name": class_name }
            },
            "lineNumber": line,
            "type": kind
        })
    }

    fn sample_event(event_type: &str, frames: Vec<Value>, thread: &str) -> Value {
        json!({
            "type": event_type,
            "values": {
                "sampledThread": { "javaName": thread },
                "stackTrace": { "frames": frames }
            }
        })
    }

    #[test]
    fn parses_iso_durations() {
        assert!((parse_iso8601_duration_seconds("PT0.0028971S").unwrap() - 0.0028971).abs() < 1e-9);
        assert_eq!(parse_iso8601_duration_seconds("PT1M30S"), Some(90.0));
        assert_eq!(parse_iso8601_duration_seconds("P1DT2H"), Some(93_600.0));
        assert_eq!(parse_iso8601_duration_seconds("-PT1S"), None);
        assert_eq!(parse_iso8601_duration_seconds("garbage"), None);
    }

    #[test]
    fn aggregates_hot_methods_allocations_and_gc() {
        let events = vec![
            sample_event(
                "jdk.ExecutionSample",
                vec![frame("com/example/Work", "hot", 42, "JIT compiled")],
                "Server thread",
            ),
            sample_event(
                "jdk.ExecutionSample",
                vec![frame("com/example/Work", "hot", 43, "JIT compiled")],
                "Server thread",
            ),
            sample_event(
                "jdk.NativeMethodSample",
                vec![frame("java/lang/Thread", "sleep", -1, "Native")],
                "Worker",
            ),
            json!({
                "type": "jdk.ObjectAllocationSample",
                "values": {
                    "objectClass": { "name": "[B" },
                    "weight": 4096,
                    "eventThread": { "javaName": "Worker thread" },
                    "stackTrace": { "frames": [
                        frame("com/example/Work", "allocate", 15, "JIT compiled")
                    ] }
                }
            }),
            json!({
                "type": "jdk.ObjectAllocationSample",
                "values": {
                    "objectClass": { "name": "java/lang/String" },
                    "weight": 1024,
                    "eventThread": { "javaName": "Worker thread" },
                    "stackTrace": { "frames": [
                        frame("com/example/Work", "allocate", 15, "JIT compiled")
                    ] }
                }
            }),
            // 同一记录里若还存在旧式 TLAB 事件，已启用 ObjectAllocationSample 时不应重复累计。
            json!({
                "type": "jdk.ObjectAllocationInNewTLAB",
                "values": {
                    "objectClass": { "name": "[B" },
                    "tlabSize": 99999,
                    "eventThread": { "javaName": "Worker thread" },
                    "stackTrace": { "frames": [
                        frame("com/example/Work", "allocate", 15, "JIT compiled")
                    ] }
                }
            }),
            json!({
                "type": "jdk.GarbageCollection",
                "values": { "duration": "PT0.010S" }
            }),
            json!({
                "type": "jdk.GarbageCollection",
                "values": { "duration": "PT0.030S" }
            }),
            json!({
                "type": "jdk.CPULoad",
                "values": { "jvmUser": 0.1, "jvmSystem": 0.02 }
            }),
            json!({
                "type": "jdk.JavaThreadStatistics",
                "values": { "activeCount": 12, "peakCount": 15 }
            }),
            json!({
                "type": "jdk.ResidentSetSize",
                "values": { "size": 1000, "peak": 2000 }
            }),
            json!({
                "type": "jdk.JavaMonitorEnter",
                "values": { "duration": "PT0.005S" }
            }),
            json!({
                "type": "jdk.ThreadPark",
                "values": { "duration": "PT0.020S" }
            }),
        ];
        let result = aggregate_events(&events, "a.jfr", 123);
        assert_eq!(result.cpu_sample_count, 3);
        assert_eq!(result.top_methods.len(), 2);
        assert_eq!(result.top_methods[0].class_name, "com.example.Work");
        assert_eq!(result.top_methods[0].method_name, "hot");
        assert_eq!(result.top_methods[0].line_number, Some(43));
        assert_eq!(result.top_methods[0].samples, 2);
        assert_eq!(result.top_methods[0].percent, 66.67);
        assert_eq!(result.allocation_total_bytes, 5120);
        assert_eq!(result.top_classes[0].class_name, "[B");
        assert_eq!(result.top_sites[0].bytes, 4096);
        assert_eq!(result.top_cpu_threads.len(), 2);
        assert_eq!(result.top_cpu_threads[0].name, "Server thread");
        assert_eq!(result.top_cpu_threads[0].samples, 2);
        assert_eq!(result.top_cpu_threads[0].percent, 66.67);
        assert_eq!(result.top_allocation_threads.len(), 1);
        assert_eq!(result.top_allocation_threads[0].name, "Worker thread");
        assert_eq!(result.top_allocation_threads[0].bytes, 5120);
        assert_eq!(result.top_allocation_threads[0].percent, 100.0);
        assert_eq!(result.gc_count, 2);
        assert_eq!(result.gc_pause_ms, 40.0);
        assert_eq!(result.max_gc_pause_ms, 30.0);
        assert_eq!(result.jvm_cpu_percent, Some(12.0));
        assert_eq!(result.threads_active, Some(12));
        assert_eq!(result.threads_peak, Some(15));
        assert_eq!(result.rss_peak_bytes, Some(2000));
        assert_eq!(result.monitor_enter_count, 1);
        assert_eq!(result.monitor_enter_ms, 5.0);
        assert_eq!(result.thread_park_count, 1);
        assert_eq!(result.thread_park_ms, 20.0);
    }

    #[test]
    fn falls_back_to_tlab_events_without_allocation_samples() {
        let events = vec![
            json!({
                "type": "jdk.ObjectAllocationInNewTLAB",
                "values": {
                    "objectClass": { "name": "[B" },
                    "tlabSize": 2048,
                    "eventThread": { "javaName": "Worker" },
                    "stackTrace": { "frames": [
                        frame("com/example/Work", "allocate", 15, "JIT compiled")
                    ] }
                }
            }),
            json!({
                "type": "jdk.ObjectAllocationOutsideTLAB",
                "values": {
                    "objectClass": { "name": "java/lang/String" },
                    "allocationSize": 512,
                    "eventThread": { "javaName": "Worker" },
                    "stackTrace": { "frames": [
                        frame("com/example/Work", "allocate", 16, "JIT compiled")
                    ] }
                }
            }),
        ];
        let result = aggregate_events(&events, "legacy.jfr", 10);
        assert_eq!(result.allocation_total_bytes, 2560);
        assert_eq!(result.top_classes[0].class_name, "[B");
        assert_eq!(result.top_classes[0].bytes, 2048);
        assert_eq!(result.top_sites[0].bytes, 2048);
        assert_eq!(result.top_allocation_threads.len(), 1);
        assert_eq!(result.top_allocation_threads[0].bytes, 2560);
        assert_eq!(result.top_allocation_threads[0].name, "Worker");
    }

    #[test]
    fn falls_back_to_gc_pause_phases_and_rejects_bad_json() {
        let events = vec![json!({
            "type": "jdk.GCPhasePause",
            "values": { "duration": "PT0.002S" }
        })];
        let result = aggregate_events(&events, "a.jfr", 1);
        assert_eq!(result.gc_count, 1);
        assert_eq!(result.gc_pause_ms, 2.0);

        let error = analyze_jfr_json("{ not json", "a.jfr", 1).unwrap_err();
        assert_eq!(error.code, "analysis_failed");
    }
}
