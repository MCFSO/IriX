// 性能监测器端到端 FFI 测试：启动一个真实的本机 Java 工作负载，
// 由 Rust 通过 JDK Attach 探测、jstat 采样、JFR 录制/停止、聚合分析并删除记录。
//
// 需要本机存在 JDK 14+（带 jcmd/jfr/jstat/javac）。没有 JDK 的 CI 环境会直接跳过，
// 不影响其余纯 Dart / widget 测试。

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irix/services/rust_lib.dart';
import 'package:path/path.dart' as p;

typedef _PerfRequestNative =
    Pointer<Utf8> Function(Pointer<Utf8> op, Pointer<Utf8> args);
typedef _PerfRequestDart =
    Pointer<Utf8> Function(Pointer<Utf8> op, Pointer<Utf8> args);

class _PerfFfi {
  _PerfFfi()
    : _lib = openRustLibrary('perf_monitor'),
      _request = openRustLibrary(
        'perf_monitor',
      ).lookupFunction<_PerfRequestNative, _PerfRequestDart>('perf_request');

  final DynamicLibrary _lib;
  final _PerfRequestDart _request;

  Map<String, dynamic> call(String op, Map<String, dynamic> args) {
    final opPtr = op.toNativeUtf8();
    final argsPtr = jsonEncode(args).toNativeUtf8();
    try {
      final resultPtr = _request(opPtr, argsPtr);
      expect(resultPtr, isNot(nullptr), reason: 'Rust perf_request 返回空指针');
      final raw = resultPtr.toDartString();
      freeRustString(_lib, resultPtr);
      final envelope = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (envelope['ok'] != true) {
        fail('Rust $op 失败: ${envelope['code']} ${envelope['error']}');
      }
      return (envelope['data'] as Map).cast<String, dynamic>();
    } finally {
      calloc.free(opPtr);
      calloc.free(argsPtr);
    }
  }
}

List<_JdkBin> _discoverJdks() {
  final found = <_JdkBin>[];
  final seen = <String>{};

  void addFromJava(String javaPath) {
    final javaFile = File(javaPath);
    if (!javaFile.existsSync()) return;
    final binDir = javaFile.parent.path;
    final ext = Platform.isWindows ? '.exe' : '';
    final java = p.join(binDir, 'java$ext');
    final javac = p.join(binDir, 'javac$ext');
    final jcmd = p.join(binDir, 'jcmd$ext');
    final jfr = p.join(binDir, 'jfr$ext');
    if (!File(javac).existsSync() ||
        !File(jcmd).existsSync() ||
        !File(jfr).existsSync()) {
      return;
    }
    final normalized = p.normalize(binDir).toLowerCase();
    if (!seen.add(normalized)) return;
    found.add(_JdkBin(java: java, javac: javac));
  }

  void addFromJcmd(String jcmdPath) {
    final ext = Platform.isWindows ? '.exe' : '';
    addFromJava(p.join(File(jcmdPath).parent.path, 'java$ext'));
  }

  final javaHome = Platform.environment['JAVA_HOME'];
  if (javaHome != null && javaHome.isNotEmpty) {
    final ext = Platform.isWindows ? '.exe' : '';
    addFromJava(p.join(javaHome, 'bin', 'java$ext'));
  }

  try {
    final result = Process.runSync(Platform.isWindows ? 'where.exe' : 'which', [
      'jcmd',
    ]);
    if (result.exitCode == 0) {
      for (final line in (result.stdout as String).split('\n')) {
        final path = line.trim();
        if (path.isNotEmpty) addFromJcmd(path);
      }
    }
  } catch (_) {}

  if (Platform.isWindows) {
    final roots = [
      Platform.environment['ProgramFiles'],
      Platform.environment['ProgramFiles(x86)'],
    ].whereType<String>();
    for (final root in roots) {
      for (final vendor in ['Microsoft', 'Java', 'Eclipse Adoptium', 'Zulu']) {
        final dir = Directory(p.join(root, vendor));
        if (!dir.existsSync()) continue;
        try {
          for (final entity in dir.listSync()) {
            if (entity is! Directory) continue;
            addFromJava(p.join(entity.path, 'bin', 'java.exe'));
          }
        } catch (_) {}
      }
    }
  }
  return found;
}

class _JdkBin {
  const _JdkBin({required this.java, required this.javac});
  final String java;
  final String javac;
}

const String _workloadSource = r'''
import java.util.ArrayList;
import java.util.List;

public class PerfWorkload {
    static volatile long sink;
    public static void main(String[] args) throws Exception {
        List<byte[]> garbage = new ArrayList<>();
        long end = System.nanoTime() + 35_000_000_000L;
        while (System.nanoTime() < end) {
            for (int n = 0; n < 400_000; n++) {
                sink += n * 31L ^ (n >>> 3);
            }
            garbage.add(new byte[256 * 1024]);
            if (garbage.size() > 24) garbage.clear();
            Thread.sleep(5);
        }
    }
}
''';

void main() {
  final jdks = _discoverJdks();
  test('Rust FFI: probe, live sample, JFR record, analyze and delete', () async {
    if (jdks.isEmpty) {
      // 没有 JDK 14+ 的环境（例如纯 UI 的 CI）直接跳过真实 JVM 测试。
      return;
    }
    final jdk = jdks.first;
    // 故意在路径里加入空格与中文：数据根目录可能包含它们，jcmd/jfr 的参数
    // 传递必须仍能正确定位 JFR 文件。
    final temp = Directory.systemTemp.createTempSync('irix perf 中文 ');
    final source = File(p.join(temp.path, 'PerfWorkload.java'));
    source.writeAsStringSync(_workloadSource);
    Process? process;
    int? jvmPid;
    try {
      final compiled = await Process.run(jdk.javac, [
        '-d',
        temp.path,
        source.path,
      ]);
      expect(
        compiled.exitCode,
        0,
        reason: 'javac 编译测试负载失败: ${compiled.stderr}',
      );
      // 通过 cmd.exe / sh 脚本启动，模拟 ServerProcessManager 中根 PID 不是
      // 真正 JVM 的情况（Windows 还可能有 Oracle java.exe shim 再包一层）。
      // Rust 必须从进程树解析出真正加载 jvm.dll 的子进程，而不是对根 PID Attach。
      final script = File(
        p.join(
          temp.path,
          Platform.isWindows ? 'run-workload.bat' : 'run-workload.sh',
        ),
      );
      if (Platform.isWindows) {
        script.writeAsStringSync(
          '@echo off\r\n"${jdk.java}" -Xmx128m -cp "${temp.path}" PerfWorkload\r\n',
        );
        process = await Process.start('cmd.exe', [
          '/d',
          '/c',
          'run-workload.bat',
        ], workingDirectory: temp.path);
      } else {
        script.writeAsStringSync(
          '#!/bin/sh\n"\$1" -Xmx128m -cp "\$2" PerfWorkload\n',
        );
        process = await Process.start('/bin/sh', [
          'run-workload.sh',
          jdk.java,
          temp.path,
        ], workingDirectory: temp.path);
      }
      // 必须消费子进程输出，避免管道写满后负载阻塞。
      process.stdout.listen((_) {});
      process.stderr.listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 900));

      final ffi = _PerfFfi();
      final pid = process.pid;
      final probe = ffi.call('probe', {'pid': pid, 'runtimeHint': jdk.java});
      expect(probe['supported'], isTrue, reason: '探测结果: $probe');
      jvmPid = probe['pid'] as int;
      expect(jvmPid, isNot(pid), reason: '包装进程的 PID 不应被当作 JVM PID');
      expect(probe['jdkMajor'] as int, greaterThanOrEqualTo(14));
      expect(probe['javaExecutable'] as String?, isNotNull);
      expect(probe['jcmdPath'] as String, isNotEmpty);

      final first = ffi.call('sample', {'pid': pid, 'runtimeHint': jdk.java});
      expect(first['rssBytes'] as int, greaterThan(0));
      expect(first['heapCommittedBytes'] as int, greaterThan(0));
      expect(first['heapUsedBytes'] as int, greaterThan(0));
      expect(first['gcCount'] as int, greaterThanOrEqualTo(0));
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      final second = ffi.call('sample', {'pid': pid, 'runtimeHint': jdk.java});
      expect(second['cpuPercent'], isNotNull);
      expect(second['cpuPercent'] as num, greaterThanOrEqualTo(0));
      expect(second['cpuPercent'] as num, lessThanOrEqualTo(100));

      final instanceDir = p.join(temp.path, 'performance', 'ffi-test');
      final started = ffi.call('start_recording', {
        'pid': pid,
        'runtimeHint': jdk.java,
        'instanceDir': instanceDir,
        'instanceId': 'ffi-test',
        'timestampMs': DateTime.now().millisecondsSinceEpoch,
        'durationSeconds': 10,
      });
      expect(started['jvmName'] as String, startsWith('irix-ffi-test-'));
      expect(started['fileName'] as String, endsWith('.jfr'));
      expect(
        File(started['filePath'] as String).parent.path,
        p.normalize(instanceDir),
      );

      await Future<void>.delayed(const Duration(seconds: 4));
      final stopped = ffi.call('stop_recording', {
        'pid': pid,
        'runtimeHint': jdk.java,
        'jvmName': started['jvmName'],
      });
      expect(stopped['stopped'], isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 450));

      final file = File(started['filePath'] as String);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(1000));

      final listed = ffi.call('list_recordings', {'instanceDir': instanceDir});
      final recordings = listed['recordings'] as List;
      expect(
        recordings.any((r) => (r as Map)['fileName'] == started['fileName']),
        isTrue,
      );

      final analysis = ffi.call('analyze_recording', {
        'instanceDir': instanceDir,
        'fileName': started['fileName'],
        'runtimeHint': jdk.java,
      });
      expect(analysis['cpuSampleCount'] as int, greaterThan(0));
      final topMethods = analysis['topMethods'] as List;
      expect(topMethods, isNotEmpty);
      expect(
        topMethods.any((m) => (m as Map)['className'] == 'PerfWorkload'),
        isTrue,
        reason: '热点方法: $topMethods',
      );
      expect(analysis['allocationTotalBytes'] as int, greaterThan(0));
      final topClasses = analysis['topClasses'] as List;
      expect(topClasses, isNotEmpty);
      expect(topClasses.first, isA<Map>());
      expect((topClasses.first as Map)['bytes'] as int, greaterThan(0));
      expect(analysis['topSites'] as List, isNotEmpty);
      expect(analysis['topCpuThreads'] as List, isNotEmpty);
      final topCpuThreads = analysis['topCpuThreads'] as List;
      expect((topCpuThreads.first as Map)['samples'] as int, greaterThan(0));
      expect(analysis['topAllocationThreads'] as List, isNotEmpty);
      final topAllocationThreads = analysis['topAllocationThreads'] as List;
      expect(
        (topAllocationThreads.first as Map)['bytes'] as int,
        greaterThan(0),
      );
      expect(analysis['monitorEnterCount'], isA<int>());
      expect(analysis['threadParkCount'], isA<int>());

      final deleted = ffi.call('delete_recording', {
        'instanceDir': instanceDir,
        'fileName': started['fileName'],
      });
      expect(deleted['deleted'], isTrue);
      expect(file.existsSync(), isFalse);
    } finally {
      if (jvmPid != null) {
        try {
          Process.killPid(jvmPid, ProcessSignal.sigkill);
        } catch (_) {}
      }
      process?.kill(ProcessSignal.sigkill);
      try {
        await process?.exitCode.timeout(const Duration(seconds: 3));
      } catch (_) {}
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    }
  }, timeout: const Timeout(Duration(seconds: 90)));
}
