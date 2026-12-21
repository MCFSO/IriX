// 性能监测器 Rust FFI（xmc_perf_monitor）。
//
// 这个封装只负责把请求字符串交给 Rust 并取回响应字符串；所有采样、JFR 聚合、
// 文件管理与工具子进程都由 Rust 完成。业务层在后台 isolate 中调用 requestRaw，
// 避免同步 FFI 调用占用 Flutter UI isolate。

import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../rust_lib.dart';

typedef PerfRequestNative =
    Pointer<Utf8> Function(Pointer<Utf8> op, Pointer<Utf8> args);
typedef PerfRequestDart =
    Pointer<Utf8> Function(Pointer<Utf8> op, Pointer<Utf8> args);

typedef FreeStringNative = Void Function(Pointer<Utf8> ptr);
typedef FreeStringDart = void Function(Pointer<Utf8> ptr);

class PerformanceMonitorNative {
  PerformanceMonitorNative._(DynamicLibrary lib)
    : _request = lib.lookupFunction<PerfRequestNative, PerfRequestDart>(
        'perf_request',
      ),
      _freeString = lib.lookupFunction<FreeStringNative, FreeStringDart>(
        'free_string',
      );

  static PerformanceMonitorNative? _instance;

  final PerfRequestDart _request;
  final FreeStringDart _freeString;

  /// 当前 isolate 内的单例。FFI 动态库会按 isolate 分别加载。
  static PerformanceMonitorNative get instance =>
      _instance ??= PerformanceMonitorNative._(
        openRustLibrary(
          'perf_monitor',
          notFoundHint: '性能监测器需要 xmc_perf_monitor 动态库；请重新运行 Rust 构建脚本。',
        ),
      );

  /// 同步调用 Rust。业务代码应通过 PerformanceMonitorService 在后台 isolate 调用。
  String requestRaw(String op, String argsJson) {
    final opPtr = op.toNativeUtf8();
    final argsPtr = argsJson.toNativeUtf8();
    try {
      final resultPtr = _request(opPtr, argsPtr);
      if (resultPtr == nullptr) {
        return '{"ok":false,"code":"internal_error","error":"Rust 返回了空指针"}';
      }
      try {
        return resultPtr.toDartString();
      } finally {
        _freeString(resultPtr);
      }
    } finally {
      calloc.free(opPtr);
      calloc.free(argsPtr);
    }
  }
}
