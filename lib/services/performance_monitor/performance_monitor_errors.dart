// 性能监测器错误文案映射。
//
// 独立成文件，供性能页签与诊断工具（字节码查看器等）共用，避免界面文件互相引用。

import '../../l10n/app_localizations.dart';
import 'performance_monitor_models.dart';

/// 将 Rust/服务错误转换为当前语言的提示；未知错误回退为通用文案。
String performanceMonitorErrorText(AppLocalizations l, Object error) {
  String base;
  String detail = '';
  if (error is PerformanceMonitorException) {
    detail = error.detail.trim();
    base = switch (error.code) {
      'invalid_arguments' => l.perf_errorInvalidArguments,
      'process_not_found' => l.perf_errorProcessNotFound,
      'tools_not_found' => l.perf_errorToolsNotFound,
      'jdk_too_old' => l.perf_errorJdkTooOld,
      'tool_timeout' => l.perf_errorToolTimeout,
      'tool_failed' => l.perf_errorToolFailed,
      'recording_not_found' => l.perf_errorRecordingNotFound,
      'analysis_failed' => l.perf_errorAnalysisFailed,
      'jmc_not_found' => l.perf_errorJmcNotFound,
      'io_error' => l.perf_errorIo,
      'internal_error' => l.perf_errorInternal,
      'invalid_response' => l.perf_errorInvalidResponse,
      'class_not_found' => l.perf_errorClassNotFound,
      'method_not_found' => l.perf_errorMethodNotFound,
      'class_file_too_large' => l.perf_errorClassTooLarge,
      'bytecode_failed' => l.perf_errorBytecodeFailed,
      'unsupported_diagnostics' => l.perf_errorUnsupportedDiagnostics,
      'hidden_class_unavailable' => l.perf_errorHiddenClassUnavailable,
      _ => l.perf_errorGeneric,
    };
  } else {
    base = l.perf_errorGeneric;
    detail = error.toString().trim();
  }
  return detail.isEmpty ? base : '$base：$detail';
}
