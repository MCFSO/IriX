// 性能监测器诊断工具箱（字节码 / 线程 / 堆直方图 / VM / 性能计数器）的离线 UI 测试。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irix/l10n/app_localizations.dart';
import 'package:irix/screens/instance_performance_tab.dart';
import 'package:irix/services/performance_monitor/performance_monitor_models.dart';
import 'package:irix/services/performance_monitor/performance_monitor_service.dart';

class _FakeDiagnosticsOps
    implements PerformanceMonitorOperations, PerformanceDiagnosticsOperations {
  _FakeDiagnosticsOps({
    this.probeResult,
    this.snapshots = const <PerformanceSnapshot>[],
    this.analysisResult,
    this.bytecodeResult,
    this.threadDump,
    this.histogram,
    this.vm,
    this.counters,
  });

  final PerformanceProbeInfo? probeResult;
  final List<PerformanceSnapshot> snapshots;
  final PerformanceAnalysis? analysisResult;
  final BytecodeResult? bytecodeResult;
  final ThreadDumpResult? threadDump;
  final HeapHistogramResult? histogram;
  final VmDiagnostics? vm;
  final PerfCountersResult? counters;

  int threadsCalls = 0;
  int histogramCalls = 0;
  int vmCalls = 0;
  int countersCalls = 0;
  String? lastBytecodeClass;
  String? lastBytecodeMethod;
  int? lastBytecodeLine;

  @override
  Future<PerformanceProbeInfo> probe({
    required int pid,
    String? runtimeHint,
  }) async {
    return probeResult!;
  }

  @override
  Future<PerformanceSnapshot> sample({
    required int pid,
    String? runtimeHint,
  }) async {
    return snapshots.first;
  }

  @override
  Future<List<PerformanceRecording>> listRecordings({
    required String instanceId,
  }) async => const <PerformanceRecording>[
    PerformanceRecording(
      fileName: '1766326295000-profile.jfr',
      filePath: '/srv/performance/1766326295000-profile.jfr',
      sizeBytes: 12 * 1024,
      modifiedMs: 1766326295000,
    ),
  ];

  @override
  Future<PerformanceAnalysis> analyzeRecording({
    required String instanceId,
    required String fileName,
    String? runtimeHint,
  }) async => analysisResult!;

  @override
  Future<PerformanceRecordingStart> startRecording({
    required int pid,
    required String instanceId,
    required String runtimeHint,
    required int timestampMs,
    required int durationSeconds,
  }) => throw UnimplementedError();

  @override
  Future<void> stopRecording({
    required int pid,
    required String jvmName,
    String? runtimeHint,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteRecording({
    required String instanceId,
    required String fileName,
  }) => throw UnimplementedError();

  @override
  Future<void> openInJmc({
    required String instanceId,
    required String fileName,
  }) => throw UnimplementedError();

  @override
  Future<void> openRecordingsDirectory({required String instanceId}) =>
      throw UnimplementedError();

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
  }) async {
    lastBytecodeClass = className;
    lastBytecodeMethod = methodName;
    lastBytecodeLine = lineNumber;
    return bytecodeResult!;
  }

  @override
  Future<ThreadDumpResult> diagnoseThreads({
    required int pid,
    String? runtimeHint,
  }) async {
    threadsCalls++;
    return threadDump!;
  }

  @override
  Future<HeapHistogramResult> diagnoseHeapHistogram({
    required int pid,
    String? runtimeHint,
  }) async {
    histogramCalls++;
    return histogram!;
  }

  @override
  Future<VmDiagnostics> diagnoseVm({
    required int pid,
    String? runtimeHint,
  }) async {
    vmCalls++;
    return vm!;
  }

  @override
  Future<PerfCountersResult> diagnosePerfCounters({
    required int pid,
    String? runtimeHint,
  }) async {
    countersCalls++;
    return counters!;
  }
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
  threadCount: 35,
  heapUsedBytes: 256 * 1024 * 1024,
  heapCommittedBytes: 512 * 1024 * 1024,
  metaspaceUsedBytes: 64 * 1024 * 1024,
  gcCount: 8,
  gcTimeMs: 1450,
  youngGcCount: 7,
  youngGcTimeMs: 1000,
  fullGcCount: 1,
  fullGcTimeMs: 450,
  concurrentGcCount: 2,
  concurrentGcTimeMs: 200,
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
  ],
  allocationTotalBytes: 8 * 1024 * 1024,
  topClasses: [],
  topSites: [],
  topCpuThreads: [],
  topAllocationThreads: [],
  gcCount: 8,
  gcPauseMs: 1450,
  maxGcPauseMs: 32,
  monitorEnterCount: 0,
  monitorEnterMs: 0,
  threadParkCount: 0,
  threadParkMs: 0,
);

BytecodeResult _bytecodeResult() {
  return const BytecodeResult(
    classInfo: BytecodeClassInfo(
      internalName: 'com/example/MyServer',
      className: 'com.example.MyServer',
      superName: 'java.lang.Object',
      interfaces: <String>[],
      accessFlags: 33,
      accessLabels: <String>['public', 'super'],
      minorVersion: 0,
      majorVersion: 65,
      javaVersion: '21',
      sourceFile: 'MyServer.java',
      origin: '/srv/server.jar!com/example/MyServer.class',
      originKind: 'classpathJar',
      classBytesLength: 1280,
      constantPoolCount: 64,
      fields: <BytecodeField>[
        BytecodeField(
          name: 'ticks',
          descriptor: 'J',
          accessFlags: 2,
          accessLabels: <String>['private'],
        ),
      ],
    ),
    methods: <BytecodeMethodSummary>[
      BytecodeMethodSummary(
        name: 'tick',
        descriptor: '()V',
        accessFlags: 1,
        accessLabels: <String>['public'],
        hasCode: true,
        lineStart: 42,
        lineEnd: 80,
        codeLength: 4,
      ),
    ],
    selectedMethod: BytecodeMethod(
      name: 'tick',
      descriptor: '()V',
      accessFlags: 1,
      accessLabels: <String>['public'],
      hasCode: true,
      maxStack: 2,
      maxLocals: 1,
      codeLength: 4,
      stackMapFrames: 0,
      lineNumbers: <BytecodeLineNumberEntry>[
        BytecodeLineNumberEntry(startPc: 0, lineNumber: 42),
      ],
      localVariables: <BytecodeLocalVariable>[
        BytecodeLocalVariable(
          index: 0,
          name: 'this',
          descriptor: 'Lcom/example/MyServer;',
          startPc: 0,
          length: 4,
        ),
      ],
      exceptionTable: <BytecodeExceptionHandler>[],
      instructions: <BytecodeInstruction>[
        BytecodeInstruction(
          offset: 0,
          opcode: 42,
          mnemonic: 'aload_0',
          operands: '',
          bytes: '2a',
          lineNumber: 42,
        ),
        BytecodeInstruction(
          offset: 1,
          opcode: 182,
          mnemonic: 'invokevirtual',
          operands: '#7',
          comment: 'Method com/example/World.tick:()V',
          cpIndex: 7,
          bytes: 'b6 00 07',
          lineNumber: 42,
        ),
        BytecodeInstruction(
          offset: 4,
          opcode: 177,
          mnemonic: 'return',
          operands: '',
          bytes: 'b1',
          lineNumber: 42,
        ),
      ],
      rawCodeHex: '2a b6 00 07 b1',
    ),
    matchedBy: 'line',
    requestedMethod: 'tick',
    requestedLineNumber: 42,
  );
}

const _threadDump = ThreadDumpResult(
  totalThreads: 2,
  runnable: 1,
  blocked: 0,
  waiting: 0,
  timedWaiting: 1,
  other: 0,
  deadlocks: 1,
  deadlockThreads: <String>['Server thread'],
  threads: <ThreadDumpThread>[
    ThreadDumpThread(
      name: 'Server thread',
      daemon: false,
      priority: 5,
      state: 'TIMED_WAITING',
      topFrame:
          'at net.minecraft.server.MinecraftServer.tickServer(MinecraftServer.java:1234)',
      frames: <String>[
        'at net.minecraft.server.MinecraftServer.tickServer(MinecraftServer.java:1234)',
        '- parking to wait for <0x1> (a java.util.concurrent.locks.ConditionObject)',
      ],
      locks: <String>['- <0x2> (a java.lang.Object)'],
    ),
    ThreadDumpThread(
      name: 'Worker-1',
      daemon: true,
      priority: 5,
      state: 'RUNNABLE',
      frames: <String>['at com.example.Worker.loop(Worker.java:10)'],
      locks: <String>[],
    ),
  ],
);

const _histogram = HeapHistogramResult(
  totalInstances: 3,
  totalBytes: 1024 * 1024,
  classCount: 2,
  truncated: false,
  entries: <HeapHistogramEntry>[
    HeapHistogramEntry(
      rank: 1,
      className: '[B',
      module: 'java.base@21.0.5',
      instances: 2,
      bytes: 512 * 1024,
    ),
    HeapHistogramEntry(
      rank: 2,
      className: 'com.example.Foo',
      instances: 1,
      bytes: 512 * 1024,
    ),
  ],
);

const _vm = VmDiagnostics(
  version: 'JDK 21.0.5\nJava HotSpot(TM) 64-Bit Server VM',
  uptimeMs: 3600000,
  flags: <String>['-Xmx4g', '-XX:+UseG1GC'],
  commandLine: VmCommandLineInfo(
    jvmArgs: '-Xmx4g -XX:+UseG1GC',
    javaCommand: 'server.jar',
    javaClassPath: 'server.jar',
    launcherType: 'SUN_STANDARD',
    raw: 'jvm_args: -Xmx4g -XX:+UseG1GC',
  ),
  heapInfo: 'garbage-first heap total 4194304K, used 524288K',
  heapTotalBytes: 4 * 1024 * 1024 * 1024,
  heapUsedBytes: 512 * 1024 * 1024,
  classesLoaded: 100,
  classesUnloaded: 2,
  classBytesLoaded: 1024 * 1024,
  classBytesUnloaded: 4096,
  classLoadTimeMs: 250,
  compilerCompiled: 50,
  compilerFailed: 1,
  compilerInvalid: 0,
  compilerTimeMs: 1500,
  compilerFailedMethod: 'com.example.Foo.bar',
  codeCache: 'CodeHeap non-nmethods total 100K',
  memory: NativeMemoryInfo(
    os: OsMemoryInfo(
      rssBytes: 82 * 1024 * 1024,
      peakRssBytes: 90 * 1024 * 1024,
      pageFaults: 1234,
    ),
    nmtEnabled: false,
    nmtCategories: <NativeMemoryCategory>[],
    javaHeapUsedBytes: 64 * 1024 * 1024,
    javaHeapCommittedBytes: 128 * 1024 * 1024,
    metaspace: MetaspaceInfo(
      loaders: 2,
      classes: 573,
      sharedClasses: 559,
      nonClass: SpaceUsage(
        usedBytes: 150 * 1024,
        committedBytes: 384 * 1024,
        capacityBytes: 4 * 1024 * 1024,
        reservedBytes: 64 * 1024 * 1024,
      ),
      classSpace: SpaceUsage(
        usedBytes: 8 * 1024,
        committedBytes: 128 * 1024,
        capacityBytes: 256 * 1024,
        reservedBytes: 1024 * 1024 * 1024,
      ),
      total: SpaceUsage(usedBytes: 158 * 1024, committedBytes: 512 * 1024),
    ),
    codeCache: CodeCacheInfo(
      sizeBytes: 240 * 1024 * 1024,
      usedBytes: 2 * 1024 * 1024,
      maxUsedBytes: 3 * 1024 * 1024,
      freeBytes: 238 * 1024 * 1024,
      blobs: 381,
      nmethods: 74,
      adapters: 212,
      fullCount: 0,
      compilationEnabled: true,
      segments: <CodeHeapSegment>[
        CodeHeapSegment(
          name: 'non-profiled nmethods',
          sizeBytes: 100 * 1024 * 1024,
          usedBytes: 18 * 1024,
          maxUsedBytes: 18 * 1024,
          freeBytes: 100 * 1024 * 1024,
        ),
      ],
    ),
  ),
  systemProperties: <VmSystemProperty>[
    VmSystemProperty(key: 'java.version', value: '21.0.5'),
  ],
  warnings: <String>['示例告警'],
);

const _counters = PerfCountersResult(
  count: 3,
  entries: <PerfCounterEntry>[
    PerfCounterEntry(key: 'java.rt.vmArgs', value: '-Xmx4g'),
    PerfCounterEntry(key: 'java.threads.live', value: '42'),
    PerfCounterEntry(key: 'sun.gc.foo', value: '123'),
  ],
);

class _DynamicNmtOps
    implements PerformanceMonitorOperations, PerformanceDiagnosticsOperations {
  _DynamicNmtOps({required this.vm});

  VmDiagnostics vm;
  final List<int> vmPids = <int>[];
  int probeCalls = 0;

  @override
  Future<PerformanceProbeInfo> probe({
    required int pid,
    String? runtimeHint,
  }) async {
    probeCalls++;
    return PerformanceProbeInfo(
      pid: pid,
      javaExecutable: '/opt/jdk-21/bin/java',
      jcmdPath: '/opt/jdk-21/bin/jcmd',
      jfrPath: '/opt/jdk-21/bin/jfr',
      jstatPath: '/opt/jdk-21/bin/jstat',
      jdkVersion: '21.0.5',
      jdkMajor: 21,
      supported: true,
      imageName: 'java',
    );
  }

  @override
  Future<PerformanceSnapshot> sample({
    required int pid,
    String? runtimeHint,
  }) async => PerformanceSnapshot(
    pid: pid,
    rssBytes: 64 * 1024 * 1024,
    cpuPercent: 1.0,
    heapUsedBytes: 16 * 1024 * 1024,
    heapCommittedBytes: 64 * 1024 * 1024,
    gcCount: 1,
    gcTimeMs: 10,
  );

  @override
  Future<List<PerformanceRecording>> listRecordings({
    required String instanceId,
  }) async => const <PerformanceRecording>[];

  @override
  Future<PerformanceAnalysis> analyzeRecording({
    required String instanceId,
    required String fileName,
    String? runtimeHint,
  }) => throw UnimplementedError();

  @override
  Future<PerformanceRecordingStart> startRecording({
    required int pid,
    required String instanceId,
    required String runtimeHint,
    required int timestampMs,
    required int durationSeconds,
  }) => throw UnimplementedError();

  @override
  Future<void> stopRecording({
    required int pid,
    required String jvmName,
    String? runtimeHint,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteRecording({
    required String instanceId,
    required String fileName,
  }) => throw UnimplementedError();

  @override
  Future<void> openInJmc({
    required String instanceId,
    required String fileName,
  }) => throw UnimplementedError();

  @override
  Future<void> openRecordingsDirectory({required String instanceId}) =>
      throw UnimplementedError();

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
  }) => throw UnimplementedError();

  @override
  Future<ThreadDumpResult> diagnoseThreads({
    required int pid,
    String? runtimeHint,
  }) => throw UnimplementedError();

  @override
  Future<HeapHistogramResult> diagnoseHeapHistogram({
    required int pid,
    String? runtimeHint,
  }) => throw UnimplementedError();

  @override
  Future<VmDiagnostics> diagnoseVm({
    required int pid,
    String? runtimeHint,
  }) async {
    vmPids.add(pid);
    return vm;
  }

  @override
  Future<PerfCountersResult> diagnosePerfCounters({
    required int pid,
    String? runtimeHint,
  }) => throw UnimplementedError();
}

const _vmNmtOn = VmDiagnostics(
  version: 'JDK 21.0.5\nJava HotSpot(TM) 64-Bit Server VM',
  flags: <String>['-Xmx4g', '-XX:NativeMemoryTracking=summary'],
  warnings: <String>[],
  memory: NativeMemoryInfo(
    os: OsMemoryInfo(rssBytes: 90 * 1024 * 1024),
    nmtEnabled: true,
    nmtTotalReservedBytes: 200 * 1024 * 1024,
    nmtTotalCommittedBytes: 100 * 1024 * 1024,
    nmtCategories: <NativeMemoryCategory>[
      NativeMemoryCategory(
        name: 'Java Heap',
        reservedBytes: 150 * 1024 * 1024,
        committedBytes: 80 * 1024 * 1024,
      ),
      NativeMemoryCategory(
        name: 'Thread',
        reservedBytes: 20 * 1024 * 1024,
        committedBytes: 4 * 1024 * 1024,
      ),
    ],
    javaHeapUsedBytes: 40 * 1024 * 1024,
    javaHeapCommittedBytes: 64 * 1024 * 1024,
  ),
);

Future<void> _pumpTab(
  WidgetTester tester,
  Widget tab, {
  Size size = const Size(1280, 1800),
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
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('实时概览展示 Metaspace 与 Young/Full/并发 GC 拆分指标', (tester) async {
    final ops = _FakeDiagnosticsOps(
      probeResult: _probe,
      snapshots: const [_snapshot],
    );
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        operations: ops,
      ),
    );
    expect(find.text('元空间'), findsOneWidget);
    expect(find.text('64.0 MB'), findsOneWidget);
    expect(find.text('Young GC'), findsOneWidget);
    expect(find.text('Full GC'), findsOneWidget);
    expect(find.text('并发 GC'), findsOneWidget);
    expect(find.text('1.00 s'), findsOneWidget);
    expect(find.text('450 ms'), findsOneWidget);
    expect(find.text('共 7 次回收'), findsOneWidget);
    expect(find.text('共 1 次回收'), findsOneWidget);
    expect(find.text('共 2 次回收'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('热点方法可打开字节码查看弹窗并高亮匹配行', (tester) async {
    final ops = _FakeDiagnosticsOps(
      probeResult: _probe,
      snapshots: const [_snapshot],
      analysisResult: _analysis,
      bytecodeResult: _bytecodeResult(),
    );
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        rootPath: '/srv',
        startCommand: 'java -jar server.jar',
        operations: ops,
      ),
    );
    await tester.tap(find.text('分析'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('MyServer.tick'), findsOneWidget);
    await tester.tap(find.byTooltip('查看字节码').first);
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ops.lastBytecodeClass, 'com.example.MyServer');
    expect(ops.lastBytecodeMethod, 'tick');
    expect(ops.lastBytecodeLine, 42);
    expect(find.textContaining('max_stack 2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('bytecode-instr-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('bytecode-instr-1')),
      findsOneWidget,
    );
    expect(
      find.textContaining('Method com/example/World.tick:()V'),
      findsOneWidget,
    );
    expect(find.textContaining('按行号 42 匹配方法'), findsWidgets);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('诊断工具箱五个页签均可加载并展示结果', (tester) async {
    final ops = _FakeDiagnosticsOps(
      probeResult: _probe,
      snapshots: const [_snapshot],
      threadDump: _threadDump,
      histogram: _histogram,
      vm: _vm,
      counters: _counters,
    );
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        rootPath: '/srv',
        startCommand: 'java -jar server.jar',
        operations: ops,
      ),
    );
    expect(find.text('诊断工具箱'), findsOneWidget);
    expect(find.text('Java 字节码'), findsOneWidget);

    // 线程转储
    await tester.tap(find.text('线程转储'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ops.threadsCalls, 1);
    expect(find.text('2 个线程'), findsOneWidget);
    expect(find.text('检测到 1 个死锁'), findsWidgets);
    expect(find.text('Server thread'), findsWidgets);
    expect(find.textContaining('MinecraftServer.tickServer'), findsWidgets);

    // 堆直方图
    await tester.tap(find.text('堆直方图'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ops.histogramCalls, 1);
    expect(find.text('2 个类 · 3 个实例'), findsOneWidget);
    expect(find.text('实例总大小 1.00 MB'), findsOneWidget);
    expect(find.text('com.example.Foo'), findsOneWidget);
    expect(find.text('java.base@21.0.5'), findsOneWidget);

    // VM 信息
    await tester.tap(find.text('VM 信息'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ops.vmCalls, 1);
    expect(find.text('运行时长 1 h 0 min 0 s'), findsOneWidget);
    expect(find.text('已加载 100 个类 · 已卸载 2 个'), findsWidgets);
    expect(find.text('-Xmx4g'), findsOneWidget);
    expect(find.text('已编译 50 · 失败 1 · 无效 0'), findsWidgets);
    expect(find.text('内存拆解'), findsOneWidget);
    expect(find.text('进程内存（OS）'), findsOneWidget);
    expect(find.textContaining('工作集 RSS 82.0 MB'), findsOneWidget);
    expect(find.textContaining('缺页次数 1234'), findsOneWidget);
    expect(find.text('JVM 已知内存区域'), findsOneWidget);
    expect(
      find.textContaining('已用 150 KB · 已提交 384 KB · 保留 64.0 MB'),
      findsOneWidget,
    );
    expect(find.textContaining('2 个加载器 · 573 个类（共享 559）'), findsOneWidget);
    expect(find.textContaining('已用 2.00 MB · 容量 240 MB'), findsOneWidget);
    expect(find.textContaining('当前 JVM 未开启 NMT'), findsOneWidget);
    expect(find.text('系统属性'), findsOneWidget);
    expect(find.text('示例告警'), findsOneWidget);

    // 性能计数器
    await tester.tap(find.text('性能计数器'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(ops.countersCalls, 1);
    expect(find.text('3 个计数器'), findsOneWidget);
    expect(find.text('java.threads · 1'), findsOneWidget);
    final search = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.hintText == '过滤计数器名称或值…',
    );
    expect(search, findsOneWidget);
    await tester.enterText(search, 'gc');
    await tester.pump();
    expect(find.text('显示 1 / 3 个'), findsOneWidget);
    expect(find.text('sun.gc.foo'), findsOneWidget);
    expect(find.text('123'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('离线时诊断工具给出说明但字节码表单仍可用', (tester) async {
    final ops = _FakeDiagnosticsOps();
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: false,
        isDocker: false,
        pid: null,
        operations: ops,
      ),
    );
    expect(find.text('读取字节码'), findsOneWidget);
    await tester.tap(find.text('线程转储'));
    await tester.pump();
    expect(find.textContaining('实例运行并连接 JDK Attach 后才能采集'), findsOneWidget);
    expect(ops.threadsCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('窄屏下诊断工具箱各页签无布局溢出', (tester) async {
    final ops = _FakeDiagnosticsOps(
      probeResult: _probe,
      snapshots: const [_snapshot],
      threadDump: _threadDump,
      histogram: _histogram,
      vm: _vm,
      counters: _counters,
    );
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        rootPath: '/srv',
        startCommand: 'java -jar server.jar',
        operations: ops,
        onRestartWithNmt: () async {},
      ),
      size: const Size(430, 900),
    );
    expect(tester.takeException(), isNull);
    for (final tab in ['线程转储', '堆直方图', 'VM 信息', '性能计数器', 'Java 字节码']) {
      final chip = find.text(tab);
      await tester.ensureVisible(chip);
      await tester.pump();
      await tester.tap(chip);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        tester.takeException(),
        isNull,
        reason: 'tab $tab should not overflow',
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('NMT 快照负载序列化结构化内存并可回读', () {
    final off = PerformanceMonitorService.buildNmtSnapshotPayload(
      instanceId: 'abc',
      pid: 4321,
      vm: _vm,
      capturedAtMs: 1700000000000,
    );
    expect(off['schema'], 1);
    expect(off['kind'], 'nmt-snapshot');
    expect(off['instanceId'], 'abc');
    expect(off['pid'], 4321);
    expect(off['capturedAtMs'], 1700000000000);
    expect(off['nmtEnabled'], false);
    final offMem = NativeMemoryInfo.fromJson(
      (off['memory'] as Map).cast<String, dynamic>(),
    );
    expect(offMem.os?.rssBytes, 82 * 1024 * 1024);
    expect(offMem.os?.pageFaults, 1234);
    expect(offMem.metaspace?.loaders, 2);
    expect(offMem.codeCache?.segments.single.name, 'non-profiled nmethods');
    expect(offMem.nmtCategories, isEmpty);

    final on = PerformanceMonitorService.buildNmtSnapshotPayload(
      instanceId: 'abc',
      pid: 5555,
      vm: _vmNmtOn,
      capturedAtMs: 1700000001000,
    );
    expect(on['nmtEnabled'], true);
    final onMem = NativeMemoryInfo.fromJson(
      (on['memory'] as Map).cast<String, dynamic>(),
    );
    expect(onMem.nmtCategories.map((entry) => entry.name), [
      'Java Heap',
      'Thread',
    ]);
    expect(onMem.nmtCategories.first.committedBytes, 80 * 1024 * 1024);
    expect(onMem.nmtTotalCommittedBytes, 100 * 1024 * 1024);
    expect(onMem.nmtEnabled, isTrue);
  });

  test('saveNmtSnapshot 写入 nmt 子目录并生成可回读 JSON', () async {
    final temp = await Directory.systemTemp.createTemp(
      'irix_nmt_snapshot_test_',
    );
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final record = await PerformanceMonitorService.saveNmtSnapshot(
      instanceId: 'abc',
      pid: 4321,
      vm: _vmNmtOn,
      performanceDirOverride: temp.path,
    );
    expect(record.fileName, startsWith('nmt-'));
    expect(record.fileName, endsWith('.json'));
    expect(
      record.filePath,
      contains('${Platform.pathSeparator}nmt${Platform.pathSeparator}'),
    );
    final file = File(record.filePath);
    expect(await file.exists(), isTrue);
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(json['schema'], 1);
    expect(json['kind'], 'nmt-snapshot');
    expect(json['instanceId'], 'abc');
    expect(json['pid'], 4321);
    expect(json['nmtEnabled'], true);
    final memory = NativeMemoryInfo.fromJson(
      (json['memory'] as Map).cast<String, dynamic>(),
    );
    expect(memory.nmtCategories.length, 2);
    expect(memory.nmtCategories.first.name, 'Java Heap');
    expect(memory.os?.rssBytes, 90 * 1024 * 1024);
  });

  testWidgets('VM 内存拆解支持手工保存快照并提示路径', (tester) async {
    final ops = _DynamicNmtOps(vm: _vm);
    String? savedInstanceId;
    int? savedPid;
    VmDiagnostics? savedVm;
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        rootPath: '/srv',
        startCommand: 'java -jar server.jar',
        operations: ops,
        nmtSnapshotSaver:
            ({
              required String instanceId,
              required int pid,
              required VmDiagnostics vm,
            }) async {
              savedInstanceId = instanceId;
              savedPid = pid;
              savedVm = vm;
              return const NmtSnapshotRecord(
                fileName: 'nmt-1.json',
                filePath: '/perf/abc/nmt/nmt-1.json',
                capturedAtMs: 1,
              );
            },
      ),
    );
    await tester.tap(find.text('VM 信息'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final saveButton = find.text('保存内存快照');
    await tester.ensureVisible(saveButton);
    await tester.pump();
    await tester.tap(saveButton);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(savedInstanceId, 'abc');
    expect(savedPid, 4321);
    expect(savedVm?.memory?.nmtEnabled, isFalse);
    expect(find.text('快照已保存：/perf/abc/nmt/nmt-1.json'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('以 NMT 重启会先保存快照、等待新 PID 并自动读取 NMT 数据', (tester) async {
    final ops = _DynamicNmtOps(vm: _vm);
    final completion = Completer<void>();
    final events = <String>[];
    int? hostPid = 4321;
    var hostRunning = true;
    var restartCalls = 0;
    late StateSetter setHost;
    final host = StatefulBuilder(
      builder: (context, setState) {
        setHost = setState;
        return InstancePerformanceTab(
          instanceId: 'abc',
          isRunning: hostRunning,
          isDocker: false,
          pid: hostPid,
          rootPath: '/srv',
          startCommand: 'java -jar server.jar',
          operations: ops,
          onRestartWithNmt: () {
            restartCalls++;
            events.add('restart:$hostPid');
            setHost(() {
              hostRunning = false;
              hostPid = null;
            });
            return completion.future.then((_) {
              ops.vm = _vmNmtOn;
              events.add('restarted');
              setHost(() {
                hostRunning = true;
                hostPid = 5555;
              });
            });
          },
          nmtSnapshotSaver:
              ({
                required String instanceId,
                required int pid,
                required VmDiagnostics vm,
              }) async {
                events.add('snapshot:$pid:${vm.memory?.nmtEnabled}');
                return const NmtSnapshotRecord(
                  fileName: 'nmt-1.json',
                  filePath: '/perf/abc/nmt/nmt-1.json',
                  capturedAtMs: 1,
                );
              },
        );
      },
    );
    await _pumpTab(tester, host);
    await tester.tap(find.text('VM 信息'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.textContaining('当前 JVM 未开启 NMT'), findsOneWidget);
    final restartButton = find.text('以 NMT 重启…');
    await tester.ensureVisible(restartButton);
    await tester.pump();
    await tester.tap(restartButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('以 NMT 重启实例？'), findsOneWidget);
    final checkbox = find.byType(CheckboxListTile);
    expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
    expect(find.text('保存并重启'), findsOneWidget);
    // 取消勾选后按钮变为普通重启，再勾回恢复「保存并重启」。
    await tester.tap(checkbox);
    await tester.pump();
    expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
    expect(find.text('重启'), findsOneWidget);
    await tester.tap(checkbox);
    await tester.pump();
    expect(tester.widget<CheckboxListTile>(checkbox).value, isTrue);
    expect(find.text('保存并重启'), findsOneWidget);

    await tester.tap(find.text('保存并重启'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(events, ['snapshot:4321:false', 'restart:4321']);
    expect(restartCalls, 1);
    expect(find.textContaining('正在以 NMT 重启，等待新的 JVM 进程'), findsOneWidget);

    completion.complete();
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(ops.vmPids.first, 4321);
    expect(ops.vmPids.last, 5555);
    expect(ops.vmPids.length, greaterThanOrEqualTo(2));
    expect(find.text('Java Heap'), findsOneWidget);
    expect(find.textContaining('NMT 已开启'), findsOneWidget);
    expect(find.text('已以 NMT 重启并读取内存拆解数据'), findsOneWidget);
    // NMT 已启用后不再展示「以 NMT 重启…」，仍可手工保存快照。
    expect(find.text('以 NMT 重启…'), findsNothing);
    expect(find.text('保存内存快照'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('启动命令首项不是 java 时禁用 NMT 重启并给出说明', (tester) async {
    final ops = _DynamicNmtOps(vm: _vm);
    await _pumpTab(
      tester,
      InstancePerformanceTab(
        instanceId: 'abc',
        isRunning: true,
        isDocker: false,
        pid: 4321,
        rootPath: '/srv',
        startCommand: './start.sh',
        operations: ops,
        onRestartWithNmt: () async {},
      ),
    );
    await tester.tap(find.text('VM 信息'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final buttonText = find.text('以 NMT 重启…');
    await tester.ensureVisible(buttonText);
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.ancestor(of: buttonText, matching: find.byType(FilledButton)).first,
    );
    expect(button.onPressed, isNull);
    expect(find.textContaining('当前启动命令首项不是 java'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
