// 性能监测器的 Dart 数据模型。
//
// 模型只承载 Rust 返回的精简结果，不在 Dart 侧解析 JFR 原始文件或栈帧数组。

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return fallback;
}

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

double _asDouble(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return fallback;
}

double? _asNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return null;
}

String _asString(Object? value, [String fallback = '']) =>
    value is String ? value : fallback;

String? _asNullableString(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

Map<String, dynamic> _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return const <String, dynamic>{};
}

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value.map(_asMap).toList(growable: false);
}

/// Rust 返回的结构化错误；[code] 用于界面本地化，[detail] 是技术细节。
class PerformanceMonitorException implements Exception {
  const PerformanceMonitorException({required this.code, this.detail = ''});

  final String code;
  final String detail;

  @override
  String toString() => detail.isEmpty ? code : '$code: $detail';
}

/// 目标实例当前使用的 JDK 及可用性。
class PerformanceProbeInfo {
  const PerformanceProbeInfo({
    required this.pid,
    required this.jcmdPath,
    required this.jdkVersion,
    required this.jdkMajor,
    required this.supported,
    this.javaExecutable,
    this.jfrPath,
    this.jstatPath,
    this.imageName,
  });

  factory PerformanceProbeInfo.fromJson(Map<String, dynamic> json) {
    return PerformanceProbeInfo(
      pid: _asInt(json['pid']),
      javaExecutable: _asNullableString(json['javaExecutable']),
      jcmdPath: _asString(json['jcmdPath']),
      jfrPath: _asNullableString(json['jfrPath']),
      jstatPath: _asNullableString(json['jstatPath']),
      jdkVersion: _asString(json['jdkVersion']),
      jdkMajor: _asInt(json['jdkMajor']),
      supported: json['supported'] == true,
      imageName: _asNullableString(json['imageName']),
    );
  }

  final int pid;
  final String? javaExecutable;
  final String jcmdPath;
  final String? jfrPath;
  final String? jstatPath;
  final String jdkVersion;
  final int jdkMajor;
  final bool supported;
  final String? imageName;

  /// 供 Rust 后续操作定位同一套 jfr/jcmd 工具。
  String? get runtimeHint => javaExecutable;
}

/// 一次轻量实时采样。堆与 GC 字段在 jstat 不可用时为 null。
class PerformanceSnapshot {
  const PerformanceSnapshot({
    required this.pid,
    required this.rssBytes,
    this.cpuPercent,
    this.threadCount,
    this.heapUsedBytes,
    this.heapCommittedBytes,
    this.metaspaceUsedBytes,
    this.youngGcCount,
    this.youngGcTimeMs,
    this.fullGcCount,
    this.fullGcTimeMs,
    this.concurrentGcCount,
    this.concurrentGcTimeMs,
    this.gcCount,
    this.gcTimeMs,
    this.warning,
  });

  factory PerformanceSnapshot.fromJson(Map<String, dynamic> json) {
    return PerformanceSnapshot(
      pid: _asInt(json['pid']),
      cpuPercent: _asNullableDouble(json['cpuPercent']),
      rssBytes: _asInt(json['rssBytes']),
      threadCount: _asNullableInt(json['threadCount']),
      heapUsedBytes: _asNullableInt(json['heapUsedBytes']),
      heapCommittedBytes: _asNullableInt(json['heapCommittedBytes']),
      metaspaceUsedBytes: _asNullableInt(json['metaspaceUsedBytes']),
      youngGcCount: _asNullableInt(json['youngGcCount']),
      youngGcTimeMs: _asNullableDouble(json['youngGcTimeMs']),
      fullGcCount: _asNullableInt(json['fullGcCount']),
      fullGcTimeMs: _asNullableDouble(json['fullGcTimeMs']),
      concurrentGcCount: _asNullableInt(json['concurrentGcCount']),
      concurrentGcTimeMs: _asNullableDouble(json['concurrentGcTimeMs']),
      gcCount: _asNullableInt(json['gcCount']),
      gcTimeMs: _asNullableDouble(json['gcTimeMs']),
      warning: _asNullableString(json['warning']),
    );
  }

  final int pid;
  final double? cpuPercent;
  final int rssBytes;
  final int? threadCount;
  final int? heapUsedBytes;
  final int? heapCommittedBytes;
  final int? metaspaceUsedBytes;
  final int? youngGcCount;
  final double? youngGcTimeMs;
  final int? fullGcCount;
  final double? fullGcTimeMs;
  final int? concurrentGcCount;
  final double? concurrentGcTimeMs;
  final int? gcCount;
  final double? gcTimeMs;
  final String? warning;

  double? get heapPercent {
    final used = heapUsedBytes;
    final committed = heapCommittedBytes;
    if (used == null || committed == null || committed <= 0) return null;
    return (used / committed * 100).clamp(0.0, 100.0);
  }
}

/// `start_recording` 的结果；[jvmName] 用于后续 `JFR.stop name=...`。
class PerformanceRecordingStart {
  const PerformanceRecordingStart({
    required this.jvmName,
    required this.fileName,
    required this.filePath,
    required this.startedAtMs,
    required this.durationSeconds,
    required this.maxSizeBytes,
    this.jvmRecordingId,
  });

  factory PerformanceRecordingStart.fromJson(Map<String, dynamic> json) {
    return PerformanceRecordingStart(
      jvmName: _asString(json['jvmName']),
      jvmRecordingId: _asNullableInt(json['jvmRecordingId']),
      fileName: _asString(json['fileName']),
      filePath: _asString(json['filePath']),
      startedAtMs: _asInt(json['startedAtMs']),
      durationSeconds: _asInt(json['durationSeconds']),
      maxSizeBytes: _asInt(json['maxSizeBytes']),
    );
  }

  final String jvmName;
  final int? jvmRecordingId;
  final String fileName;
  final String filePath;
  final int startedAtMs;
  final int durationSeconds;
  final int maxSizeBytes;
}

/// 已落盘的标准 `.jfr` 文件元数据。
class PerformanceRecording {
  const PerformanceRecording({
    required this.fileName,
    required this.filePath,
    required this.sizeBytes,
    required this.modifiedMs,
  });

  factory PerformanceRecording.fromJson(Map<String, dynamic> json) {
    return PerformanceRecording(
      fileName: _asString(json['fileName']),
      filePath: _asString(json['filePath']),
      sizeBytes: _asInt(json['sizeBytes']),
      modifiedMs: _asInt(json['modifiedMs']),
    );
  }

  final String fileName;
  final String filePath;
  final int sizeBytes;
  final int modifiedMs;
}

class HotMethod {
  const HotMethod({
    required this.className,
    required this.methodName,
    required this.frameType,
    required this.samples,
    required this.percent,
    this.lineNumber,
  });

  factory HotMethod.fromJson(Map<String, dynamic> json) {
    return HotMethod(
      className: _asString(json['className'], '<unknown>'),
      methodName: _asString(json['methodName'], '<unknown>'),
      frameType: _asString(json['frameType']),
      lineNumber: _asNullableInt(json['lineNumber']),
      samples: _asInt(json['samples']),
      percent: _asDouble(json['percent']),
    );
  }

  final String className;
  final String methodName;
  final String frameType;
  final int? lineNumber;
  final int samples;
  final double percent;
}

class AllocationClass {
  const AllocationClass({
    required this.className,
    required this.bytes,
    required this.percent,
  });

  factory AllocationClass.fromJson(Map<String, dynamic> json) {
    return AllocationClass(
      className: _asString(json['className'], '<unknown>'),
      bytes: _asInt(json['bytes']),
      percent: _asDouble(json['percent']),
    );
  }

  final String className;
  final int bytes;
  final double percent;
}

class AllocationSite {
  const AllocationSite({
    required this.className,
    required this.classMethod,
    required this.methodName,
    required this.bytes,
    required this.percent,
    this.lineNumber,
  });

  factory AllocationSite.fromJson(Map<String, dynamic> json) {
    return AllocationSite(
      className: _asString(json['className'], '<unknown>'),
      classMethod: _asString(json['classMethod'], '<unknown>'),
      methodName: _asString(json['methodName'], '<unknown>'),
      lineNumber: _asNullableInt(json['lineNumber']),
      bytes: _asInt(json['bytes']),
      percent: _asDouble(json['percent']),
    );
  }

  final String className;
  final String classMethod;
  final String methodName;
  final int? lineNumber;
  final int bytes;
  final double percent;
}

/// CPU 采样按线程归因（来自 ExecutionSample/NativeMethodSample 的 sampledThread）。
class CpuThreadHotspot {
  const CpuThreadHotspot({
    required this.name,
    required this.samples,
    required this.percent,
  });

  factory CpuThreadHotspot.fromJson(Map<String, dynamic> json) {
    return CpuThreadHotspot(
      name: _asString(json['name'], '<unknown>'),
      samples: _asInt(json['samples']),
      percent: _asDouble(json['percent']),
    );
  }

  final String name;
  final int samples;
  final double percent;
}

/// 对象分配按线程归因（来自分配事件的 eventThread）。
class AllocationThreadHotspot {
  const AllocationThreadHotspot({
    required this.name,
    required this.bytes,
    required this.percent,
  });

  factory AllocationThreadHotspot.fromJson(Map<String, dynamic> json) {
    return AllocationThreadHotspot(
      name: _asString(json['name'], '<unknown>'),
      bytes: _asInt(json['bytes']),
      percent: _asDouble(json['percent']),
    );
  }

  final String name;
  final int bytes;
  final double percent;
}

/// Rust 聚合后的 JFR 分析结果（不是原始事件列表）。
class PerformanceAnalysis {
  const PerformanceAnalysis({
    required this.fileName,
    required this.fileSizeBytes,
    required this.cpuSampleCount,
    required this.topMethods,
    required this.allocationTotalBytes,
    required this.topClasses,
    required this.topSites,
    required this.topCpuThreads,
    required this.topAllocationThreads,
    required this.gcCount,
    required this.gcPauseMs,
    required this.maxGcPauseMs,
    required this.monitorEnterCount,
    required this.monitorEnterMs,
    required this.threadParkCount,
    required this.threadParkMs,
    this.jvmCpuPercent,
    this.threadsActive,
    this.threadsPeak,
    this.rssPeakBytes,
    this.heapUsedBytes,
  });

  factory PerformanceAnalysis.fromJson(Map<String, dynamic> json) {
    return PerformanceAnalysis(
      fileName: _asString(json['fileName']),
      fileSizeBytes: _asInt(json['fileSizeBytes']),
      cpuSampleCount: _asInt(json['cpuSampleCount']),
      topMethods: List<HotMethod>.unmodifiable(
        _asMapList(json['topMethods']).map(HotMethod.fromJson),
      ),
      allocationTotalBytes: _asInt(json['allocationTotalBytes']),
      topClasses: List<AllocationClass>.unmodifiable(
        _asMapList(json['topClasses']).map(AllocationClass.fromJson),
      ),
      topSites: List<AllocationSite>.unmodifiable(
        _asMapList(json['topSites']).map(AllocationSite.fromJson),
      ),
      topCpuThreads: List<CpuThreadHotspot>.unmodifiable(
        _asMapList(json['topCpuThreads']).map(CpuThreadHotspot.fromJson),
      ),
      topAllocationThreads: List<AllocationThreadHotspot>.unmodifiable(
        _asMapList(
          json['topAllocationThreads'],
        ).map(AllocationThreadHotspot.fromJson),
      ),
      gcCount: _asInt(json['gcCount']),
      gcPauseMs: _asDouble(json['gcPauseMs']),
      maxGcPauseMs: _asDouble(json['maxGcPauseMs']),
      jvmCpuPercent: _asNullableDouble(json['jvmCpuPercent']),
      threadsActive: _asNullableInt(json['threadsActive']),
      threadsPeak: _asNullableInt(json['threadsPeak']),
      rssPeakBytes: _asNullableInt(json['rssPeakBytes']),
      heapUsedBytes: _asNullableInt(json['heapUsedBytes']),
      monitorEnterCount: _asInt(json['monitorEnterCount']),
      monitorEnterMs: _asDouble(json['monitorEnterMs']),
      threadParkCount: _asInt(json['threadParkCount']),
      threadParkMs: _asDouble(json['threadParkMs']),
    );
  }

  final String fileName;
  final int fileSizeBytes;
  final int cpuSampleCount;
  final List<HotMethod> topMethods;
  final int allocationTotalBytes;
  final List<AllocationClass> topClasses;
  final List<AllocationSite> topSites;
  final List<CpuThreadHotspot> topCpuThreads;
  final List<AllocationThreadHotspot> topAllocationThreads;
  final int gcCount;
  final double gcPauseMs;
  final double maxGcPauseMs;
  final double? jvmCpuPercent;
  final int? threadsActive;
  final int? threadsPeak;
  final int? rssPeakBytes;
  final int? heapUsedBytes;
  final int monitorEnterCount;
  final double monitorEnterMs;
  final int threadParkCount;
  final double threadParkMs;
}
