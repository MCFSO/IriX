// 性能监测器业务入口。
//
// 每次 FFI 调用都放入短生命周期后台 isolate：Rust 内等待 jcmd/jfr/jstat、
// 聚合 JFR JSON 的过程不会阻塞 Flutter UI isolate。传给 isolate 的只有操作名、
// JSON 字符串和最终响应字符串。

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../app_paths.dart';
import '../time_service.dart';
import 'performance_monitor_ffi.dart';
import 'performance_monitor_models.dart';

String _requestInBackground((String, String) request) {
  return PerformanceMonitorNative.instance.requestRaw(request.$1, request.$2);
}

/// 性能监测器操作接口；生产实现调用 Rust FFI，widget 测试可注入假实现。
abstract class PerformanceMonitorOperations {
  Future<PerformanceProbeInfo> probe({required int pid, String? runtimeHint});

  Future<PerformanceSnapshot> sample({required int pid, String? runtimeHint});

  Future<PerformanceRecordingStart> startRecording({
    required int pid,
    required String instanceId,
    required String runtimeHint,
    required int timestampMs,
    required int durationSeconds,
  });

  Future<void> stopRecording({
    required int pid,
    required String jvmName,
    String? runtimeHint,
  });

  Future<List<PerformanceRecording>> listRecordings({
    required String instanceId,
  });

  Future<PerformanceAnalysis> analyzeRecording({
    required String instanceId,
    required String fileName,
    String? runtimeHint,
  });

  Future<void> deleteRecording({
    required String instanceId,
    required String fileName,
  });

  Future<void> openInJmc({
    required String instanceId,
    required String fileName,
  });

  Future<void> openRecordingsDirectory({required String instanceId});
}

/// 扩展诊断能力（字节码 / 线程 / 堆 / VM / 性能计数器）。
///
/// 与 [PerformanceMonitorOperations] 分开声明，避免破坏已有测试假实现；
/// 界面通过类型判断决定当前实现是否支持这些诊断。
abstract class PerformanceDiagnosticsOperations {
  Future<BytecodeResult> readBytecode({
    required String className,
    String? methodName,
    String? descriptor,
    int? lineNumber,
    int? pid,
    String? runtimeHint,
    String? instanceRoot,
    String? startCommand,
  });

  Future<ThreadDumpResult> diagnoseThreads({
    required int pid,
    String? runtimeHint,
  });

  Future<HeapHistogramResult> diagnoseHeapHistogram({
    required int pid,
    String? runtimeHint,
  });

  Future<VmDiagnostics> diagnoseVm({required int pid, String? runtimeHint});

  Future<PerfCountersResult> diagnosePerfCounters({
    required int pid,
    String? runtimeHint,
  });
}

/// 把当前 VM 内存拆解写入实例性能目录；界面可注入假实现做离线测试。
typedef NmtSnapshotSaver =
    Future<NmtSnapshotRecord> Function({
      required String instanceId,
      required int pid,
      required VmDiagnostics vm,
    });

class PerformanceMonitorService {
  PerformanceMonitorService._();

  /// 当前应用进程内仍在运行的本应用发起的 JFR 记录。
  ///
  /// 切到其它页签或重新进入「性能」页签后，界面据此恢复倒计时/停止按钮。
  /// 不持久化：即使应用退出，JFR 仍会按 duration 自动结束并落盘。
  static final Map<String, PerformanceRecordingStart> _activeRecordings =
      <String, PerformanceRecordingStart>{};

  /// 记住最近一次探测到的目标 JDK 可执行文件，实例停止后仍可定位 jfr 做离线分析。
  static final Map<String, String> _runtimeHints = <String, String>{};

  static PerformanceRecordingStart? activeRecordingFor(String instanceId) =>
      _activeRecordings[instanceId];

  static void rememberActiveRecording(
    String instanceId,
    PerformanceRecordingStart recording,
  ) {
    _activeRecordings[instanceId] = recording;
  }

  static void forgetActiveRecording(String instanceId) {
    _activeRecordings.remove(instanceId);
  }

  static void rememberRuntimeHint(String instanceId, String? runtimeHint) {
    if (runtimeHint == null || runtimeHint.trim().isEmpty) return;
    _runtimeHints[instanceId] = runtimeHint;
  }

  static String? rememberedRuntimeHint(String instanceId) =>
      _runtimeHints[instanceId];

  /// 默认操作实现（每次调用都会进入后台 isolate 再通过 Rust FFI 执行）。
  static final PerformanceMonitorOperations operations =
      const _RustPerformanceMonitorOperations();

  /// 工作线程中调用 Rust，并拆开 `{ok,data}` / `{ok,code,error}` 信封。
  static Future<Map<String, dynamic>> _call(
    String op,
    Map<String, dynamic> args,
  ) async {
    final encodedArgs = jsonEncode(args);
    final raw = await Isolate.run(
      () => _requestInBackground((op, encodedArgs)),
    );
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw PerformanceMonitorException(
        code: 'invalid_response',
        detail: 'Rust 响应不是有效 JSON：$e',
      );
    }
    if (decoded is! Map) {
      throw const PerformanceMonitorException(
        code: 'invalid_response',
        detail: 'Rust 响应根节点不是对象',
      );
    }
    final map = decoded.cast<String, dynamic>();
    if (map['ok'] != true) {
      throw PerformanceMonitorException(
        code: (map['code'] ?? 'internal_error').toString(),
        detail: (map['error'] ?? '').toString(),
      );
    }
    final data = map['data'];
    if (data is! Map) {
      throw const PerformanceMonitorException(
        code: 'invalid_response',
        detail: 'Rust 成功响应缺少 data 对象',
      );
    }
    return data.cast<String, dynamic>();
  }

  static Future<PerformanceProbeInfo> probe({
    required int pid,
    String? runtimeHint,
  }) async {
    final data = await _call('probe', {
      'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint,
    });
    return PerformanceProbeInfo.fromJson(data);
  }

  static Future<PerformanceSnapshot> sample({
    required int pid,
    String? runtimeHint,
  }) async {
    final data = await _call('sample', {
      'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint,
    });
    return PerformanceSnapshot.fromJson(data);
  }

  static Future<PerformanceRecordingStart> startRecording({
    required int pid,
    required String instanceId,
    required String runtimeHint,
    required int timestampMs,
    required int durationSeconds,
  }) async {
    final instanceDir = await AppPaths.instance.instancePerformanceDir(
      instanceId,
    );
    final data = await _call('start_recording', {
      'pid': pid,
      'instanceId': instanceId,
      'instanceDir': instanceDir,
      'runtimeHint': runtimeHint,
      'timestampMs': timestampMs,
      'durationSeconds': durationSeconds,
    });
    return PerformanceRecordingStart.fromJson(data);
  }

  static Future<void> stopRecording({
    required int pid,
    required String jvmName,
    String? runtimeHint,
  }) async {
    await _call('stop_recording', {
      'pid': pid,
      'jvmName': jvmName,
      if (runtimeHint != null && runtimeHint.isNotEmpty)
        'runtimeHint': runtimeHint,
    });
  }

  static Future<List<PerformanceRecording>> listRecordings({
    required String instanceId,
  }) async {
    final instanceDir = await AppPaths.instance.instancePerformanceDir(
      instanceId,
    );
    final data = await _call('list_recordings', {'instanceDir': instanceDir});
    final list = data['recordings'];
    if (list is! List) return const <PerformanceRecording>[];
    return list
        .whereType<Map>()
        .map(
          (entry) =>
              PerformanceRecording.fromJson(entry.cast<String, dynamic>()),
        )
        .toList(growable: false);
  }

  static Future<PerformanceAnalysis> analyzeRecording({
    required String instanceId,
    required String fileName,
    String? runtimeHint,
  }) async {
    final instanceDir = await AppPaths.instance.instancePerformanceDir(
      instanceId,
    );
    final data = await _call('analyze_recording', {
      'instanceDir': instanceDir,
      'fileName': fileName,
      if (runtimeHint != null && runtimeHint.isNotEmpty)
        'runtimeHint': runtimeHint,
    });
    return PerformanceAnalysis.fromJson(data);
  }

  static Future<void> deleteRecording({
    required String instanceId,
    required String fileName,
  }) async {
    final instanceDir = await AppPaths.instance.instancePerformanceDir(
      instanceId,
    );
    await _call('delete_recording', {
      'instanceDir': instanceDir,
      'fileName': fileName,
    });
  }

  static Future<void> openInJmc({
    required String instanceId,
    required String fileName,
  }) async {
    final instanceDir = await AppPaths.instance.instancePerformanceDir(
      instanceId,
    );
    await _call('open_in_jmc', {
      'instanceDir': instanceDir,
      'fileName': fileName,
    });
  }

  static Future<void> openRecordingsDirectory({
    required String instanceId,
  }) async {
    final instanceDir = await AppPaths.instance.instancePerformanceDir(
      instanceId,
    );
    await _call('open_recordings_directory', {'instanceDir': instanceDir});
  }

  /// 构造快照 JSON 负载（独立暴露便于单测与外部复用）。
  static Map<String, dynamic> buildNmtSnapshotPayload({
    required String instanceId,
    required int pid,
    required VmDiagnostics vm,
    required int capturedAtMs,
  }) {
    final memory = vm.memory;
    return <String, dynamic>{
      'schema': 1,
      'kind': 'nmt-snapshot',
      'instanceId': instanceId,
      'pid': pid,
      'capturedAtMs': capturedAtMs,
      'capturedAt': DateTime.fromMillisecondsSinceEpoch(
        capturedAtMs,
        isUtc: true,
      ).toLocal().toIso8601String(),
      'nmtEnabled': memory?.nmtEnabled ?? false,
      'vmVersion': vm.version,
      'uptimeMs': vm.uptimeMs,
      if (memory != null) 'memory': memory.toJson(),
    };
  }

  /// 将当前 VM 的内存拆解快照保存到
  /// `<实例性能目录>/nmt/nmt-<epochMs>.json`，返回文件记录。
  static Future<NmtSnapshotRecord> saveNmtSnapshot({
    required String instanceId,
    required int pid,
    required VmDiagnostics vm,
    String? performanceDirOverride,
  }) async {
    if (vm.memory == null) {
      throw StateError('当前 VM 信息中没有可保存的内存拆解数据');
    }
    final perfDir =
        performanceDirOverride ??
        await AppPaths.instance.instancePerformanceDir(instanceId);
    final dir = Directory(p.join(perfDir, 'nmt'));
    await dir.create(recursive: true);
    final capturedAtMs = TimeService.instance.nowUnixMs();
    var file = File(p.join(dir.path, 'nmt-$capturedAtMs.json'));
    var suffix = 1;
    while (await file.exists()) {
      file = File(p.join(dir.path, 'nmt-$capturedAtMs-${suffix++}.json'));
    }
    final payload = buildNmtSnapshotPayload(
      instanceId: instanceId,
      pid: pid,
      vm: vm,
      capturedAtMs: capturedAtMs,
    );
    await file.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
      flush: true,
    );
    return NmtSnapshotRecord(
      fileName: p.basename(file.path),
      filePath: file.path,
      capturedAtMs: capturedAtMs,
    );
  }

  static Future<BytecodeResult> readBytecode({
    required String className,
    String? methodName,
    String? descriptor,
    int? lineNumber,
    int? pid,
    String? runtimeHint,
    String? instanceRoot,
    String? startCommand,
  }) async {
    final data = await _call('read_bytecode', {
      'className': className.trim(),
      if (methodName != null && methodName.trim().isNotEmpty)
        'methodName': methodName.trim(),
      if (descriptor != null && descriptor.trim().isNotEmpty)
        'descriptor': descriptor.trim(),
      if (lineNumber != null && lineNumber > 0) 'lineNumber': lineNumber,
      if (pid != null && pid > 0) 'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint.trim(),
      if (instanceRoot != null && instanceRoot.trim().isNotEmpty)
        'instanceRoot': instanceRoot.trim(),
      if (startCommand != null && startCommand.trim().isNotEmpty)
        'startCommand': startCommand.trim(),
    });
    return BytecodeResult.fromJson(data);
  }

  static Future<ThreadDumpResult> diagnoseThreads({
    required int pid,
    String? runtimeHint,
  }) async {
    final data = await _call('diagnose_threads', {
      'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint.trim(),
    });
    return ThreadDumpResult.fromJson(data);
  }

  static Future<HeapHistogramResult> diagnoseHeapHistogram({
    required int pid,
    String? runtimeHint,
  }) async {
    final data = await _call('diagnose_heap_histogram', {
      'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint.trim(),
    });
    return HeapHistogramResult.fromJson(data);
  }

  static Future<VmDiagnostics> diagnoseVm({
    required int pid,
    String? runtimeHint,
  }) async {
    final data = await _call('diagnose_vm', {
      'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint.trim(),
    });
    return VmDiagnostics.fromJson(data);
  }

  static Future<PerfCountersResult> diagnosePerfCounters({
    required int pid,
    String? runtimeHint,
  }) async {
    final data = await _call('diagnose_perf_counters', {
      'pid': pid,
      if (runtimeHint != null && runtimeHint.trim().isNotEmpty)
        'runtimeHint': runtimeHint.trim(),
    });
    return PerfCountersResult.fromJson(data);
  }
}

class _RustPerformanceMonitorOperations
    implements PerformanceMonitorOperations, PerformanceDiagnosticsOperations {
  const _RustPerformanceMonitorOperations();

  @override
  Future<PerformanceProbeInfo> probe({required int pid, String? runtimeHint}) =>
      PerformanceMonitorService.probe(pid: pid, runtimeHint: runtimeHint);

  @override
  Future<PerformanceSnapshot> sample({required int pid, String? runtimeHint}) =>
      PerformanceMonitorService.sample(pid: pid, runtimeHint: runtimeHint);

  @override
  Future<PerformanceRecordingStart> startRecording({
    required int pid,
    required String instanceId,
    required String runtimeHint,
    required int timestampMs,
    required int durationSeconds,
  }) => PerformanceMonitorService.startRecording(
    pid: pid,
    instanceId: instanceId,
    runtimeHint: runtimeHint,
    timestampMs: timestampMs,
    durationSeconds: durationSeconds,
  );

  @override
  Future<void> stopRecording({
    required int pid,
    required String jvmName,
    String? runtimeHint,
  }) => PerformanceMonitorService.stopRecording(
    pid: pid,
    jvmName: jvmName,
    runtimeHint: runtimeHint,
  );

  @override
  Future<List<PerformanceRecording>> listRecordings({
    required String instanceId,
  }) => PerformanceMonitorService.listRecordings(instanceId: instanceId);

  @override
  Future<PerformanceAnalysis> analyzeRecording({
    required String instanceId,
    required String fileName,
    String? runtimeHint,
  }) => PerformanceMonitorService.analyzeRecording(
    instanceId: instanceId,
    fileName: fileName,
    runtimeHint: runtimeHint,
  );

  @override
  Future<void> deleteRecording({
    required String instanceId,
    required String fileName,
  }) => PerformanceMonitorService.deleteRecording(
    instanceId: instanceId,
    fileName: fileName,
  );

  @override
  Future<void> openInJmc({
    required String instanceId,
    required String fileName,
  }) => PerformanceMonitorService.openInJmc(
    instanceId: instanceId,
    fileName: fileName,
  );

  @override
  Future<void> openRecordingsDirectory({required String instanceId}) =>
      PerformanceMonitorService.openRecordingsDirectory(instanceId: instanceId);

  @override
  Future<BytecodeResult> readBytecode({
    required String className,
    String? methodName,
    String? descriptor,
    int? lineNumber,
    int? pid,
    String? runtimeHint,
    String? instanceRoot,
    String? startCommand,
  }) => PerformanceMonitorService.readBytecode(
    className: className,
    methodName: methodName,
    descriptor: descriptor,
    lineNumber: lineNumber,
    pid: pid,
    runtimeHint: runtimeHint,
    instanceRoot: instanceRoot,
    startCommand: startCommand,
  );

  @override
  Future<ThreadDumpResult> diagnoseThreads({
    required int pid,
    String? runtimeHint,
  }) => PerformanceMonitorService.diagnoseThreads(
    pid: pid,
    runtimeHint: runtimeHint,
  );

  @override
  Future<HeapHistogramResult> diagnoseHeapHistogram({
    required int pid,
    String? runtimeHint,
  }) => PerformanceMonitorService.diagnoseHeapHistogram(
    pid: pid,
    runtimeHint: runtimeHint,
  );

  @override
  Future<VmDiagnostics> diagnoseVm({required int pid, String? runtimeHint}) =>
      PerformanceMonitorService.diagnoseVm(pid: pid, runtimeHint: runtimeHint);

  @override
  Future<PerfCountersResult> diagnosePerfCounters({
    required int pid,
    String? runtimeHint,
  }) => PerformanceMonitorService.diagnosePerfCounters(
    pid: pid,
    runtimeHint: runtimeHint,
  );
}
