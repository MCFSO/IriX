// 性能监测器业务入口。
//
// 每次 FFI 调用都放入短生命周期后台 isolate：Rust 内等待 jcmd/jfr/jstat、
// 聚合 JFR JSON 的过程不会阻塞 Flutter UI isolate。传给 isolate 的只有操作名、
// JSON 字符串和最终响应字符串。

import 'dart:convert';
import 'dart:isolate';

import '../app_paths.dart';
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
}

class _RustPerformanceMonitorOperations
    implements PerformanceMonitorOperations {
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
}
