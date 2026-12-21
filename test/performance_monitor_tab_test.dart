// 性能监测器页签的离线 UI 测试：通过注入假操作，不触碰真实进程、文件或 FFI。

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irix/l10n/app_localizations.dart';
import 'package:irix/screens/instance_performance_tab.dart';
import 'package:irix/services/performance_monitor/performance_monitor_models.dart';
import 'package:irix/services/performance_monitor/performance_monitor_service.dart';

class _FakePerformanceOperations implements PerformanceMonitorOperations {
  _FakePerformanceOperations({
    this.probeResult,
    this.probeError,
    this.snapshots = const <PerformanceSnapshot>[],
    this.recordings = const <PerformanceRecording>[],
    this.analysisResult,
  });

  final PerformanceProbeInfo? probeResult;
  final Object? probeError;
  final List<PerformanceSnapshot> snapshots;
  final List<PerformanceRecording> recordings;
  final PerformanceAnalysis? analysisResult;

  int probeCalls = 0;
  int sampleCalls = 0;
  int listCalls = 0;
  int analyzeCalls = 0;
  String? lastAnalyzedFile;

  @override
  Future<PerformanceProbeInfo> probe({
    required int pid,
    String? runtimeHint,
  }) async {
    probeCalls++;
    if (probeError != null) throw probeError!;
    return probeResult!;
  }

  @override
  Future<PerformanceSnapshot> sample({
    required int pid,
    String? runtimeHint,
  }) async {
    final index = sampleCalls.clamp(0, snapshots.length - 1);
    sampleCalls++;
    return snapshots[index];
  }

  @override
  Future<List<PerformanceRecording>> listRecordings({
    required String instanceId,
  }) async {
    listCalls++;
    return recordings;
  }

  @override
  Future<PerformanceAnalysis> analyzeRecording({
    required String instanceId,
    required String fileName,
    String? runtimeHint,
  }) async {
    analyzeCalls++;
    lastAnalyzedFile = fileName;
    return analysisResult!;
  }

  @override
  Future<PerformanceRecordingStart> startRecording({
    required int pid,
    required String instanceId,
    required String runtimeHint,
    required int timestampMs,
    required int durationSeconds,
  }) => throw UnimplementedError('该 UI 测试不启动录制');

  @override
  Future<void> stopRecording({
    required int pid,
    required String jvmName,
    String? runtimeHint,
  }) => throw UnimplementedError('该 UI 测试不停止录制');

  @override
  Future<void> deleteRecording({
    required String instanceId,
    required String fileName,
  }) => throw UnimplementedError('该 UI 测试不删除记录');

  @override
  Future<void> openInJmc({
    required String instanceId,
    required String fileName,
  }) => throw UnimplementedError('该 UI 测试不启动 JMC');

  @override
  Future<void> openRecordingsDirectory({required String instanceId}) =>
      throw UnimplementedError('该 UI 测试不打开目录');
}

const _probe = PerformanceProbeInfo(
  pid: 4321,
  javaExecutable: '/opt/jdk-21/bin/java',
  jcmdPath: '/opt/jdk-21/bin/jcmd',
  jfrPath: '/opt/jdk-21/bin/jfr',
  jstatPath: '/opt/jdk-21/bin/jstat',
  jdkVersion: '21.0.5',
  jdkMajor: 21,
  supported: true,
  imageName: 'java',
);

const _snapshot = PerformanceSnapshot(
  pid: 4321,
  cpuPercent: 12.5,
  rssBytes: 768 * 1024 * 1024,
  heapUsedBytes: 256 * 1024 * 1024,
  heapCommittedBytes: 512 * 1024 * 1024,
  gcCount: 8,
  gcTimeMs: 1450,
);

const _recording = PerformanceRecording(
  fileName: '1766326295000-profile.jfr',
  filePath: '/data/performance/abc/1766326295000-profile.jfr',
  sizeBytes: 12 * 1024,
  modifiedMs: 1766326295000,
);

const _analysis = PerformanceAnalysis(
  fileName: '1766326295000-profile.jfr',
  fileSizeBytes: 12 * 1024,
  cpuSampleCount: 120,
  topMethods: [
    HotMethod(
      className: 'com.example.MyServer',
      methodName: 'tick',
      frameType: 'JIT compiled',
      lineNumber: 42,
      samples: 72,
      percent: 60,
    ),
    HotMethod(
      className: 'java.util.HashMap',
      methodName: 'getNode',
      frameType: 'Interpreted',
      samples: 18,
      percent: 15,
    ),
  ],
  allocationTotalBytes: 8 * 1024 * 1024,
  topClasses: [
    AllocationClass(className: '[B', bytes: 6 * 1024 * 1024, percent: 75),
    AllocationClass(
      className: 'java.lang.String',
      bytes: 2 * 1024 * 1024,
      percent: 25,
    ),
  ],
  topSites: [
    AllocationSite(
      className: '[B',
      classMethod: 'com.example.World',
      methodName: 'copyChunk',
      lineNumber: 18,
      bytes: 6 * 1024 * 1024,
      percent: 75,
    ),
  ],
  topCpuThreads: [
    CpuThreadHotspot(name: 'Server thread', samples: 84, percent: 70),
    CpuThreadHotspot(name: 'Worker thread', samples: 36, percent: 30),
  ],
  topAllocationThreads: [
    AllocationThreadHotspot(
      name: 'Netty IO',
      bytes: 6 * 1024 * 1024,
      percent: 75,
    ),
    AllocationThreadHotspot(
      name: 'Server thread',
      bytes: 2 * 1024 * 1024,
      percent: 25,
    ),
  ],
  gcCount: 8,
  gcPauseMs: 1450,
  maxGcPauseMs: 32,
  jvmCpuPercent: 12.5,
  threadsActive: 35,
  threadsPeak: 41,
  rssPeakBytes: 800 * 1024 * 1024,
  heapUsedBytes: 256 * 1024 * 1024,
  monitorEnterCount: 2,
  monitorEnterMs: 15,
  threadParkCount: 5,
  threadParkMs: 250,
);

void main() {
  Future<void> pumpTab(
    WidgetTester tester,
    Widget tab, {
    Size size = const Size(1280, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.green,
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: tab),
      ),
    );
    // 让假 Future 的微任务依次完成（initState → list → probe → sample）。
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets('停止状态显示等待提示并可浏览空记录', (tester) async {
    final operations = _FakePerformanceOperations();
    await pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: false,
        isDocker: false,
        pid: null,
        operations: operations,
      ),
    );

    expect(find.text('性能监测器'), findsOneWidget);
    expect(find.text('等待实例运行'), findsOneWidget);
    expect(find.text('JFR 性能记录'), findsOneWidget);
    expect(find.text('JFR 分析'), findsOneWidget);
    expect(find.text('开始记录'), findsNothing);
    expect(find.textContaining('还没有采样记录'), findsOneWidget);
    expect(operations.probeCalls, 0);
    expect(operations.listCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Docker 实例显示不可用说明且不展示控制台', (tester) async {
    final operations = _FakePerformanceOperations();
    await pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'docker-abc',
        isRunning: true,
        isDocker: true,
        pid: 987,
        operations: operations,
      ),
    );

    expect(find.text('Docker 实例暂不支持性能监测'), findsOneWidget);
    expect(find.text('JFR 性能记录'), findsNothing);
    expect(operations.probeCalls, 0);
  });

  testWidgets('实时指标、采样记录和 JFR 聚合结果能完整呈现', (tester) async {
    final operations = _FakePerformanceOperations(
      probeResult: _probe,
      snapshots: const [_snapshot],
      recordings: const [_recording],
      analysisResult: _analysis,
    );
    await pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        runtimeHint: '/opt/jdk-21/bin/java',
        operations: operations,
      ),
    );

    expect(find.text('实时概览'), findsOneWidget);
    expect(find.text('12.5%'), findsOneWidget);
    expect(find.text('256 MB'), findsOneWidget);
    expect(find.textContaining('已提交 512 MB'), findsOneWidget);
    expect(find.text('768 MB'), findsOneWidget);
    expect(find.text('1.45 s'), findsOneWidget);
    expect(find.text('共 8 次回收'), findsOneWidget);
    expect(find.text('开始记录'), findsOneWidget);
    expect(find.text('1766326295000-profile.jfr'), findsOneWidget);
    expect(find.text('分析'), findsOneWidget);
    expect(operations.probeCalls, 1);
    expect(operations.sampleCalls, greaterThanOrEqualTo(1));

    await tester.tap(find.text('分析'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(operations.analyzeCalls, 1);
    expect(operations.lastAnalyzedFile, '1766326295000-profile.jfr');
    expect(find.text('120 个 CPU 样本'), findsOneWidget);
    expect(find.text('同步锁竞争 2 次 · 15 ms'), findsOneWidget);
    expect(find.text('线程挂起 5 次 · 250 ms'), findsOneWidget);
    expect(find.text('热点线程'), findsOneWidget);
    expect(find.text('CPU 采样线程'), findsOneWidget);
    expect(find.text('分配采样线程'), findsOneWidget);
    expect(find.text('Netty IO'), findsOneWidget);
    expect(find.text('70.0% · 84 个样本'), findsOneWidget);
    expect(find.text('热点方法'), findsOneWidget);
    expect(find.text('MyServer.tick'), findsOneWidget);
    expect(find.text('60.0%'), findsOneWidget);
    expect(find.text('分配最多的类'), findsOneWidget);
    expect(find.text('分配热点'), findsOneWidget);
    expect(find.text('World.copyChunk:18'), findsOneWidget);
    expect(find.textContaining('仅展示采样热点'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 卸载页面，取消每 2 秒轮询定时器。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('探测失败时展示本地化错误并可重试', (tester) async {
    final operations = _FakePerformanceOperations(
      probeError: const PerformanceMonitorException(
        code: 'tools_not_found',
        detail: 'detail',
      ),
    );
    await pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        operations: operations,
      ),
    );

    expect(find.text('性能监测器暂时不可用'), findsOneWidget);
    expect(find.textContaining('未找到完整的 JDK 工具'), findsOneWidget);
    expect(find.textContaining('detail'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(operations.probeCalls, 1);
  });
}
