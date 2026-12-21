// 本地实例详情页的「性能」页签（设置 → 实验室中的实验性功能）。
//
// 该页面只做调度与展示：实时采样、JFR 录制/停止、jstat 解析、JFR 聚合都在
// Rust xmc_perf_monitor 中完成，且由 PerformanceMonitorService 放到后台 isolate
// 调用。这里不修改 Java 进程的启动参数，也不执行停止/重启实例的操作。

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../services/performance_monitor/performance_monitor_models.dart';
import '../services/performance_monitor/performance_monitor_service.dart';
import '../services/time_service.dart';
import '../utils/apple_widgets.dart';

const List<int> _recordingDurations = <int>[15, 30, 60, 120];
const int _historyLimit = 40;
const Duration _pollInterval = Duration(seconds: 2);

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
      _ => l.perf_errorGeneric,
    };
  } else {
    base = l.perf_errorGeneric;
    detail = error.toString().trim();
  }
  return detail.isEmpty ? base : '$base：$detail';
}

/// 紧凑的二进制单位格式（B / KB / MB / GB）。
String formatPerfBytes(int bytes) {
  if (bytes < 0) return '—';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit == 0
      ? 0
      : value >= 100
      ? 0
      : value >= 10
      ? 1
      : 2;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

String formatPerfMilliseconds(double milliseconds) {
  if (!milliseconds.isFinite || milliseconds < 0) return '—';
  if (milliseconds < 1000) return '${milliseconds.toStringAsFixed(0)} ms';
  final seconds = milliseconds / 1000;
  if (seconds < 60) return '${seconds.toStringAsFixed(2)} s';
  final minutes = seconds ~/ 60;
  final remain = seconds - minutes * 60;
  return '$minutes min ${remain.toStringAsFixed(1)} s';
}

String _formatCountdown(int totalSeconds) {
  final safe = math.max(0, totalSeconds);
  final minutes = safe ~/ 60;
  final seconds = safe % 60;
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}

String _shortClassName(String className) {
  final index = className.lastIndexOf('.');
  return index >= 0 ? className.substring(index + 1) : className;
}

String _recordingTime(int milliseconds) {
  if (milliseconds <= 0) return '—';
  return DateFormat(
    'yyyy-MM-dd HH:mm:ss',
  ).format(DateTime.fromMillisecondsSinceEpoch(milliseconds));
}

/// 本地实例的「性能」页签。
class InstancePerformanceTab extends StatefulWidget {
  const InstancePerformanceTab({
    super.key,
    required this.instanceId,
    required this.isRunning,
    required this.isDocker,
    required this.pid,
    this.runtimeHint,
    this.operations,
  });

  final String instanceId;
  final bool isRunning;
  final bool isDocker;
  final int? pid;

  /// 实例配置中的 Java（自定义 java 可执行文件或启动命令首项）。
  final String? runtimeHint;

  /// 测试可注入假实现；生产环境为 Rust FFI 实现。
  final PerformanceMonitorOperations? operations;

  @override
  State<InstancePerformanceTab> createState() => _InstancePerformanceTabState();
}

class _InstancePerformanceTabState extends State<InstancePerformanceTab> {
  Timer? _pollTimer;
  int _liveGeneration = 0;
  int? _pollingGeneration;
  bool _probing = false;
  PerformanceProbeInfo? _probe;
  PerformanceSnapshot? _latest;
  Object? _statusError;
  final List<double> _cpuHistory = <double>[];
  final List<double> _heapHistory = <double>[];

  bool _loadingRecordings = true;
  Object? _recordingsError;
  List<PerformanceRecording> _recordings = <PerformanceRecording>[];
  PerformanceRecordingStart? _active;
  bool _startingRecording = false;
  bool _finishingRecording = false;
  int _selectedDuration = 30;

  bool _analyzing = false;
  String? _analyzingFile;
  String? _lastAnalysisRequest;
  PerformanceAnalysis? _analysis;
  Object? _analysisError;

  bool get _liveReady =>
      widget.isRunning && !widget.isDocker && widget.pid != null;

  PerformanceMonitorOperations get _ops =>
      widget.operations ?? PerformanceMonitorService.operations;

  String? get _effectiveRuntimeHint =>
      _probe?.javaExecutable ??
      PerformanceMonitorService.rememberedRuntimeHint(widget.instanceId) ??
      widget.runtimeHint;

  @override
  void initState() {
    super.initState();
    _active = PerformanceMonitorService.activeRecordingFor(widget.instanceId);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    await _refreshRecordings();
    if (!mounted) return;
    if (_liveReady) {
      await _connectLive();
    } else if (_active != null) {
      // 实例已停止时 JFR 会在 VM 退出阶段落盘；这里不再尝试 Attach。
      PerformanceMonitorService.forgetActiveRecording(widget.instanceId);
      _active = null;
      unawaited(_refreshAfterStop());
    }
  }

  @override
  void didUpdateWidget(covariant InstancePerformanceTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.instanceId != widget.instanceId) {
      _invalidateLive();
      _recordings = <PerformanceRecording>[];
      _analysis = null;
      _analysisError = null;
      _lastAnalysisRequest = null;
      _loadingRecordings = true;
      _active = PerformanceMonitorService.activeRecordingFor(widget.instanceId);
      unawaited(_refreshRecordings());
      if (_liveReady) unawaited(_connectLive());
      return;
    }
    final liveInputChanged =
        oldWidget.pid != widget.pid ||
        oldWidget.runtimeHint != widget.runtimeHint ||
        oldWidget.isRunning != widget.isRunning ||
        oldWidget.isDocker != widget.isDocker;
    if (!liveInputChanged) return;

    _invalidateLive();
    if (_liveReady) {
      if (oldWidget.pid != widget.pid && _active != null) {
        // PID 变化意味着旧 JVM 已结束，旧活动记录不再可停止。
        PerformanceMonitorService.forgetActiveRecording(widget.instanceId);
        _active = null;
        unawaited(_refreshAfterStop());
      }
      unawaited(_connectLive());
    } else {
      if (_active != null) {
        PerformanceMonitorService.forgetActiveRecording(widget.instanceId);
        _active = null;
        unawaited(_refreshAfterStop());
      }
    }
  }

  @override
  void dispose() {
    _liveGeneration++;
    _pollTimer?.cancel();
    super.dispose();
  }

  void _invalidateLive() {
    _liveGeneration++;
    _pollTimer?.cancel();
    _pollTimer = null;
    _probing = false;
    _pollingGeneration = null;
    _probe = null;
    _latest = null;
    _statusError = null;
    _cpuHistory.clear();
    _heapHistory.clear();
  }

  Future<void> _refreshAfterStop() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) await _refreshRecordings();
  }

  Future<void> _connectLive() async {
    final pid = widget.pid;
    if (pid == null || !widget.isRunning || widget.isDocker) return;
    final generation = ++_liveGeneration;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (mounted) {
      setState(() {
        _probing = true;
        _probe = null;
        _latest = null;
        _statusError = null;
        _cpuHistory.clear();
        _heapHistory.clear();
      });
    }
    try {
      final info = await _ops.probe(pid: pid, runtimeHint: widget.runtimeHint);
      if (!mounted || generation != _liveGeneration) return;
      PerformanceMonitorService.rememberRuntimeHint(
        widget.instanceId,
        info.javaExecutable,
      );
      setState(() {
        _probe = info;
        _probing = false;
        _statusError = null;
      });
      if (!info.supported) return;
      final hint = info.javaExecutable ?? _effectiveRuntimeHint;
      // probe 可能通过进程树解析到真正的 JVM（跳过 java.exe shim / cmd 包装）。
      final jvmPid = info.pid;
      unawaited(_pollOnce(jvmPid, hint, generation));
      _pollTimer = Timer.periodic(_pollInterval, (_) {
        unawaited(_pollOnce(jvmPid, hint, generation));
      });
      unawaited(_checkActiveExpiry(generation));
    } catch (error) {
      if (!mounted || generation != _liveGeneration) return;
      setState(() {
        _probing = false;
        _statusError = error;
      });
    }
  }

  Future<void> _pollOnce(int pid, String? hint, int generation) async {
    if (!mounted || generation != _liveGeneration) return;
    if (_pollingGeneration == generation) return;
    _pollingGeneration = generation;
    try {
      final snapshot = await _ops.sample(pid: pid, runtimeHint: hint);
      if (!mounted || generation != _liveGeneration) return;
      setState(() {
        _latest = snapshot;
        _statusError = null;
        final cpu = snapshot.cpuPercent;
        if (cpu != null) {
          _cpuHistory.add(cpu);
          while (_cpuHistory.length > _historyLimit) {
            _cpuHistory.removeAt(0);
          }
        }
        final heap = snapshot.heapPercent;
        if (heap != null) {
          _heapHistory.add(heap);
          while (_heapHistory.length > _historyLimit) {
            _heapHistory.removeAt(0);
          }
        }
      });
      await _checkActiveExpiry(generation);
    } catch (error) {
      if (!mounted || generation != _liveGeneration) return;
      _pollTimer?.cancel();
      _pollTimer = null;
      setState(() {
        _statusError = error;
      });
    } finally {
      if (_pollingGeneration == generation) _pollingGeneration = null;
    }
  }

  Future<void> _checkActiveExpiry(int generation) async {
    final active = _active;
    if (active == null || _finishingRecording) return;
    if (!_liveReady || generation != _liveGeneration) return;
    final elapsedMs = TimeService.instance.nowUnixMs() - active.startedAtMs;
    if (elapsedMs < active.durationSeconds * 1000) return;
    await _finishExpiredActive();
  }

  Future<void> _finishExpiredActive() async {
    if (_finishingRecording) return;
    final active = _active;
    if (active == null) return;
    setState(() {
      _finishingRecording = true;
      _analyzing = true;
      _analyzingFile = active.fileName;
      _lastAnalysisRequest = active.fileName;
      _analysisError = null;
    });
    PerformanceMonitorService.forgetActiveRecording(widget.instanceId);
    unawaited(_refreshRecordings());

    Object? lastError;
    // duration 到点后 JVM 自动 flush 记录；文件落盘/关闭可能需要一点时间。
    for (var attempt = 0; attempt < 6; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      try {
        final result = await _ops.analyzeRecording(
          instanceId: widget.instanceId,
          fileName: active.fileName,
          runtimeHint: _effectiveRuntimeHint,
        );
        if (!mounted) return;
        setState(() {
          _active = null;
          _analysis = result;
          _analysisError = null;
          _lastAnalysisRequest = active.fileName;
          _analyzing = false;
          _analyzingFile = null;
          _finishingRecording = false;
        });
        unawaited(_refreshRecordings());
        return;
      } catch (error) {
        lastError = error;
        final retryable =
            error is PerformanceMonitorException &&
            error.code == 'analysis_failed';
        if (!retryable) break;
      }
    }
    if (!mounted) return;
    setState(() {
      _active = null;
      _finishingRecording = false;
      _analyzing = false;
      _analyzingFile = null;
      _analysisError = lastError;
      _lastAnalysisRequest = active.fileName;
    });
    unawaited(_refreshRecordings());
  }

  Future<void> _startRecording() async {
    if (_active != null || _startingRecording || _finishingRecording) return;
    final info = _probe;
    if (info == null || !info.supported || !_liveReady) return;
    final pid = info.pid;
    setState(() => _startingRecording = true);
    try {
      final start = await _ops.startRecording(
        pid: pid,
        instanceId: widget.instanceId,
        runtimeHint: info.javaExecutable ?? _effectiveRuntimeHint ?? '',
        timestampMs: TimeService.instance.nowUnixMs(),
        durationSeconds: _selectedDuration,
      );
      PerformanceMonitorService.rememberActiveRecording(
        widget.instanceId,
        start,
      );
      if (!mounted) return;
      setState(() {
        _active = start;
        _startingRecording = false;
        _analysisError = null;
      });
      unawaited(_refreshRecordings());
    } catch (error) {
      if (!mounted) return;
      setState(() => _startingRecording = false);
      _showErrorSnack(error);
    }
  }

  Future<void> _stopAndAnalyze() async {
    final active = _active;
    if (active == null || _finishingRecording) return;
    final pid = _probe?.pid ?? widget.pid;
    if (pid == null) return;
    setState(() => _finishingRecording = true);
    try {
      await _ops.stopRecording(
        pid: pid,
        jvmName: active.jvmName,
        runtimeHint: _effectiveRuntimeHint,
      );
    } on PerformanceMonitorException catch (error) {
      if (error.code != 'recording_not_found' &&
          error.code != 'process_not_found') {
        if (!mounted) return;
        setState(() => _finishingRecording = false);
        _showErrorSnack(error);
        return;
      }
      // 记录可能已经自动结束或 JVM 刚好退出，继续尝试分析已落盘的文件。
    } catch (error) {
      if (!mounted) return;
      setState(() => _finishingRecording = false);
      _showErrorSnack(error);
      return;
    }
    if (!mounted) return;
    PerformanceMonitorService.forgetActiveRecording(widget.instanceId);
    setState(() {
      _active = null;
      _finishingRecording = false;
    });
    await _refreshRecordings();
    if (mounted) await _analyzeFile(active.fileName);
  }

  Future<void> _refreshRecordings() async {
    try {
      final list = await _ops.listRecordings(instanceId: widget.instanceId);
      if (!mounted) return;
      setState(() {
        _recordings = list;
        _loadingRecordings = false;
        _recordingsError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingRecordings = false;
        _recordingsError = error;
      });
    }
  }

  Future<void> _analyzeFile(String fileName) async {
    if (_analyzing) return;
    setState(() {
      _analyzing = true;
      _analyzingFile = fileName;
      _lastAnalysisRequest = fileName;
      _analysisError = null;
    });
    try {
      final result = await _ops.analyzeRecording(
        instanceId: widget.instanceId,
        fileName: fileName,
        runtimeHint: _effectiveRuntimeHint,
      );
      if (!mounted) return;
      setState(() {
        _analysis = result;
        _analyzing = false;
        _analyzingFile = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _analysisError = error;
        _analyzing = false;
        _analyzingFile = null;
      });
      if (error is PerformanceMonitorException &&
          error.code == 'recording_not_found') {
        unawaited(_refreshRecordings());
      }
    }
  }

  Future<void> _deleteRecording(PerformanceRecording recording) async {
    final confirmed = await showAppDialog<bool>(context, (dialogContext) {
      final l = AppLocalizations.of(dialogContext);
      return AlertDialog(
        title: Text(l.common_delete),
        content: Text(l.common_deleteItemConfirm(recording.fileName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l.common_delete),
          ),
        ],
      );
    });
    if (confirmed != true || !mounted) return;
    try {
      await _ops.deleteRecording(
        instanceId: widget.instanceId,
        fileName: recording.fileName,
      );
      if (!mounted) return;
      setState(() {
        _recordings = _recordings
            .where((item) => item.fileName != recording.fileName)
            .toList(growable: false);
        if (_analysis?.fileName == recording.fileName) {
          _analysis = null;
          _analysisError = null;
          _lastAnalysisRequest = null;
        }
      });
      await _refreshRecordings();
    } catch (error) {
      if (!mounted) return;
      _showErrorSnack(error);
    }
  }

  Future<void> _openInJmc(PerformanceRecording recording) async {
    try {
      await _ops.openInJmc(
        instanceId: widget.instanceId,
        fileName: recording.fileName,
      );
    } catch (error) {
      if (!mounted) return;
      if (error is PerformanceMonitorException &&
          error.code == 'jmc_not_found') {
        await showAppDialog<void>(context, (dialogContext) {
          final l = AppLocalizations.of(dialogContext);
          return AlertDialog(
            icon: const Icon(Icons.open_in_new),
            title: Text(l.perf_jmcMissingTitle),
            content: Text(l.perf_jmcMissingDescription),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(l.common_ok),
              ),
            ],
          );
        });
      } else {
        _showErrorSnack(error);
      }
    }
  }

  Future<void> _openRecordingsDirectory() async {
    try {
      await _ops.openRecordingsDirectory(instanceId: widget.instanceId);
    } catch (error) {
      if (!mounted) return;
      _showErrorSnack(error);
    }
  }

  void _showErrorSnack(Object error) {
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(performanceMonitorErrorText(l, error))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final livePillVisible =
        _liveReady &&
        _probe?.supported == true &&
        _statusError == null &&
        !_probing;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(l, theme, livePillVisible),
                const SizedBox(height: 18),
                if (widget.isDocker)
                  _NoticePanel(
                    icon: Icons.layers_clear_outlined,
                    accent: theme.colorScheme.tertiary,
                    title: l.perf_dockerTitle,
                    description: l.perf_dockerDescription,
                  )
                else ...[
                  _buildLiveSection(l, theme),
                  const SizedBox(height: 18),
                  _buildRecordingsSection(l, theme),
                  const SizedBox(height: 18),
                  _buildAnalysisSection(l, theme),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    AppLocalizations l,
    ThemeData theme,
    bool livePillVisible,
  ) {
    final probe = _probe;
    final accent = theme.colorScheme.primary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: accent.withValues(alpha: 0.28)),
          ),
          child: Icon(Icons.monitor_heart_outlined, color: accent, size: 25),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    l.perf_title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  _TintBadge(
                    label: l.perf_experimental,
                    color: theme.colorScheme.tertiary,
                    icon: Icons.science_outlined,
                  ),
                  if (livePillVisible) _LiveBadge(label: l.perf_liveRefresh),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                probe == null
                    ? l.settings_labsPerformanceDescription
                    : l.perf_runtimeInfo(probe.jdkVersion, probe.pid),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLiveSection(AppLocalizations l, ThemeData theme) {
    if (!_liveReady) {
      return _NoticePanel(
        icon: Icons.hourglass_empty_rounded,
        accent: theme.colorScheme.secondary,
        title: l.perf_waitingTitle,
        description: l.perf_waitingDescription,
      );
    }
    if (_probing) {
      return _PerfPanel(
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Text(l.perf_probing),
          ],
        ),
      );
    }
    if (_statusError != null) {
      return _ErrorPanel(
        title: l.perf_errorTitle,
        message: performanceMonitorErrorText(l, _statusError!),
        retryLabel: l.common_retry,
        onRetry: _connectLive,
      );
    }
    final probe = _probe;
    if (probe == null) {
      // 理论上不会出现，保留兜底避免空白页。
      return _NoticePanel(
        icon: Icons.hourglass_empty_rounded,
        accent: theme.colorScheme.secondary,
        title: l.perf_waitingTitle,
        description: l.perf_waitingDescription,
      );
    }
    if (!probe.supported) {
      return _ErrorPanel(
        title: l.perf_unsupportedJdkTitle,
        message: l.perf_unsupportedJdkDescription(probe.jdkVersion),
        retryLabel: l.common_refresh,
        onRetry: _connectLive,
        icon: Icons.info_outline,
        isError: false,
      );
    }
    final snapshot = _latest;
    if (snapshot == null) {
      return _PerfPanel(
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Text(l.perf_probing),
          ],
        ),
      );
    }
    return _PerfPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            icon: Icons.insights_outlined,
            title: l.perf_liveTitle,
            subtitle: l.perf_liveDescription(probe.pid),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cards = _metricCards(l, theme, snapshot);
              final width = constraints.maxWidth;
              final columns = width >= 900
                  ? math.min(cards.length, cards.length >= 5 ? 5 : 4)
                  : width >= 560
                  ? 2
                  : 1;
              final cardWidth =
                  (width - (columns - 1) * 12) / math.max(1, columns);
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final card in cards)
                    SizedBox(width: cardWidth, child: card),
                ],
              );
            },
          ),
          if (snapshot.warning != null) ...[
            const SizedBox(height: 12),
            _InlineWarning(text: snapshot.warning!),
          ],
        ],
      ),
    );
  }

  List<Widget> _metricCards(
    AppLocalizations l,
    ThemeData theme,
    PerformanceSnapshot snapshot,
  ) {
    final scheme = theme.colorScheme;
    final cpu = snapshot.cpuPercent;
    final cards = <Widget>[
      _MetricCard(
        icon: Icons.speed_outlined,
        accent: scheme.primary,
        title: l.perf_metricCpu,
        value: cpu == null
            ? l.perf_metricCpuWarming
            : '${cpu.toStringAsFixed(1)}%',
        footnote: l.perf_metricCpuHint,
        sparkline: _cpuHistory.isEmpty
            ? null
            : List<double>.unmodifiable(_cpuHistory),
      ),
    ];
    final heapUsed = snapshot.heapUsedBytes;
    final heapCommitted = snapshot.heapCommittedBytes;
    cards.add(
      _MetricCard(
        icon: Icons.memory_outlined,
        accent: Colors.tealAccent.shade400,
        title: l.perf_metricHeap,
        value: heapUsed == null ? '—' : formatPerfBytes(heapUsed),
        detail: heapCommitted == null
            ? null
            : l.perf_metricHeapDetail(formatPerfBytes(heapCommitted)),
        footnote: l.perf_metricHeapHint,
        sparkline: _heapHistory.isEmpty
            ? null
            : List<double>.unmodifiable(_heapHistory),
      ),
    );
    cards.add(
      _MetricCard(
        icon: Icons.data_usage_outlined,
        accent: Colors.lightBlueAccent.shade200,
        title: l.perf_metricRss,
        value: formatPerfBytes(snapshot.rssBytes),
        footnote: l.perf_metricRssHint,
      ),
    );
    cards.add(
      _MetricCard(
        icon: Icons.cleaning_services_outlined,
        accent: Colors.amberAccent.shade200,
        title: l.perf_metricGc,
        value: formatPerfMilliseconds(snapshot.gcTimeMs ?? 0),
        detail: snapshot.gcCount == null
            ? null
            : l.perf_metricGcSubtitle(snapshot.gcCount!),
        footnote: l.perf_metricGcHint,
      ),
    );
    if (snapshot.threadCount != null) {
      cards.add(
        _MetricCard(
          icon: Icons.account_tree_outlined,
          accent: Colors.purpleAccent.shade100,
          title: l.perf_metricThreads,
          value: '${snapshot.threadCount}',
          footnote: l.perf_metricThreadsHint,
        ),
      );
    }
    return cards;
  }

  Widget _buildRecordingsSection(AppLocalizations l, ThemeData theme) {
    final probe = _probe;
    final canRecord =
        _liveReady &&
        probe != null &&
        probe.supported &&
        _statusError == null &&
        !_probing;
    final visibleRecordings = _recordings
        .where((item) => item.fileName != _active?.fileName)
        .toList(growable: false);
    final active = _active;
    final scheme = theme.colorScheme;

    return _PerfPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            icon: Icons.fiber_manual_record_outlined,
            title: l.perf_recordTitle,
            subtitle: l.perf_recordDescription,
          ),
          if (canRecord || active != null || _finishingRecording) ...[
            const SizedBox(height: 14),
            if (active != null)
              _ActiveRecordingBar(
                fileName: active.fileName,
                statusText: _finishingRecording
                    ? l.perf_recordStopping
                    : l.perf_recordActive(
                        _formatCountdown(
                          (((active.startedAtMs +
                                              active.durationSeconds * 1000) -
                                          TimeService.instance.nowUnixMs())
                                      .ceil() /
                                  1000)
                              .round(),
                        ),
                      ),
                actionLabel: l.perf_recordStopAnalyze,
                onAction: _finishingRecording ? null : _stopAndAnalyze,
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 154,
                    child: DropdownButtonFormField<int>(
                      key: ValueKey<int>(_selectedDuration),
                      initialValue: _selectedDuration,
                      decoration: InputDecoration(
                        labelText: l.perf_recordDuration,
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      items: [
                        for (final seconds in _recordingDurations)
                          DropdownMenuItem<int>(
                            value: seconds,
                            child: Text(l.perf_durationSeconds(seconds)),
                          ),
                      ],
                      onChanged: _startingRecording || _finishingRecording
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _selectedDuration = value);
                              }
                            },
                    ),
                  ),
                  AppleButton(
                    onPressed:
                        _startingRecording || _finishingRecording || !canRecord
                        ? null
                        : _startRecording,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_startingRecording)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          const Icon(Icons.fiber_manual_record, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          _startingRecording
                              ? l.perf_recordStarting
                              : l.perf_recordStart,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
          const SizedBox(height: 20),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.perf_recordingsTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _loadingRecordings
                          ? l.common_loading
                          : l.perf_recordingsCount(visibleRecordings.length),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l.common_refresh,
                icon: const Icon(Icons.refresh, size: 20),
                onPressed: _refreshRecordings,
              ),
              if (visibleRecordings.isNotEmpty)
                TextButton.icon(
                  onPressed: _openRecordingsDirectory,
                  icon: const Icon(Icons.folder_open_outlined, size: 18),
                  label: Text(l.perf_recordingsOpenDirectory),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loadingRecordings)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: LinearProgressIndicator(minHeight: 2),
            )
          else if (_recordingsError != null)
            _InlineWarning(
              text: performanceMonitorErrorText(l, _recordingsError!),
            )
          else if (visibleRecordings.isEmpty)
            _RecordingsEmpty(text: l.perf_recordingsEmpty)
          else
            for (final recording in visibleRecordings)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _RecordingTile(
                  recording: recording,
                  analyzing: _analyzing && _analyzingFile == recording.fileName,
                  selected:
                      _analysis?.fileName == recording.fileName &&
                      _analysisError == null,
                  actionsEnabled: !_analyzing && !_finishingRecording,
                  onAnalyze: () => _analyzeFile(recording.fileName),
                  onOpenInJmc: () => _openInJmc(recording),
                  onDelete: () => _deleteRecording(recording),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildAnalysisSection(AppLocalizations l, ThemeData theme) {
    final scheme = theme.colorScheme;
    if (_analyzing) {
      return _PerfPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeading(
              icon: Icons.query_stats_outlined,
              title: l.perf_analysisTitle,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _analyzingFile == null
                        ? l.perf_analysisAnalyzing
                        : '${l.perf_analysisAnalyzing} ${_analyzingFile!}',
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }
    if (_analysisError != null) {
      return _PerfPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeading(
              icon: Icons.query_stats_outlined,
              title: l.perf_analysisTitle,
            ),
            const SizedBox(height: 14),
            _InlineError(
              message: performanceMonitorErrorText(l, _analysisError!),
              retryLabel: l.common_retry,
              onRetry: _lastAnalysisRequest == null
                  ? null
                  : () => _analyzeFile(_lastAnalysisRequest!),
            ),
          ],
        ),
      );
    }
    final analysis = _analysis;
    if (analysis == null) {
      return _PerfPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PanelHeading(
              icon: Icons.query_stats_outlined,
              title: l.perf_analysisTitle,
            ),
            const SizedBox(height: 12),
            _RecordingsEmpty(text: l.perf_analysisEmpty),
          ],
        ),
      );
    }
    final chips = <Widget>[
      _SummaryChip(
        icon: Icons.speed_outlined,
        label: l.perf_analysisCpuSamples(analysis.cpuSampleCount),
      ),
      _SummaryChip(
        icon: Icons.cleaning_services_outlined,
        label: l.perf_analysisGcSummary(
          analysis.gcCount,
          formatPerfMilliseconds(analysis.gcPauseMs),
        ),
      ),
      _SummaryChip(
        icon: Icons.data_usage_outlined,
        label: l.perf_analysisAllocationTotal(
          formatPerfBytes(analysis.allocationTotalBytes),
        ),
      ),
    ];
    if (analysis.jvmCpuPercent != null) {
      chips.add(
        _SummaryChip(
          icon: Icons.developer_board_outlined,
          label: l.perf_analysisJvmCpu(
            analysis.jvmCpuPercent!.toStringAsFixed(1),
          ),
        ),
      );
    }
    if (analysis.rssPeakBytes != null) {
      chips.add(
        _SummaryChip(
          icon: Icons.memory_outlined,
          label: l.perf_analysisRssPeak(
            formatPerfBytes(analysis.rssPeakBytes!),
          ),
        ),
      );
    }
    if (analysis.threadsPeak != null) {
      chips.add(
        _SummaryChip(
          icon: Icons.account_tree_outlined,
          label: l.perf_analysisThreadsPeak(analysis.threadsPeak!),
        ),
      );
    }
    if (analysis.monitorEnterCount > 0) {
      chips.add(
        _SummaryChip(
          icon: Icons.lock_outline,
          label: l.perf_analysisMonitorEnter(
            analysis.monitorEnterCount,
            formatPerfMilliseconds(analysis.monitorEnterMs),
          ),
        ),
      );
    }
    if (analysis.threadParkCount > 0) {
      chips.add(
        _SummaryChip(
          icon: Icons.pause_circle_outline,
          label: l.perf_analysisThreadPark(
            analysis.threadParkCount,
            formatPerfMilliseconds(analysis.threadParkMs),
          ),
        ),
      );
    }

    return _PerfPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PanelHeading(
            icon: Icons.query_stats_outlined,
            title: l.perf_analysisTitle,
            subtitle: analysis.fileName,
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: chips),
          if (analysis.topCpuThreads.isNotEmpty ||
              analysis.topAllocationThreads.isNotEmpty) ...[
            const SizedBox(height: 22),
            _SubHeading(
              title: l.perf_threadHotspotsTitle,
              subtitle: l.perf_threadHotspotsHint,
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final cpuThreads = _AnalysisColumn(
                  title: l.perf_cpuThreadsTitle,
                  child: Column(
                    children: [
                      for (final item in analysis.topCpuThreads)
                        _ThreadHotspotRow(
                          name: item.name,
                          percent: item.percent,
                          metric: l.perf_analysisSamples(item.samples),
                          color: scheme.primary,
                        ),
                    ],
                  ),
                );
                final allocationThreads = _AnalysisColumn(
                  title: l.perf_allocationThreadsTitle,
                  child: Column(
                    children: [
                      for (final item in analysis.topAllocationThreads)
                        _ThreadHotspotRow(
                          name: item.name,
                          percent: item.percent,
                          metric: formatPerfBytes(item.bytes),
                          color: Colors.tealAccent.shade400,
                        ),
                    ],
                  ),
                );
                if (analysis.topCpuThreads.isEmpty) return allocationThreads;
                if (analysis.topAllocationThreads.isEmpty) return cpuThreads;
                if (constraints.maxWidth >= 760) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cpuThreads),
                      const SizedBox(width: 24),
                      Expanded(child: allocationThreads),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cpuThreads,
                    const SizedBox(height: 18),
                    allocationThreads,
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 22),
          _SubHeading(
            title: l.perf_hotMethodsTitle,
            subtitle: l.perf_hotMethodsHint,
          ),
          const SizedBox(height: 10),
          if (analysis.topMethods.isEmpty)
            _RecordingsEmpty(text: l.perf_analysisNoCpuSamples)
          else
            for (var i = 0; i < analysis.topMethods.length; i++)
              _HotMethodRow(
                rank: i + 1,
                method: analysis.topMethods[i],
                samplesLabel: l.perf_analysisSamples(
                  analysis.topMethods[i].samples,
                ),
              ),
          const SizedBox(height: 22),
          if (analysis.allocationTotalBytes == 0 &&
              analysis.topClasses.isEmpty &&
              analysis.topSites.isEmpty)
            _RecordingsEmpty(text: l.perf_analysisNoAllocations)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final classes = _AnalysisColumn(
                  title: l.perf_allocationClassesTitle,
                  child: Column(
                    children: [
                      for (final item in analysis.topClasses)
                        _AllocationClassRow(item: item),
                    ],
                  ),
                );
                final sites = _AnalysisColumn(
                  title: l.perf_allocationSitesTitle,
                  child: Column(
                    children: [
                      for (final item in analysis.topSites)
                        _AllocationSiteRow(item: item),
                    ],
                  ),
                );
                if (constraints.maxWidth >= 760) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: classes),
                      const SizedBox(width: 24),
                      Expanded(child: sites),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [classes, const SizedBox(height: 18), sites],
                );
              },
            ),
          const SizedBox(height: 12),
          Text(
            l.perf_analysisGeneratedByJfr,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PerfPanel extends StatelessWidget {
  const _PerfPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.32),
        ),
      ),
      child: child,
    );
  }
}

class _PanelHeading extends StatelessWidget {
  const _PanelHeading({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 20, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 3),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SubHeading extends StatelessWidget {
  const _SubHeading({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _TintBadge extends StatelessWidget {
  const _TintBadge({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: Color(0xFF67D98B),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _NoticePanel extends StatelessWidget {
  const _NoticePanel({
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _PerfPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.title,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
    this.icon = Icons.error_outline,
    this.isError = true,
  });

  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;
  final IconData icon;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = isError
        ? theme.colorScheme.error
        : theme.colorScheme.tertiary;
    return _PerfPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    SelectableText(
                      message,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(retryLabel),
          ),
        ],
      ),
    );
  }
}

class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: Colors.amber,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              text,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({
    required this.message,
    required this.retryLabel,
    this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            message,
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 17),
              label: Text(retryLabel),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecordingsEmpty extends StatelessWidget {
  const _RecordingsEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.25,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.45,
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.value,
    required this.footnote,
    this.detail,
    this.sparkline,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String value;
  final String? detail;
  final String footnote;
  final List<double>? sparkline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final secondary = theme.colorScheme.onSurfaceVariant;
    return Container(
      height: 168,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: accent.withValues(alpha: 0.17)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: accent),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: secondary,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 2),
            Text(
              detail!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: secondary),
            ),
          ],
          const SizedBox(height: 4),
          if (sparkline != null && sparkline!.isNotEmpty)
            SizedBox(
              height: 26,
              width: double.infinity,
              child: CustomPaint(
                painter: _SparklinePainter(
                  values: sparkline!,
                  color: accent,
                  maxValue: 100,
                ),
              ),
            ),
          const Spacer(),
          Text(
            footnote,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: secondary),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  const _SparklinePainter({
    required this.values,
    required this.color,
    required this.maxValue,
  });

  final List<double> values;
  final Color color;
  final double maxValue;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;
    final maxValueResolved = math.max(
      maxValue,
      values.fold<double>(0, math.max),
    );
    final points = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? size.width / 2
          : size.width * i / (values.length - 1);
      final normalized = (values[i] / maxValueResolved).clamp(0.0, 1.0);
      final y = size.height - 2 - normalized * (size.height - 4);
      points.add(Offset(x, y));
    }
    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        2.5,
        Paint()..color = color.withValues(alpha: 0.9),
      );
      return;
    }
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final previous = points[i - 1];
      final current = points[i];
      final controlX = (previous.dx + current.dx) / 2;
      line.cubicTo(
        controlX,
        previous.dy,
        controlX,
        current.dy,
        current.dx,
        current.dy,
      );
    }
    final fill = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.25),
            color.withValues(alpha: 0.01),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}

class _ActiveRecordingBar extends StatelessWidget {
  const _ActiveRecordingBar({
    required this.fileName,
    required this.statusText,
    required this.actionLabel,
    required this.onAction,
  });

  final String fileName;
  final String statusText;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final info = Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.error.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.fiber_manual_record,
                  color: scheme.error,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusText,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final button = OutlinedButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: Text(actionLabel),
          );
          if (constraints.maxWidth < 540) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: button),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 12),
              button,
            ],
          );
        },
      ),
    );
  }
}

class _RecordingTile extends StatelessWidget {
  const _RecordingTile({
    required this.recording,
    required this.analyzing,
    required this.selected,
    required this.actionsEnabled,
    required this.onAnalyze,
    required this.onOpenInJmc,
    required this.onDelete,
  });

  final PerformanceRecording recording;
  final bool analyzing;
  final bool selected;
  final bool actionsEnabled;
  final VoidCallback onAnalyze;
  final VoidCallback onOpenInJmc;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final info = Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: selected ? 0.2 : 0.09),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            Icons.insert_chart_outlined_rounded,
            size: 19,
            color: scheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                recording.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_recordingTime(recording.modifiedMs)} · ${formatPerfBytes(recording.sizeBytes)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (analyzing)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 6),
                Text(
                  l.perf_recordingAnalyzing,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          )
        else
          TextButton(
            onPressed: actionsEnabled ? onAnalyze : null,
            child: Text(l.perf_recordingAnalyze),
          ),
        IconButton(
          tooltip: l.perf_recordingOpenJmc,
          visualDensity: VisualDensity.compact,
          onPressed: actionsEnabled ? onOpenInJmc : null,
          icon: const Icon(Icons.open_in_new, size: 18),
        ),
        IconButton(
          tooltip: l.perf_recordingDeleteTooltip,
          visualDensity: VisualDensity.compact,
          onPressed: actionsEnabled ? onDelete : null,
          icon: const Icon(Icons.delete_outline, size: 19),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: selected
            ? scheme.primary.withValues(alpha: 0.08)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? scheme.primary.withValues(alpha: 0.28)
              : scheme.outlineVariant.withValues(alpha: 0.2),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: 4),
                Align(alignment: Alignment.centerRight, child: actions),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 8),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.38,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(label, style: theme.textTheme.labelMedium),
        ],
      ),
    );
  }
}

class _HotMethodRow extends StatelessWidget {
  const _HotMethodRow({
    required this.rank,
    required this.method,
    required this.samplesLabel,
  });

  final int rank;
  final HotMethod method;
  final String samplesLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final location = method.lineNumber == null
        ? method.className
        : '${method.className}:${method.lineNumber}';
    final percent = method.percent.clamp(0.0, 100.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$rank',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_shortClassName(method.className)}.${method.methodName}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$location · $samplesLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${method.percent.toStringAsFixed(1)}%',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Padding(
            padding: const EdgeInsets.only(left: 36),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: percent / 100,
                minHeight: 4,
                backgroundColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnalysisColumn extends StatelessWidget {
  const _AnalysisColumn({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

class _ThreadHotspotRow extends StatelessWidget {
  const _ThreadHotspotRow({
    required this.name,
    required this.percent,
    required this.metric,
    required this.color,
  });

  final String name;
  final double percent;
  final String metric;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final clamped = percent.clamp(0.0, 100.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${percent.toStringAsFixed(1)}% · $metric',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: clamped / 100,
              minHeight: 4,
              color: color,
              backgroundColor: scheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllocationClassRow extends StatelessWidget {
  const _AllocationClassRow({required this.item});

  final AllocationClass item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final percent = item.percent.clamp(0.0, 100.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _shortClassName(item.className),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatPerfBytes(item.bytes)} · ${item.percent.toStringAsFixed(1)}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: percent / 100,
              minHeight: 4,
              color: Colors.tealAccent.shade400,
              backgroundColor: scheme.surfaceContainerHighest.withValues(
                alpha: 0.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AllocationSiteRow extends StatelessWidget {
  const _AllocationSiteRow({required this.item});

  final AllocationSite item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final line = item.lineNumber == null ? '' : ':${item.lineNumber}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_shortClassName(item.classMethod)}.${item.methodName}$line',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_shortClassName(item.className)} · ${formatPerfBytes(item.bytes)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${item.percent.toStringAsFixed(1)}%',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
