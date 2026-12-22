// 诊断工具箱的内容视图：线程转储、堆直方图、VM 运行状态、JVM 性能计数器。
//
// 只负责呈现，数据采集与加载状态由性能页的 `_DiagnosticsSection` 管理。
// 样式沿用应用原有 Material 主题语言，不引入额外视觉体系。

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/font_settings.dart';
import '../services/performance_monitor/performance_monitor_models.dart';

String _fmtBytes(int bytes) {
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

String _fmtMs(double milliseconds) {
  if (!milliseconds.isFinite || milliseconds < 0) return '—';
  if (milliseconds < 1000) return '${milliseconds.toStringAsFixed(0)} ms';
  final seconds = milliseconds / 1000;
  if (seconds < 60) return '${seconds.toStringAsFixed(2)} s';
  final minutes = seconds ~/ 60;
  final remain = seconds - minutes * 60;
  return '$minutes min ${remain.toStringAsFixed(1)} s';
}

String _formatUptime(int milliseconds) {
  final totalSeconds = milliseconds ~/ 1000;
  final days = totalSeconds ~/ 86400;
  final hours = (totalSeconds % 86400) ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (days > 0) return '$days d $hours h $minutes min';
  if (hours > 0) return '$hours h $minutes min $seconds s';
  if (minutes > 0) return '$minutes min $seconds s';
  return '$seconds s';
}

String _monoFamily() => FontSettings.instance.effectiveTerminalFamily;

// ===== 通用小组件 =====

class _StatChip extends StatelessWidget {
  const _StatChip({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.32),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _MonoBlock extends StatelessWidget {
  const _MonoBlock(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.22),
        ),
      ),
      child: SelectableText(
        text,
        style: TextStyle(
          fontFamily: _monoFamily(),
          fontSize: 12,
          height: 1.45,
          color: scheme.onSurface,
        ),
      ),
    );
    return content;
  }
}

// ===== 线程转储 =====

class ThreadDumpContent extends StatelessWidget {
  const ThreadDumpContent({super.key, required this.result});

  final ThreadDumpResult result;

  String _stateLabel(AppLocalizations l, String state) {
    return switch (state) {
      'RUNNABLE' => l.perf_diagThreadStateRunnable,
      'BLOCKED' => l.perf_diagThreadStateBlocked,
      'WAITING' => l.perf_diagThreadStateWaiting,
      'TIMED_WAITING' => l.perf_diagThreadStateTimedWaiting,
      _ =>
        state == 'UNKNOWN'
            ? l.perf_diagThreadStateOther
            : '$state · ${l.perf_diagThreadStateOther}',
    };
  }

  Color _stateColor(ColorScheme scheme, String state) {
    return switch (state) {
      'RUNNABLE' => scheme.primary,
      'BLOCKED' => scheme.error,
      'WAITING' || 'TIMED_WAITING' => scheme.tertiary,
      _ => scheme.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = _monoFamily();
    final deadlockNames = result.deadlockThreads.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatChip(
              icon: Icons.account_tree_outlined,
              label: l.perf_diagThreadsSummary(result.totalThreads),
            ),
            _StatChip(
              icon: Icons.play_circle_outline,
              label: '${l.perf_diagThreadStateRunnable} ${result.runnable}',
              color: scheme.primary,
            ),
            _StatChip(
              icon: Icons.block,
              label: '${l.perf_diagThreadStateBlocked} ${result.blocked}',
              color: result.blocked > 0
                  ? scheme.error
                  : scheme.onSurfaceVariant,
            ),
            _StatChip(
              icon: Icons.pause_circle_outline,
              label: '${l.perf_diagThreadStateWaiting} ${result.waiting}',
              color: scheme.tertiary,
            ),
            _StatChip(
              icon: Icons.timer_outlined,
              label:
                  '${l.perf_diagThreadStateTimedWaiting} ${result.timedWaiting}',
              color: scheme.tertiary,
            ),
            if (result.other > 0)
              _StatChip(
                icon: Icons.more_horiz,
                label: '${l.perf_diagThreadStateOther} ${result.other}',
                color: scheme.onSurfaceVariant,
              ),
            _StatChip(
              icon: result.deadlocks > 0
                  ? Icons.warning_amber_rounded
                  : Icons.verified_outlined,
              label: result.deadlocks > 0
                  ? l.perf_diagThreadsDeadlock(result.deadlocks)
                  : l.perf_diagThreadsNoDeadlock,
              color: result.deadlocks > 0 ? scheme.error : scheme.primary,
            ),
          ],
        ),
        if (result.deadlocks > 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.error.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.error.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 19,
                  color: scheme.error,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.perf_diagThreadsDeadlock(result.deadlocks),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: scheme.error,
                        ),
                      ),
                      if (result.deadlockThreads.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          result.deadlockThreads.join('  ·  '),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        for (final thread in result.threads)
          _ThreadTile(
            thread: thread,
            stateLabel: _stateLabel(l, thread.state),
            stateColor: _stateColor(scheme, thread.state),
            mono: mono,
            locked: deadlockNames.contains(thread.name),
          ),
      ],
    );
  }
}

class _ThreadTile extends StatelessWidget {
  const _ThreadTile({
    required this.thread,
    required this.stateLabel,
    required this.stateColor,
    required this.mono,
    required this.locked,
  });

  final ThreadDumpThread thread;
  final String stateLabel;
  final Color stateColor;
  final String mono;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meta = <String>[
      if (thread.daemon) l.perf_diagThreadDaemon,
      if (thread.priority != null) l.perf_diagThreadPriority(thread.priority!),
      l.perf_diagThreadFrames(thread.frames.length),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Color.alphaBlend(
          scheme.surfaceContainerLow.withValues(alpha: 0.6),
          scheme.surface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: locked
                ? scheme.error.withValues(alpha: 0.35)
                : scheme.outlineVariant.withValues(alpha: 0.28),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: locked,
            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    thread.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: locked ? scheme.error : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: stateColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: stateColor.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Text(
                    stateLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: stateColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  meta.join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (thread.topFrame != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    thread.topFrame!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFamily: mono,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
            children: [
              if (thread.frames.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.perf_diagThreadStateOther,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.2,
                    ),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final frame in thread.frames)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1.5),
                          child: Text(
                            frame,
                            style: TextStyle(
                              fontFamily: mono,
                              fontSize: 11.5,
                              height: 1.4,
                              color: frame.startsWith('- ')
                                  ? scheme.tertiary
                                  : frame == '...'
                                  ? scheme.onSurfaceVariant
                                  : scheme.onSurface,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (thread.locks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.perf_diagThreadLocks,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.2,
                    ),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final lock in thread.locks)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1.5),
                          child: Text(
                            lock,
                            style: TextStyle(
                              fontFamily: mono,
                              fontSize: 11.5,
                              height: 1.4,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ===== 堆直方图 =====

class HeapHistogramContent extends StatelessWidget {
  const HeapHistogramContent({
    super.key,
    required this.result,
    required this.onInspectClass,
  });

  final HeapHistogramResult result;
  final ValueChanged<HeapHistogramEntry> onInspectClass;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = _monoFamily();
    final totalBytes = result.totalBytes > 0 ? result.totalBytes : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatChip(
              icon: Icons.inventory_2_outlined,
              label: l.perf_diagHistogramSummary(
                result.classCount,
                result.totalInstances,
              ),
            ),
            _StatChip(
              icon: Icons.memory_outlined,
              label: l.perf_diagHistogramBytes(_fmtBytes(result.totalBytes)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l.perf_diagHistogramHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        for (final entry in result.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '${entry.rank}',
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.className,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontFamily: mono,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_fmtBytes(entry.bytes)} · ×${entry.instances}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (!entry.className.startsWith('['))
                            IconButton(
                              tooltip: l.perf_diagBytecodeInspect,
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              onPressed: () => onInspectClass(entry),
                              icon: const Icon(Icons.code_rounded, size: 17),
                              color: scheme.primary,
                            ),
                        ],
                      ),
                      if (entry.module != null) ...[
                        const SizedBox(height: 1),
                        Text(
                          entry.module!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFamily: mono,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (entry.bytes / totalBytes).clamp(0.0, 1.0),
                          minHeight: 4,
                          color: scheme.primary,
                          backgroundColor: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (result.truncated)
          Text(
            l.perf_diagHistogramTruncated(result.entries.length),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

// ===== VM 运行状态 =====

class VmDiagnosticsContent extends StatelessWidget {
  const VmDiagnosticsContent({super.key, required this.vm, this.memoryActions});

  final VmDiagnostics vm;

  /// 内存拆解卡片底部的操作区（保存快照 / 以 NMT 重启），由诊断区注入。
  final Widget? memoryActions;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = _monoFamily();
    final chips = <Widget>[
      if (vm.uptimeMs != null)
        _StatChip(
          icon: Icons.timer_outlined,
          label: '${l.perf_diagVmUptime} ${_formatUptime(vm.uptimeMs!)}',
        ),
      if (vm.heapUsedBytes != null && vm.heapTotalBytes != null)
        _StatChip(
          icon: Icons.storage_outlined,
          label: l.perf_diagVmHeapUsed(
            _fmtBytes(vm.heapUsedBytes!),
            _fmtBytes(vm.heapTotalBytes!),
          ),
        ),
      if (vm.classesLoaded != null)
        _StatChip(
          icon: Icons.category_outlined,
          label: l.perf_diagVmClassesSummary(
            vm.classesLoaded!,
            vm.classesUnloaded ?? 0,
          ),
        ),
      if (vm.compilerCompiled != null)
        _StatChip(
          icon: Icons.build_circle_outlined,
          label: l.perf_diagVmCompilerSummary(
            vm.compilerCompiled!,
            vm.compilerFailed ?? 0,
            vm.compilerInvalid ?? 0,
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chips.isNotEmpty) ...[
          Wrap(spacing: 8, runSpacing: 8, children: chips),
          const SizedBox(height: 14),
        ],
        if (vm.version != null) ...[
          _SectionCard(
            title: l.perf_diagVmVersion,
            icon: Icons.info_outline,
            child: SelectableText(
              vm.version!,
              style: TextStyle(
                fontFamily: mono,
                fontSize: 12.5,
                height: 1.5,
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.commandLine != null) ...[
          _SectionCard(
            title: l.perf_diagVmCommand,
            icon: Icons.terminal_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (vm.commandLine!.javaCommand != null)
                  _VmKeyValue(
                    label: 'java_command',
                    value: vm.commandLine!.javaCommand!,
                    mono: mono,
                  ),
                if (vm.commandLine!.jvmArgs != null)
                  _VmKeyValue(
                    label: 'jvm_args',
                    value: vm.commandLine!.jvmArgs!,
                    mono: mono,
                  ),
                if (vm.commandLine!.javaClassPath != null)
                  _VmKeyValue(
                    label: 'java.class.path',
                    value: vm.commandLine!.javaClassPath!,
                    mono: mono,
                  ),
                if (vm.commandLine!.launcherType != null)
                  _VmKeyValue(
                    label: 'launcher',
                    value: vm.commandLine!.launcherType!,
                    mono: mono,
                  ),
                if (vm.commandLine!.javaCommand == null &&
                    vm.commandLine!.jvmArgs == null)
                  _MonoBlock(vm.commandLine!.raw),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.flags.isNotEmpty) ...[
          _SectionCard(
            title: l.perf_diagVmFlags,
            icon: Icons.tune_outlined,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final flag in vm.flags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.3,
                      ),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      flag,
                      style: TextStyle(
                        fontFamily: mono,
                        fontSize: 11.5,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.heapInfo != null) ...[
          _SectionCard(
            title: l.perf_diagVmHeap,
            icon: Icons.layers_outlined,
            child: _MonoBlock(vm.heapInfo!),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.classesLoaded != null) ...[
          _SectionCard(
            title: l.perf_diagVmClasses,
            icon: Icons.category_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.perf_diagVmClassesSummary(
                    vm.classesLoaded!,
                    vm.classesUnloaded ?? 0,
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (vm.classBytesLoaded != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    l.perf_diagVmClassBytes(
                      _fmtBytes(vm.classBytesLoaded!),
                      _fmtMs(vm.classLoadTimeMs ?? 0),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.compilerCompiled != null) ...[
          _SectionCard(
            title: l.perf_diagVmCompiler,
            icon: Icons.build_circle_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.perf_diagVmCompilerSummary(
                    vm.compilerCompiled!,
                    vm.compilerFailed ?? 0,
                    vm.compilerInvalid ?? 0,
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (vm.compilerTimeMs != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    l.perf_diagVmCompilerTime(_fmtMs(vm.compilerTimeMs!)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
                if (vm.compilerFailedMethod != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    l.perf_diagVmCompilerFailedMethod(vm.compilerFailedMethod!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontFamily: mono,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.codeCache != null) ...[
          _SectionCard(
            title: l.perf_diagVmCodeCache,
            icon: Icons.memory_outlined,
            child: _MonoBlock(vm.codeCache!),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.classloaderStats != null) ...[
          _SectionCard(
            title: l.perf_diagVmClassloaders,
            icon: Icons.widgets_outlined,
            child: _MonoBlock(vm.classloaderStats!),
          ),
          const SizedBox(height: 12),
        ],
        if (vm.memory != null)
          _NativeMemoryCard(memory: vm.memory!, actions: memoryActions),
        const SizedBox(height: 12),
        if (vm.systemProperties.isNotEmpty) _VmSystemProperties(vm: vm),
        if (vm.warnings.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.amber.withValues(alpha: 0.24)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final warning in vm.warnings)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            warning,
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _VmKeyValue extends StatelessWidget {
  const _VmKeyValue({
    required this.label,
    required this.value,
    required this.mono,
  });

  final String label;
  final String value;
  final String mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFamily: mono,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: TextStyle(
              fontFamily: mono,
              fontSize: 12,
              height: 1.4,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _VmSystemProperties extends StatelessWidget {
  const _VmSystemProperties({required this.vm});

  final VmDiagnostics vm;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = _monoFamily();
    return Material(
      color: Color.alphaBlend(
        scheme.surfaceContainerLow.withValues(alpha: 0.72),
        scheme.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          title: Row(
            children: [
              Icon(
                Icons.settings_suggest_outlined,
                size: 17,
                color: scheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.perf_diagVmSystemProps,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                l.perf_diagVmPropsCount(vm.systemProperties.length),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 560;
                return Column(
                  children: [
                    for (final property in vm.systemProperties)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: stacked
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SelectableText(
                                    property.key,
                                    style: TextStyle(
                                      fontFamily: mono,
                                      fontSize: 11.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  SelectableText(
                                    property.value,
                                    style: TextStyle(
                                      fontFamily: mono,
                                      fontSize: 11.5,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 230,
                                    child: SelectableText(
                                      property.key,
                                      style: TextStyle(
                                        fontFamily: mono,
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: SelectableText(
                                      property.value,
                                      style: TextStyle(
                                        fontFamily: mono,
                                        fontSize: 11.5,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ===== 内存拆解 =====

class _SubLabel extends StatelessWidget {
  const _SubLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

double? _fraction(int? numerator, int? denominator) {
  if (numerator == null || denominator == null || denominator <= 0) return null;
  return (numerator / denominator).clamp(0.0, 1.0);
}

class _MemoryBarRow extends StatelessWidget {
  const _MemoryBarRow({
    required this.title,
    required this.detail,
    required this.mono,
    this.subtitle,
    this.fraction,
  });

  final String title;
  final String? subtitle;
  final String detail;
  final double? fraction;
  final String mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFamily: mono,
                fontSize: 11,
              ),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            detail,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (fraction != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 4,
                color: scheme.primary,
                backgroundColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.45,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NativeMemoryCard extends StatelessWidget {
  const _NativeMemoryCard({required this.memory, this.actions});

  final NativeMemoryInfo memory;
  final Widget? actions;

  String _spaceDetail(
    AppLocalizations l,
    SpaceUsage usage, {
    bool includeReserved = true,
  }) {
    final parts = <String>[
      l.perf_diagVmUsedCommitted(
        _fmtBytes(usage.usedBytes),
        _fmtBytes(usage.committedBytes),
      ),
    ];
    if (includeReserved && usage.reservedBytes != null) {
      parts.add(
        l.perf_diagVmMetaspaceReserved(_fmtBytes(usage.reservedBytes!)),
      );
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = _monoFamily();
    final os = memory.os;
    final metaspace = memory.metaspace;
    final codeCache = memory.codeCache;
    final hasRegions =
        memory.javaHeapUsedBytes != null ||
        memory.javaHeapCommittedBytes != null ||
        metaspace != null ||
        codeCache != null;

    return _SectionCard(
      title: l.perf_diagVmNativeMemory,
      icon: Icons.memory_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (os != null) ...[
            _SubLabel(text: l.perf_diagVmOsMemory),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatChip(
                  icon: Icons.storage_outlined,
                  label: '${l.perf_diagVmOsRss} ${_fmtBytes(os.rssBytes)}',
                ),
                if (os.peakRssBytes != null)
                  _StatChip(
                    icon: Icons.trending_up,
                    label:
                        '${l.perf_diagVmOsPeakRss} ${_fmtBytes(os.peakRssBytes!)}',
                  ),
                if (os.virtualBytes != null)
                  _StatChip(
                    icon: Icons.layers_outlined,
                    label:
                        '${l.perf_diagVmOsVirtual} ${_fmtBytes(os.virtualBytes!)}',
                  ),
                if (os.commitBytes != null)
                  _StatChip(
                    icon: Icons.save_outlined,
                    label:
                        '${l.perf_diagVmOsCommit} ${_fmtBytes(os.commitBytes!)}',
                  ),
                if (os.peakCommitBytes != null)
                  _StatChip(
                    icon: Icons.vertical_align_top,
                    label:
                        '${l.perf_diagVmOsPeakCommit} ${_fmtBytes(os.peakCommitBytes!)}',
                  ),
                if (os.swapBytes != null)
                  _StatChip(
                    icon: Icons.swap_horiz,
                    label: '${l.perf_diagVmOsSwap} ${_fmtBytes(os.swapBytes!)}',
                  ),
                if (os.pageFaults != null)
                  _StatChip(
                    icon: Icons.report_gmailerrorred_outlined,
                    label: '${l.perf_diagVmOsPageFaults} ${os.pageFaults}',
                  ),
              ],
            ),
            if (hasRegions ||
                memory.nmtEnabled ||
                memory.nmtCategories.isNotEmpty)
              const SizedBox(height: 14),
          ],
          if (hasRegions) ...[
            _SubLabel(text: l.perf_diagVmMemoryRegions),
            const SizedBox(height: 8),
            if (memory.javaHeapUsedBytes != null ||
                memory.javaHeapCommittedBytes != null)
              _MemoryBarRow(
                title: l.perf_diagVmJavaHeap,
                detail: l.perf_diagVmUsedCommitted(
                  _fmtBytes(memory.javaHeapUsedBytes ?? 0),
                  _fmtBytes(memory.javaHeapCommittedBytes ?? 0),
                ),
                fraction: _fraction(
                  memory.javaHeapUsedBytes,
                  memory.javaHeapCommittedBytes,
                ),
                mono: mono,
              ),
            if (metaspace != null) ...[
              _MemoryBarRow(
                title: l.perf_diagVmMetaspaceNonClass,
                subtitle:
                    (metaspace.loaders != null || metaspace.classes != null)
                    ? l.perf_diagVmMetaspaceLoaders(
                        metaspace.loaders ?? 0,
                        metaspace.classes ?? 0,
                        metaspace.sharedClasses ?? 0,
                      )
                    : null,
                detail: _spaceDetail(l, metaspace.nonClass),
                fraction: _fraction(
                  metaspace.nonClass.usedBytes,
                  metaspace.nonClass.committedBytes,
                ),
                mono: mono,
              ),
              _MemoryBarRow(
                title: l.perf_diagVmMetaspaceClass,
                detail: _spaceDetail(l, metaspace.classSpace),
                fraction: _fraction(
                  metaspace.classSpace.usedBytes,
                  metaspace.classSpace.committedBytes,
                ),
                mono: mono,
              ),
            ],
            if (codeCache != null)
              _MemoryBarRow(
                title: l.perf_diagVmCodeCache,
                subtitle: codeCache.nmethods != null
                    ? l.perf_diagVmCodeCacheDetail(
                        codeCache.nmethods ?? 0,
                        codeCache.blobs ?? 0,
                        codeCache.adapters ?? 0,
                      )
                    : null,
                detail: l.perf_diagVmUsedCapacity(
                  _fmtBytes(codeCache.usedBytes),
                  _fmtBytes(codeCache.sizeBytes),
                ),
                fraction: _fraction(codeCache.usedBytes, codeCache.sizeBytes),
                mono: mono,
              ),
            const SizedBox(height: 4),
          ],
          _SubLabel(text: l.perf_diagVmNmtCategories),
          const SizedBox(height: 8),
          if (memory.nmtEnabled) ...[
            Text(
              l.perf_diagVmNmtOn(
                _fmtBytes(memory.nmtTotalReservedBytes ?? 0),
                _fmtBytes(memory.nmtTotalCommittedBytes ?? 0),
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            for (final category in memory.nmtCategories)
              _MemoryBarRow(
                title: category.name,
                detail:
                    '${l.perf_diagVmNmtCommitted(_fmtBytes(category.committedBytes))} · '
                    '${l.perf_diagVmNmtReserved(_fmtBytes(category.reservedBytes))}',
                fraction: _fraction(
                  category.committedBytes,
                  memory.nmtTotalCommittedBytes,
                ),
                mono: mono,
              ),
          ] else
            Text(
              l.perf_diagVmNmtOff,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          if (actions != null) ...[
            const SizedBox(height: 14),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 12),
            actions!,
          ],
        ],
      ),
    );
  }
}

// ===== JDK 工具链 =====

class JdkToolchainCard extends StatelessWidget {
  const JdkToolchainCard({super.key, required this.probe});

  final PerformanceProbeInfo probe;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mono = _monoFamily();
    final rows = <(String, String?)>[
      ('java', probe.javaExecutable),
      ('jcmd', probe.jcmdPath),
      ('jfr', probe.jfrPath),
      ('jstat', probe.jstatPath),
      ('image', probe.imageName),
    ].where((row) => row.$2 != null && row.$2!.trim().isNotEmpty).toList();
    return _SectionCard(
      title: l.perf_diagVmToolchain,
      icon: Icons.handyman_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in rows)
            _VmKeyValue(label: row.$1, value: row.$2!, mono: mono),
        ],
      ),
    );
  }
}

// ===== JVM 性能计数器 =====

class PerfCountersContent extends StatefulWidget {
  const PerfCountersContent({super.key, required this.result});

  final PerfCountersResult result;

  @override
  State<PerfCountersContent> createState() => _PerfCountersContentState();
}

class _PerfCountersContentState extends State<PerfCountersContent> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static String _categoryOf(String key) {
    final parts = key.split('.');
    if (parts.length >= 2) return '${parts[0]}.${parts[1]}';
    return parts.first;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = _monoFamily();
    final query = _query.trim().toLowerCase();
    final all = widget.result.entries;
    final filtered = query.isEmpty
        ? all
        : all
              .where(
                (entry) =>
                    entry.key.toLowerCase().contains(query) ||
                    entry.value.toLowerCase().contains(query),
              )
              .toList(growable: false);

    Map<String, List<PerfCounterEntry>> groups =
        <String, List<PerfCounterEntry>>{};
    if (query.isEmpty) {
      for (final entry in filtered) {
        groups.putIfAbsent(_categoryOf(entry.key), () => []).add(entry);
      }
      final sortedKeys = groups.keys.toList()..sort();
      groups = {for (final key in sortedKeys) key: groups[key]!};
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 19),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: l.common_close,
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        ),
                  hintText: l.perf_diagCounterSearchHint,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              query.isEmpty
                  ? l.perf_diagCounterCount(widget.result.count)
                  : l.perf_diagCounterShown(
                      filtered.length,
                      widget.result.count,
                    ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l.perf_diagCounterHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              l.perf_diagCounterEmpty,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          )
        else if (query.isNotEmpty)
          _CounterGroupList(
            key: const ValueKey<String>('counter-search-results'),
            title: null,
            entries: filtered,
            mono: mono,
          )
        else
          for (final entry in groups.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CounterGroupList(
                key: ValueKey<String>('counter-group-${entry.key}'),
                title: '${entry.key} · ${entry.value.length}',
                entries: entry.value,
                mono: mono,
              ),
            ),
      ],
    );
  }
}

class _CounterGroupList extends StatelessWidget {
  const _CounterGroupList({
    super.key,
    required this.title,
    required this.entries,
    required this.mono,
  });

  final String? title;
  final List<PerfCounterEntry> entries;
  final String mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    entry.key,
                    style: TextStyle(
                      fontFamily: mono,
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 4,
                  child: Text(
                    entry.value,
                    style: TextStyle(
                      fontFamily: mono,
                      fontSize: 11.5,
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    final container = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.32),
        ),
      ),
      child: body,
    );
    if (title == null) return container;
    return Material(
      color: Color.alphaBlend(
        scheme.surfaceContainerLow.withValues(alpha: 0.72),
        scheme.surface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          title: Text(
            title!,
            style: TextStyle(
              fontFamily: mono,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
          children: [body],
        ),
      ),
    );
  }
}
