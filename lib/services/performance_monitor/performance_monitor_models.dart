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

// ===== Java 字节码 =====

class BytecodeField {
  const BytecodeField({
    required this.name,
    required this.descriptor,
    required this.accessFlags,
    required this.accessLabels,
  });

  factory BytecodeField.fromJson(Map<String, dynamic> json) {
    return BytecodeField(
      name: _asString(json['name'], '?'),
      descriptor: _asString(json['descriptor'], '?'),
      accessFlags: _asInt(json['accessFlags']),
      accessLabels: _asStringList(json['accessLabels']),
    );
  }

  final String name;
  final String descriptor;
  final int accessFlags;
  final List<String> accessLabels;
}

class BytecodeLineNumberEntry {
  const BytecodeLineNumberEntry({
    required this.startPc,
    required this.lineNumber,
  });

  factory BytecodeLineNumberEntry.fromJson(Map<String, dynamic> json) {
    return BytecodeLineNumberEntry(
      startPc: _asInt(json['startPc']),
      lineNumber: _asInt(json['lineNumber']),
    );
  }

  final int startPc;
  final int lineNumber;
}

class BytecodeLocalVariable {
  const BytecodeLocalVariable({
    required this.index,
    required this.name,
    required this.descriptor,
    required this.startPc,
    required this.length,
  });

  factory BytecodeLocalVariable.fromJson(Map<String, dynamic> json) {
    return BytecodeLocalVariable(
      index: _asInt(json['index']),
      name: _asString(json['name'], '?'),
      descriptor: _asString(json['descriptor'], '?'),
      startPc: _asInt(json['startPc']),
      length: _asInt(json['length']),
    );
  }

  final int index;
  final String name;
  final String descriptor;
  final int startPc;
  final int length;
}

class BytecodeExceptionHandler {
  const BytecodeExceptionHandler({
    required this.startPc,
    required this.endPc,
    required this.handlerPc,
    this.catchType,
  });

  factory BytecodeExceptionHandler.fromJson(Map<String, dynamic> json) {
    return BytecodeExceptionHandler(
      startPc: _asInt(json['startPc']),
      endPc: _asInt(json['endPc']),
      handlerPc: _asInt(json['handlerPc']),
      catchType: _asNullableString(json['catchType']),
    );
  }

  final int startPc;
  final int endPc;
  final int handlerPc;
  final String? catchType;
}

class BytecodeInstruction {
  const BytecodeInstruction({
    required this.offset,
    required this.opcode,
    required this.mnemonic,
    required this.operands,
    required this.bytes,
    this.comment,
    this.branchTarget,
    this.cpIndex,
    this.lineNumber,
    this.switchTargets = const <int>[],
  });

  factory BytecodeInstruction.fromJson(Map<String, dynamic> json) {
    return BytecodeInstruction(
      offset: _asInt(json['offset']),
      opcode: _asInt(json['opcode']),
      mnemonic: _asString(json['mnemonic'], '<unknown>'),
      operands: _asString(json['operands']),
      comment: _asNullableString(json['comment']),
      branchTarget: _asNullableInt(json['branchTarget']),
      cpIndex: _asNullableInt(json['cpIndex']),
      lineNumber: _asNullableInt(json['lineNumber']),
      bytes: _asString(json['bytes']),
      switchTargets: List<int>.unmodifiable(
        (json['switchTargets'] is List)
            ? (json['switchTargets'] as List).whereType<num>().map(
                (value) => value.toInt(),
              )
            : const <int>[],
      ),
    );
  }

  final int offset;
  final int opcode;
  final String mnemonic;
  final String operands;
  final String? comment;
  final int? branchTarget;
  final int? cpIndex;
  final int? lineNumber;
  final String bytes;
  final List<int> switchTargets;

  /// javap 风格的一行反汇编文本。
  String toJavapLine() {
    final buffer = StringBuffer()
      ..write(offset.toString().padLeft(5))
      ..write(': ')
      ..write(mnemonic);
    if (operands.isNotEmpty) {
      buffer
        ..write(' ')
        ..write(operands);
    }
    if (comment != null && comment!.isNotEmpty) {
      buffer
        ..write(' // ')
        ..write(comment);
    }
    return buffer.toString();
  }
}

class BytecodeMethodSummary {
  const BytecodeMethodSummary({
    required this.name,
    required this.descriptor,
    required this.accessFlags,
    required this.accessLabels,
    required this.hasCode,
    required this.codeLength,
    this.lineStart,
    this.lineEnd,
  });

  factory BytecodeMethodSummary.fromJson(Map<String, dynamic> json) {
    return BytecodeMethodSummary(
      name: _asString(json['name'], '?'),
      descriptor: _asString(json['descriptor'], '?'),
      accessFlags: _asInt(json['accessFlags']),
      accessLabels: _asStringList(json['accessLabels']),
      hasCode: json['hasCode'] == true,
      lineStart: _asNullableInt(json['lineStart']),
      lineEnd: _asNullableInt(json['lineEnd']),
      codeLength: _asInt(json['codeLength']),
    );
  }

  final String name;
  final String descriptor;
  final int accessFlags;
  final List<String> accessLabels;
  final bool hasCode;
  final int? lineStart;
  final int? lineEnd;
  final int codeLength;

  String get key => '$name$descriptor';
}

class BytecodeMethod {
  const BytecodeMethod({
    required this.name,
    required this.descriptor,
    required this.accessFlags,
    required this.accessLabels,
    required this.hasCode,
    required this.maxStack,
    required this.maxLocals,
    required this.codeLength,
    required this.stackMapFrames,
    required this.lineNumbers,
    required this.localVariables,
    required this.exceptionTable,
    required this.instructions,
    required this.rawCodeHex,
    this.signature,
  });

  factory BytecodeMethod.fromJson(Map<String, dynamic> json) {
    return BytecodeMethod(
      name: _asString(json['name'], '?'),
      descriptor: _asString(json['descriptor'], '?'),
      accessFlags: _asInt(json['accessFlags']),
      accessLabels: _asStringList(json['accessLabels']),
      signature: _asNullableString(json['signature']),
      hasCode: json['hasCode'] == true,
      maxStack: _asInt(json['maxStack']),
      maxLocals: _asInt(json['maxLocals']),
      codeLength: _asInt(json['codeLength']),
      stackMapFrames: _asInt(json['stackMapFrames']),
      lineNumbers: List<BytecodeLineNumberEntry>.unmodifiable(
        _asMapList(json['lineNumbers']).map(BytecodeLineNumberEntry.fromJson),
      ),
      localVariables: List<BytecodeLocalVariable>.unmodifiable(
        _asMapList(json['localVariables']).map(BytecodeLocalVariable.fromJson),
      ),
      exceptionTable: List<BytecodeExceptionHandler>.unmodifiable(
        _asMapList(
          json['exceptionTable'],
        ).map(BytecodeExceptionHandler.fromJson),
      ),
      instructions: List<BytecodeInstruction>.unmodifiable(
        _asMapList(json['instructions']).map(BytecodeInstruction.fromJson),
      ),
      rawCodeHex: _asString(json['rawCodeHex']),
    );
  }

  final String name;
  final String descriptor;
  final int accessFlags;
  final List<String> accessLabels;
  final String? signature;
  final bool hasCode;
  final int maxStack;
  final int maxLocals;
  final int codeLength;
  final int stackMapFrames;
  final List<BytecodeLineNumberEntry> lineNumbers;
  final List<BytecodeLocalVariable> localVariables;
  final List<BytecodeExceptionHandler> exceptionTable;
  final List<BytecodeInstruction> instructions;
  final String rawCodeHex;

  String get key => '$name$descriptor';
}

class BytecodeClassInfo {
  const BytecodeClassInfo({
    required this.internalName,
    required this.className,
    required this.interfaces,
    required this.accessFlags,
    required this.accessLabels,
    required this.minorVersion,
    required this.majorVersion,
    required this.javaVersion,
    required this.origin,
    required this.originKind,
    required this.classBytesLength,
    required this.constantPoolCount,
    required this.fields,
    this.superName,
    this.sourceFile,
    this.signature,
  });

  factory BytecodeClassInfo.fromJson(Map<String, dynamic> json) {
    return BytecodeClassInfo(
      internalName: _asString(json['internalName']),
      className: _asString(json['className']),
      superName: _asNullableString(json['superName']),
      interfaces: _asStringList(json['interfaces']),
      accessFlags: _asInt(json['accessFlags']),
      accessLabels: _asStringList(json['accessLabels']),
      minorVersion: _asInt(json['minorVersion']),
      majorVersion: _asInt(json['majorVersion']),
      javaVersion: _asString(json['javaVersion']),
      sourceFile: _asNullableString(json['sourceFile']),
      signature: _asNullableString(json['signature']),
      origin: _asString(json['origin']),
      originKind: _asString(json['originKind']),
      classBytesLength: _asInt(json['classBytesLength']),
      constantPoolCount: _asInt(json['constantPoolCount']),
      fields: List<BytecodeField>.unmodifiable(
        _asMapList(json['fields']).map(BytecodeField.fromJson),
      ),
    );
  }

  final String internalName;
  final String className;
  final String? superName;
  final List<String> interfaces;
  final int accessFlags;
  final List<String> accessLabels;
  final int minorVersion;
  final int majorVersion;
  final String javaVersion;
  final String? sourceFile;
  final String? signature;
  final String origin;
  final String originKind;
  final int classBytesLength;
  final int constantPoolCount;
  final List<BytecodeField> fields;
}

class BytecodeResult {
  const BytecodeResult({
    required this.classInfo,
    required this.methods,
    this.selectedMethod,
    this.matchedBy,
    this.requestedMethod,
    this.requestedDescriptor,
    this.requestedLineNumber,
  });

  factory BytecodeResult.fromJson(Map<String, dynamic> json) {
    final methodMap = json['selectedMethod'];
    return BytecodeResult(
      classInfo: BytecodeClassInfo.fromJson(_asMap(json['classInfo'])),
      methods: List<BytecodeMethodSummary>.unmodifiable(
        _asMapList(json['methods']).map(BytecodeMethodSummary.fromJson),
      ),
      selectedMethod: methodMap is Map
          ? BytecodeMethod.fromJson(methodMap.cast<String, dynamic>())
          : null,
      matchedBy: _asNullableString(json['matchedBy']),
      requestedMethod: _asNullableString(json['requestedMethod']),
      requestedDescriptor: _asNullableString(json['requestedDescriptor']),
      requestedLineNumber: _asNullableInt(json['requestedLineNumber']),
    );
  }

  final BytecodeClassInfo classInfo;
  final List<BytecodeMethodSummary> methods;
  final BytecodeMethod? selectedMethod;
  final String? matchedBy;
  final String? requestedMethod;
  final String? requestedDescriptor;
  final int? requestedLineNumber;

  /// 生成 javap 风格文本，便于复制到其他工具或工单。
  String toDisassemblyText() {
    final buffer = StringBuffer();
    final info = classInfo;
    final method = selectedMethod;
    buffer
      ..writeln('Class: ${info.className}')
      ..writeln(
        'Source: ${info.sourceFile ?? '<unknown>'} (Java ${info.javaVersion}, major ${info.majorVersion}, minor ${info.minorVersion})',
      )
      ..writeln('Origin: ${info.origin}')
      ..writeln(
        'Access: ${info.accessLabels.join(' ')}${info.superName == null ? '' : ' extends ${info.superName}'}',
      );
    if (info.interfaces.isNotEmpty) {
      buffer.writeln('Interfaces: ${info.interfaces.join(', ')}');
    }
    if (method != null) {
      buffer
        ..writeln()
        ..writeln(
          'Method: ${method.accessLabels.join(' ')} ${method.name}${method.descriptor}',
        );
      if (method.hasCode) {
        buffer
          ..writeln(
            'Code: max_stack=${method.maxStack}, max_locals=${method.maxLocals}, length=${method.codeLength}, stack_map_frames=${method.stackMapFrames}',
          )
          ..writeln('  #  offset  line  bytes                 mnemonic');
        for (final instruction in method.instructions) {
          buffer.writeln('  ${instruction.toJavapLine()}');
        }
        if (method.exceptionTable.isNotEmpty) {
          buffer
            ..writeln()
            ..writeln('Exception table:')
            ..writeln('   from    to  target type');
          for (final entry in method.exceptionTable) {
            buffer.writeln(
              '  ${entry.startPc.toString().padLeft(5)} ${entry.endPc.toString().padLeft(5)} ${entry.handlerPc.toString().padLeft(7)} ${entry.catchType ?? 'any'}',
            );
          }
        }
      } else {
        buffer.writeln('  (no Code attribute)');
      }
    }
    return buffer.toString();
  }
}

List<String> _asStringList(Object? value) {
  if (value is! List) return const <String>[];
  return List<String>.unmodifiable(value.whereType<String>());
}

// ===== 线程转储 =====

class ThreadDumpThread {
  const ThreadDumpThread({
    required this.name,
    required this.daemon,
    required this.state,
    required this.frames,
    required this.locks,
    this.priority,
    this.topFrame,
  });

  factory ThreadDumpThread.fromJson(Map<String, dynamic> json) {
    return ThreadDumpThread(
      name: _asString(json['name'], '<unnamed>'),
      daemon: json['daemon'] == true,
      priority: _asNullableInt(json['priority']),
      state: _asString(json['state'], 'UNKNOWN'),
      topFrame: _asNullableString(json['topFrame']),
      frames: _asStringList(json['frames']),
      locks: _asStringList(json['locks']),
    );
  }

  final String name;
  final bool daemon;
  final int? priority;
  final String state;
  final String? topFrame;
  final List<String> frames;
  final List<String> locks;
}

class ThreadDumpResult {
  const ThreadDumpResult({
    required this.totalThreads,
    required this.runnable,
    required this.blocked,
    required this.waiting,
    required this.timedWaiting,
    required this.other,
    required this.deadlocks,
    required this.deadlockThreads,
    required this.threads,
  });

  factory ThreadDumpResult.fromJson(Map<String, dynamic> json) {
    return ThreadDumpResult(
      totalThreads: _asInt(json['totalThreads']),
      runnable: _asInt(json['runnable']),
      blocked: _asInt(json['blocked']),
      waiting: _asInt(json['waiting']),
      timedWaiting: _asInt(json['timedWaiting']),
      other: _asInt(json['other']),
      deadlocks: _asInt(json['deadlocks']),
      deadlockThreads: _asStringList(json['deadlockThreads']),
      threads: List<ThreadDumpThread>.unmodifiable(
        _asMapList(json['threads']).map(ThreadDumpThread.fromJson),
      ),
    );
  }

  final int totalThreads;
  final int runnable;
  final int blocked;
  final int waiting;
  final int timedWaiting;
  final int other;
  final int deadlocks;
  final List<String> deadlockThreads;
  final List<ThreadDumpThread> threads;
}

// ===== 堆直方图 =====

class HeapHistogramEntry {
  const HeapHistogramEntry({
    required this.rank,
    required this.className,
    required this.instances,
    required this.bytes,
    this.module,
  });

  factory HeapHistogramEntry.fromJson(Map<String, dynamic> json) {
    return HeapHistogramEntry(
      rank: _asInt(json['rank']),
      className: _asString(json['className'], '<unknown>'),
      module: _asNullableString(json['module']),
      instances: _asInt(json['instances']),
      bytes: _asInt(json['bytes']),
    );
  }

  final int rank;
  final String className;
  final String? module;
  final int instances;
  final int bytes;
}

class HeapHistogramResult {
  const HeapHistogramResult({
    required this.totalInstances,
    required this.totalBytes,
    required this.classCount,
    required this.truncated,
    required this.entries,
  });

  factory HeapHistogramResult.fromJson(Map<String, dynamic> json) {
    return HeapHistogramResult(
      totalInstances: _asInt(json['totalInstances']),
      totalBytes: _asInt(json['totalBytes']),
      classCount: _asInt(json['classCount']),
      truncated: json['truncated'] == true,
      entries: List<HeapHistogramEntry>.unmodifiable(
        _asMapList(json['entries']).map(HeapHistogramEntry.fromJson),
      ),
    );
  }

  final int totalInstances;
  final int totalBytes;
  final int classCount;
  final bool truncated;
  final List<HeapHistogramEntry> entries;
}

// ===== VM 运行状态 =====

class VmCommandLineInfo {
  const VmCommandLineInfo({
    required this.raw,
    this.jvmArgs,
    this.javaCommand,
    this.javaClassPath,
    this.launcherType,
  });

  factory VmCommandLineInfo.fromJson(Map<String, dynamic> json) {
    return VmCommandLineInfo(
      jvmArgs: _asNullableString(json['jvmArgs']),
      javaCommand: _asNullableString(json['javaCommand']),
      javaClassPath: _asNullableString(json['javaClassPath']),
      launcherType: _asNullableString(json['launcherType']),
      raw: _asString(json['raw']),
    );
  }

  final String? jvmArgs;
  final String? javaCommand;
  final String? javaClassPath;
  final String? launcherType;
  final String raw;
}

class VmSystemProperty {
  const VmSystemProperty({required this.key, required this.value});

  factory VmSystemProperty.fromJson(Map<String, dynamic> json) {
    return VmSystemProperty(
      key: _asString(json['key']),
      value: _asString(json['value']),
    );
  }

  final String key;
  final String value;
}

class OsMemoryInfo {
  const OsMemoryInfo({
    required this.rssBytes,
    this.peakRssBytes,
    this.virtualBytes,
    this.commitBytes,
    this.peakCommitBytes,
    this.swapBytes,
    this.pageFaults,
  });

  factory OsMemoryInfo.fromJson(Map<String, dynamic> json) {
    return OsMemoryInfo(
      rssBytes: _asInt(json['rssBytes']),
      peakRssBytes: _asNullableInt(json['peakRssBytes']),
      virtualBytes: _asNullableInt(json['virtualBytes']),
      commitBytes: _asNullableInt(json['commitBytes']),
      peakCommitBytes: _asNullableInt(json['peakCommitBytes']),
      swapBytes: _asNullableInt(json['swapBytes']),
      pageFaults: _asNullableInt(json['pageFaults']),
    );
  }

  final int rssBytes;
  final int? peakRssBytes;
  final int? virtualBytes;
  final int? commitBytes;
  final int? peakCommitBytes;
  final int? swapBytes;
  final int? pageFaults;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rssBytes': rssBytes,
    'peakRssBytes': peakRssBytes,
    'virtualBytes': virtualBytes,
    'commitBytes': commitBytes,
    'peakCommitBytes': peakCommitBytes,
    'swapBytes': swapBytes,
    'pageFaults': pageFaults,
  };
}

class NativeMemoryCategory {
  const NativeMemoryCategory({
    required this.name,
    required this.reservedBytes,
    required this.committedBytes,
  });

  factory NativeMemoryCategory.fromJson(Map<String, dynamic> json) {
    return NativeMemoryCategory(
      name: _asString(json['name'], '<unknown>'),
      reservedBytes: _asInt(json['reservedBytes']),
      committedBytes: _asInt(json['committedBytes']),
    );
  }

  final String name;
  final int reservedBytes;
  final int committedBytes;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'reservedBytes': reservedBytes,
    'committedBytes': committedBytes,
  };
}

class SpaceUsage {
  const SpaceUsage({
    required this.usedBytes,
    required this.committedBytes,
    this.capacityBytes,
    this.reservedBytes,
  });

  factory SpaceUsage.fromJson(Map<String, dynamic> json) {
    return SpaceUsage(
      usedBytes: _asInt(json['usedBytes']),
      committedBytes: _asInt(json['committedBytes']),
      capacityBytes: _asNullableInt(json['capacityBytes']),
      reservedBytes: _asNullableInt(json['reservedBytes']),
    );
  }

  final int usedBytes;
  final int committedBytes;
  final int? capacityBytes;
  final int? reservedBytes;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'usedBytes': usedBytes,
    'committedBytes': committedBytes,
    'capacityBytes': capacityBytes,
    'reservedBytes': reservedBytes,
  };
}

class MetaspaceInfo {
  const MetaspaceInfo({
    required this.nonClass,
    required this.classSpace,
    required this.total,
    this.loaders,
    this.classes,
    this.sharedClasses,
  });

  factory MetaspaceInfo.fromJson(Map<String, dynamic> json) {
    return MetaspaceInfo(
      loaders: _asNullableInt(json['loaders']),
      classes: _asNullableInt(json['classes']),
      sharedClasses: _asNullableInt(json['sharedClasses']),
      nonClass: SpaceUsage.fromJson(_asMap(json['nonClass'])),
      classSpace: SpaceUsage.fromJson(_asMap(json['classSpace'])),
      total: SpaceUsage.fromJson(_asMap(json['total'])),
    );
  }

  final int? loaders;
  final int? classes;
  final int? sharedClasses;
  final SpaceUsage nonClass;
  final SpaceUsage classSpace;
  final SpaceUsage total;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'loaders': loaders,
    'classes': classes,
    'sharedClasses': sharedClasses,
    'nonClass': nonClass.toJson(),
    'classSpace': classSpace.toJson(),
    'total': total.toJson(),
  };
}

class CodeHeapSegment {
  const CodeHeapSegment({
    required this.name,
    required this.sizeBytes,
    required this.usedBytes,
    required this.maxUsedBytes,
    required this.freeBytes,
  });

  factory CodeHeapSegment.fromJson(Map<String, dynamic> json) {
    return CodeHeapSegment(
      name: _asString(json['name'], '<unknown>'),
      sizeBytes: _asInt(json['sizeBytes']),
      usedBytes: _asInt(json['usedBytes']),
      maxUsedBytes: _asInt(json['maxUsedBytes']),
      freeBytes: _asInt(json['freeBytes']),
    );
  }

  final String name;
  final int sizeBytes;
  final int usedBytes;
  final int maxUsedBytes;
  final int freeBytes;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'name': name,
    'sizeBytes': sizeBytes,
    'usedBytes': usedBytes,
    'maxUsedBytes': maxUsedBytes,
    'freeBytes': freeBytes,
  };
}

class CodeCacheInfo {
  const CodeCacheInfo({
    required this.sizeBytes,
    required this.usedBytes,
    required this.maxUsedBytes,
    required this.freeBytes,
    required this.segments,
    this.blobs,
    this.nmethods,
    this.adapters,
    this.fullCount,
    this.compilationEnabled,
  });

  factory CodeCacheInfo.fromJson(Map<String, dynamic> json) {
    return CodeCacheInfo(
      sizeBytes: _asInt(json['sizeBytes']),
      usedBytes: _asInt(json['usedBytes']),
      maxUsedBytes: _asInt(json['maxUsedBytes']),
      freeBytes: _asInt(json['freeBytes']),
      blobs: _asNullableInt(json['blobs']),
      nmethods: _asNullableInt(json['nmethods']),
      adapters: _asNullableInt(json['adapters']),
      fullCount: _asNullableInt(json['fullCount']),
      compilationEnabled: json['compilationEnabled'] is bool
          ? json['compilationEnabled'] as bool
          : null,
      segments: List<CodeHeapSegment>.unmodifiable(
        _asMapList(json['segments']).map(CodeHeapSegment.fromJson),
      ),
    );
  }

  final int sizeBytes;
  final int usedBytes;
  final int maxUsedBytes;
  final int freeBytes;
  final int? blobs;
  final int? nmethods;
  final int? adapters;
  final int? fullCount;
  final bool? compilationEnabled;
  final List<CodeHeapSegment> segments;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sizeBytes': sizeBytes,
    'usedBytes': usedBytes,
    'maxUsedBytes': maxUsedBytes,
    'freeBytes': freeBytes,
    'blobs': blobs,
    'nmethods': nmethods,
    'adapters': adapters,
    'fullCount': fullCount,
    'compilationEnabled': compilationEnabled,
    'segments': segments.map((segment) => segment.toJson()).toList(),
  };
}

class NativeMemoryInfo {
  const NativeMemoryInfo({
    required this.nmtEnabled,
    required this.nmtCategories,
    this.os,
    this.nmtTotalReservedBytes,
    this.nmtTotalCommittedBytes,
    this.javaHeapUsedBytes,
    this.javaHeapCommittedBytes,
    this.metaspace,
    this.codeCache,
  });

  factory NativeMemoryInfo.fromJson(Map<String, dynamic> json) {
    final osMap = json['os'];
    final metaMap = json['metaspace'];
    final cacheMap = json['codeCache'];
    return NativeMemoryInfo(
      os: osMap is Map
          ? OsMemoryInfo.fromJson(osMap.cast<String, dynamic>())
          : null,
      nmtEnabled: json['nmtEnabled'] == true,
      nmtTotalReservedBytes: _asNullableInt(json['nmtTotalReservedBytes']),
      nmtTotalCommittedBytes: _asNullableInt(json['nmtTotalCommittedBytes']),
      nmtCategories: List<NativeMemoryCategory>.unmodifiable(
        _asMapList(json['nmtCategories']).map(NativeMemoryCategory.fromJson),
      ),
      javaHeapUsedBytes: _asNullableInt(json['javaHeapUsedBytes']),
      javaHeapCommittedBytes: _asNullableInt(json['javaHeapCommittedBytes']),
      metaspace: metaMap is Map
          ? MetaspaceInfo.fromJson(metaMap.cast<String, dynamic>())
          : null,
      codeCache: cacheMap is Map
          ? CodeCacheInfo.fromJson(cacheMap.cast<String, dynamic>())
          : null,
    );
  }

  final OsMemoryInfo? os;
  final bool nmtEnabled;
  final int? nmtTotalReservedBytes;
  final int? nmtTotalCommittedBytes;
  final List<NativeMemoryCategory> nmtCategories;
  final int? javaHeapUsedBytes;
  final int? javaHeapCommittedBytes;
  final MetaspaceInfo? metaspace;
  final CodeCacheInfo? codeCache;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'os': os?.toJson(),
    'nmtEnabled': nmtEnabled,
    'nmtTotalReservedBytes': nmtTotalReservedBytes,
    'nmtTotalCommittedBytes': nmtTotalCommittedBytes,
    'nmtCategories': nmtCategories
        .map((category) => category.toJson())
        .toList(),
    'javaHeapUsedBytes': javaHeapUsedBytes,
    'javaHeapCommittedBytes': javaHeapCommittedBytes,
    'metaspace': metaspace?.toJson(),
    'codeCache': codeCache?.toJson(),
  };
}

/// 一次落盘的 NMT / 内存快照文件记录。
class NmtSnapshotRecord {
  const NmtSnapshotRecord({
    required this.fileName,
    required this.filePath,
    required this.capturedAtMs,
  });

  final String fileName;
  final String filePath;
  final int capturedAtMs;
}

class VmDiagnostics {
  const VmDiagnostics({
    required this.flags,
    required this.warnings,
    this.version,
    this.uptimeMs,
    this.commandLine,
    this.heapInfo,
    this.heapTotalBytes,
    this.heapUsedBytes,
    this.classesLoaded,
    this.classesUnloaded,
    this.classBytesLoaded,
    this.classBytesUnloaded,
    this.classLoadTimeMs,
    this.compilerCompiled,
    this.compilerFailed,
    this.compilerInvalid,
    this.compilerTimeMs,
    this.compilerFailedMethod,
    this.codeCache,
    this.classloaderStats,
    this.memory,
    this.systemProperties = const <VmSystemProperty>[],
  });

  factory VmDiagnostics.fromJson(Map<String, dynamic> json) {
    final commandMap = json['commandLine'];
    return VmDiagnostics(
      version: _asNullableString(json['version']),
      uptimeMs: _asNullableInt(json['uptimeMs']),
      flags: _asStringList(json['flags']),
      commandLine: commandMap is Map
          ? VmCommandLineInfo.fromJson(commandMap.cast<String, dynamic>())
          : null,
      heapInfo: _asNullableString(json['heapInfo']),
      heapTotalBytes: _asNullableInt(json['heapTotalBytes']),
      heapUsedBytes: _asNullableInt(json['heapUsedBytes']),
      classesLoaded: _asNullableInt(json['classesLoaded']),
      classesUnloaded: _asNullableInt(json['classesUnloaded']),
      classBytesLoaded: _asNullableInt(json['classBytesLoaded']),
      classBytesUnloaded: _asNullableInt(json['classBytesUnloaded']),
      classLoadTimeMs: _asNullableDouble(json['classLoadTimeMs']),
      compilerCompiled: _asNullableInt(json['compilerCompiled']),
      compilerFailed: _asNullableInt(json['compilerFailed']),
      compilerInvalid: _asNullableInt(json['compilerInvalid']),
      compilerTimeMs: _asNullableDouble(json['compilerTimeMs']),
      compilerFailedMethod: _asNullableString(json['compilerFailedMethod']),
      codeCache: _asNullableString(json['codeCache']),
      classloaderStats: _asNullableString(json['classloaderStats']),
      memory: json['memory'] is Map
          ? NativeMemoryInfo.fromJson(
              (json['memory'] as Map).cast<String, dynamic>(),
            )
          : null,
      systemProperties: List<VmSystemProperty>.unmodifiable(
        _asMapList(json['systemProperties']).map(VmSystemProperty.fromJson),
      ),
      warnings: _asStringList(json['warnings']),
    );
  }

  final String? version;
  final int? uptimeMs;
  final List<String> flags;
  final VmCommandLineInfo? commandLine;
  final String? heapInfo;
  final int? heapTotalBytes;
  final int? heapUsedBytes;
  final int? classesLoaded;
  final int? classesUnloaded;
  final int? classBytesLoaded;
  final int? classBytesUnloaded;
  final double? classLoadTimeMs;
  final int? compilerCompiled;
  final int? compilerFailed;
  final int? compilerInvalid;
  final double? compilerTimeMs;
  final String? compilerFailedMethod;
  final String? codeCache;
  final String? classloaderStats;
  final NativeMemoryInfo? memory;
  final List<VmSystemProperty> systemProperties;
  final List<String> warnings;
}

// ===== JVM 性能计数器 =====

class PerfCounterEntry {
  const PerfCounterEntry({required this.key, required this.value});

  factory PerfCounterEntry.fromJson(Map<String, dynamic> json) {
    return PerfCounterEntry(
      key: _asString(json['key']),
      value: _asString(json['value']),
    );
  }

  final String key;
  final String value;

  /// 若值为数值，返回 double，用于排序/格式化；否则 null。
  double? get numericValue => double.tryParse(value);
}

class PerfCountersResult {
  const PerfCountersResult({required this.count, required this.entries});

  factory PerfCountersResult.fromJson(Map<String, dynamic> json) {
    return PerfCountersResult(
      count: _asInt(json['count']),
      entries: List<PerfCounterEntry>.unmodifiable(
        _asMapList(json['entries']).map(PerfCounterEntry.fromJson),
      ),
    );
  }

  final int count;
  final List<PerfCounterEntry> entries;
}
