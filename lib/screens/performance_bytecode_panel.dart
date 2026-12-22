// Java 字节码查看器：类名输入、class 解析结果、方法选择与指令级反汇编。
//
// 从性能页的「诊断工具箱 → Java 字节码」或 JFR 热点方法行进入。
// 数据由 Rust `read_bytecode` 解析 class 文件生成；这里只负责展示与交互。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../services/font_settings.dart';
import '../services/performance_monitor/performance_monitor_errors.dart';
import '../services/performance_monitor/performance_monitor_models.dart';

typedef BytecodeLoader =
    Future<BytecodeResult> Function({
      required String className,
      String? methodName,
      String? descriptor,
      int? lineNumber,
    });

/// 打开字节码查看弹窗（用于热点方法 / 分配热点行）。
Future<void> showBytecodeInspectDialog(
  BuildContext context, {
  required BytecodeLoader loader,
  required String className,
  String? methodName,
  int? lineNumber,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l = AppLocalizations.of(dialogContext);
      final theme = Theme.of(dialogContext);
      final size = MediaQuery.sizeOf(dialogContext);
      return Dialog(
        insetPadding: const EdgeInsets.all(20),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 1120,
            maxHeight: size.height * 0.88,
            minWidth: 320,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.code_rounded,
                      color: theme.colorScheme.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.perf_diagBytecodeInspect,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            className,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFamily:
                                  FontSettings.instance.effectiveTerminalFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l.common_close,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                  child: BytecodeInspector(
                    loader: loader,
                    initialClassName: className,
                    initialMethodName: methodName,
                    initialLineNumber: lineNumber,
                    showClassForm: false,
                    autoLoad: true,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// 可复用的字节码检查器（输入表单 + 解析结果）。
class BytecodeInspector extends StatefulWidget {
  const BytecodeInspector({
    super.key,
    required this.loader,
    this.initialClassName,
    this.initialMethodName,
    this.initialLineNumber,
    this.showClassForm = true,
    this.autoLoad = false,
  });

  final BytecodeLoader loader;
  final String? initialClassName;
  final String? initialMethodName;
  final int? initialLineNumber;

  /// 是否展示类名 / 方法 / 行号输入表单；从热点方法进入的弹窗为 false。
  final bool showClassForm;

  /// 初始化后是否立即加载（弹窗场景为 true）。
  final bool autoLoad;

  @override
  State<BytecodeInspector> createState() => _BytecodeInspectorState();
}

class _BytecodeInspectorState extends State<BytecodeInspector> {
  late final TextEditingController _classController;
  late final TextEditingController _methodController;
  late final TextEditingController _lineController;

  bool _loading = false;
  Object? _error;
  BytecodeResult? _result;
  String? _validationError;
  String? _descriptorOverride;

  @override
  void initState() {
    super.initState();
    _classController = TextEditingController(
      text: widget.initialClassName ?? '',
    );
    _methodController = TextEditingController(
      text: widget.initialMethodName ?? '',
    );
    _lineController = TextEditingController(
      text: widget.initialLineNumber?.toString() ?? '',
    );
    if (widget.autoLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_runLoad());
      });
    }
  }

  @override
  void dispose() {
    _classController.dispose();
    _methodController.dispose();
    _lineController.dispose();
    super.dispose();
  }

  void _handleLoadPressed() {
    _descriptorOverride = null;
    unawaited(_runLoad());
  }

  Future<void> _runLoad({String? descriptorOverride}) async {
    final l = AppLocalizations.of(context);
    final className = _classController.text.trim();
    if (className.isEmpty) {
      setState(() {
        _validationError = l.perf_diagBytecodeMissingClass;
        _error = null;
      });
      return;
    }
    _descriptorOverride = descriptorOverride;
    final methodName = _methodController.text.trim();
    final lineText = _lineController.text.trim();
    final lineNumber = lineText.isEmpty ? null : int.tryParse(lineText);
    setState(() {
      _loading = true;
      _error = null;
      _validationError = null;
    });
    try {
      final result = await widget.loader(
        className: className,
        methodName: methodName.isEmpty ? null : methodName,
        descriptor: descriptorOverride,
        lineNumber: lineNumber,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _handleSelectMethod(String key) {
    final result = _result;
    if (result == null) return;
    BytecodeMethodSummary? summary;
    for (final item in result.methods) {
      if (item.key == key) {
        summary = item;
        break;
      }
    }
    if (summary == null) return;
    _methodController.text = summary.name;
    _lineController.clear();
    unawaited(_runLoad(descriptorOverride: summary.descriptor));
  }

  Future<void> _copyDisassembly(BytecodeResult result) async {
    await Clipboard.setData(ClipboardData(text: result.toDisassemblyText()));
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(l.perf_diagBytecodeCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mono = FontSettings.instance.effectiveTerminalFamily;
    final result = _result;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showClassForm)
          _buildForm(l, theme)
        else
          _buildFixedHeader(l, theme, result),
        if (_validationError != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.tertiary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: scheme.tertiary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 17, color: scheme.tertiary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _validationError!,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_loading) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l.perf_diagBytecodeLoading,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          _buildError(l, theme),
        ],
        if (result != null && !_loading) ...[
          const SizedBox(height: 16),
          _BytecodeResultView(
            result: result,
            mono: mono,
            onSelectMethod: _handleSelectMethod,
            onCopy: () => _copyDisassembly(result),
          ),
        ],
      ],
    );
  }

  Widget _buildFixedHeader(
    AppLocalizations l,
    ThemeData theme,
    BytecodeResult? result,
  ) {
    final scheme = theme.colorScheme;
    final mono = FontSettings.instance.effectiveTerminalFamily;
    final matchedByLine =
        result?.selectedMethod != null &&
        result?.requestedLineNumber != null &&
        result?.matchedBy == 'line';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.32),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.account_tree_outlined,
              size: 18,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  _classController.text.trim(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: mono,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (matchedByLine) ...[
                  const SizedBox(height: 3),
                  Text(
                    l.perf_diagBytecodeMatchLine(result!.requestedLineNumber!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(AppLocalizations l, ThemeData theme) {
    final fieldDecoration = InputDecoration(
      isDense: true,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    );
    final classField = TextField(
      controller: _classController,
      enabled: !_loading,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _handleLoadPressed(),
      decoration: fieldDecoration.copyWith(
        labelText: l.perf_diagBytecodeClassLabel,
        hintText: l.perf_diagBytecodeClassHint,
      ),
    );
    final methodField = TextField(
      controller: _methodController,
      enabled: !_loading,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _handleLoadPressed(),
      decoration: fieldDecoration.copyWith(
        labelText: l.perf_diagBytecodeMethodLabel,
      ),
    );
    final lineField = TextField(
      controller: _lineController,
      enabled: !_loading,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.search,
      onSubmitted: (_) => _handleLoadPressed(),
      decoration: fieldDecoration.copyWith(
        labelText: l.perf_diagBytecodeLineLabel,
      ),
    );
    final button = FilledButton.icon(
      onPressed: _loading ? null : _handleLoadPressed,
      icon: const Icon(Icons.memory_outlined, size: 18),
      label: Text(l.perf_diagBytecodeLoad),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              classField,
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: methodField),
                  const SizedBox(width: 10),
                  SizedBox(width: 120, child: lineField),
                ],
              ),
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: button),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 5, child: classField),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: methodField),
            const SizedBox(width: 10),
            SizedBox(width: 126, child: lineField),
            const SizedBox(width: 12),
            button,
          ],
        );
      },
    );
  }

  Widget _buildError(AppLocalizations l, ThemeData theme) {
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: scheme.error),
          const SizedBox(width: 9),
          Expanded(
            child: SelectableText(
              performanceMonitorErrorText(l, _error!),
              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _loading
                ? null
                : () => unawaited(
                    _runLoad(descriptorOverride: _descriptorOverride),
                  ),
            icon: const Icon(Icons.refresh, size: 16),
            label: Text(l.common_retry),
          ),
        ],
      ),
    );
  }
}

class _BytecodeResultView extends StatelessWidget {
  const _BytecodeResultView({
    required this.result,
    required this.mono,
    required this.onSelectMethod,
    required this.onCopy,
  });

  final BytecodeResult result;
  final String mono;
  final ValueChanged<String> onSelectMethod;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final info = result.classInfo;
    final method = result.selectedMethod;
    final selectedKey =
        method != null &&
            result.methods.any((summary) => summary.key == method.key)
        ? method.key
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SelectableText(
                    info.className,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFamily: mono,
                    ),
                  ),
                  for (final label in info.accessLabels)
                    _LabelChip(text: label),
                ],
              ),
              const SizedBox(height: 6),
              SelectableText(
                l.perf_diagBytecodeClassSummary(
                  info.className,
                  info.javaVersion,
                  info.majorVersion,
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 3),
              SelectableText(
                l.perf_diagBytecodeOrigin(info.origin),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFamily: mono,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 3),
              Wrap(
                spacing: 12,
                runSpacing: 3,
                children: [
                  if (info.superName != null)
                    Text(
                      l.perf_diagBytecodeExtends(info.superName!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (info.sourceFile != null)
                    Text(
                      l.perf_diagBytecodeSource(info.sourceFile!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  if (info.interfaces.isNotEmpty)
                    Text(
                      info.interfaces.join(', '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                l.perf_diagBytecodeFields,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              if (info.fields.isEmpty)
                Text(
                  l.perf_diagBytecodeNoFields,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final field in info.fields)
                      _FieldChip(field: field, mono: mono),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (result.methods.isEmpty)
          _InfoCard(child: Text(l.perf_diagBytecodeNoMethods))
        else ...[
          DropdownButtonFormField<String>(
            key: ValueKey<String>('bytecode-method-${selectedKey ?? 'none'}'),
            initialValue: selectedKey,
            isExpanded: true,
            hint: Text(
              l.perf_diagBytecodeMethodPicker,
              style: const TextStyle(fontSize: 12.5),
            ),
            decoration: InputDecoration(
              isDense: true,
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              labelText: l.perf_diagBytecodeMethodPicker,
            ),
            items: [
              for (final summary in result.methods)
                DropdownMenuItem<String>(
                  value: summary.key,
                  child: Text(
                    '${summary.name}${summary.descriptor}'
                    '${summary.lineStart == null ? '' : ' · L${summary.lineStart}-${summary.lineEnd}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: mono,
                      fontSize: 12.5,
                      color: summary.hasCode
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) onSelectMethod(value);
            },
          ),
          const SizedBox(height: 14),
          if (method == null)
            _InfoCard(
              child: Text(
                l.perf_diagBytecodeNoMethod,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            _buildMethod(context, l, theme, method),
        ],
      ],
    );
  }

  Widget _buildMethod(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    BytecodeMethod method,
  ) {
    final scheme = theme.colorScheme;
    final metaParts = <String>[
      ...method.accessLabels,
      if (method.maxStack > 0) 'max_stack ${method.maxStack}',
      'max_locals ${method.maxLocals}',
      '${method.codeLength} B',
      '${method.instructions.length} instr',
      if (method.stackMapFrames > 0) 'stack_map ${method.stackMapFrames}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SelectableText(
              '${method.name}${method.descriptor}',
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: mono,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (method.signature != null)
              Text(
                method.signature!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFamily: mono,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          metaParts.join(' · '),
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontFamily: mono,
            fontSize: 11.5,
          ),
        ),
        if (!method.hasCode) ...[
          const SizedBox(height: 12),
          _InfoCard(
            child: Text(
              l.perf_diagBytecodeNoCode,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: 10),
          Row(
            children: [
              if (result.requestedLineNumber != null)
                Expanded(
                  child: Text(
                    l.perf_diagBytecodeMatchLine(result.requestedLineNumber!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                const Spacer(),
              OutlinedButton.icon(
                onPressed: onCopy,
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: Text(l.perf_diagBytecodeCopy),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _InstructionTable(
            method: method,
            mono: mono,
            highlightLine: _effectiveHighlightLine(method),
          ),
          if (method.exceptionTable.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionTitle(l.perf_diagBytecodeExcTable),
            const SizedBox(height: 8),
            _InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final entry in method.exceptionTable)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(
                        '[${entry.startPc}, ${entry.endPc}) -> ${entry.handlerPc}  '
                        '${entry.catchType ?? 'any'}',
                        style: TextStyle(
                          fontFamily: mono,
                          fontSize: 12,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (method.localVariables.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionTitle(l.perf_diagBytecodeLocals),
            const SizedBox(height: 8),
            _InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final local in method.localVariables)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Text(
                        'slot ${local.index.toString().padLeft(2)}  '
                        '${local.name}:${local.descriptor}  '
                        '[${local.startPc}..${local.startPc + local.length})',
                        style: TextStyle(
                          fontFamily: mono,
                          fontSize: 12,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (method.lineNumbers.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionTitle(l.perf_diagBytecodeLines),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in method.lineNumbers)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.32,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'pc ${entry.startPc} → L${entry.lineNumber}',
                      style: TextStyle(
                        fontFamily: mono,
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  int? _effectiveHighlightLine(BytecodeMethod method) {
    final requested = result.requestedLineNumber;
    if (requested == null) return null;
    final hasLine = method.lineNumbers.any(
      (entry) => entry.lineNumber == requested,
    );
    return hasLine ? requested : null;
  }
}

class _InstructionTable extends StatelessWidget {
  const _InstructionTable({
    required this.method,
    required this.mono,
    this.highlightLine,
  });

  final BytecodeMethod method;
  final String mono;
  final int? highlightLine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _InfoCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 720;
          final headerStyle = TextStyle(
            fontFamily: mono,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
            letterSpacing: 0.6,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                child: Row(
                  children: [
                    SizedBox(
                      width: 38,
                      child: Text('LINE', style: headerStyle),
                    ),
                    SizedBox(width: 46, child: Text('PC', style: headerStyle)),
                    if (wide)
                      SizedBox(
                        width: 118,
                        child: Text('BYTES', style: headerStyle),
                      ),
                    Expanded(
                      flex: 5,
                      child: Text('INSTRUCTION', style: headerStyle),
                    ),
                    if (wide)
                      Expanded(
                        flex: 4,
                        child: Text('COMMENT', style: headerStyle),
                      ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
              for (final instruction in method.instructions)
                _InstructionRow(
                  instruction: instruction,
                  mono: mono,
                  wide: wide,
                  highlighted:
                      highlightLine != null &&
                      instruction.lineNumber == highlightLine,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _InstructionRow extends StatelessWidget {
  const _InstructionRow({
    required this.instruction,
    required this.mono,
    required this.wide,
    required this.highlighted,
  });

  final BytecodeInstruction instruction;
  final String mono;
  final bool wide;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mnemonic = instruction.mnemonic;
    final Color mnemonicColor;
    if (mnemonic.startsWith('invoke') ||
        mnemonic.startsWith('get') ||
        mnemonic.startsWith('put') ||
        mnemonic == 'new' ||
        mnemonic == 'newarray' ||
        mnemonic == 'anewarray' ||
        mnemonic == 'multianewarray' ||
        mnemonic == 'checkcast' ||
        mnemonic == 'instanceof') {
      mnemonicColor = scheme.primary;
    } else if (mnemonic.startsWith('if') ||
        mnemonic.startsWith('goto') ||
        mnemonic.startsWith('jsr') ||
        mnemonic == 'tableswitch' ||
        mnemonic == 'lookupswitch' ||
        mnemonic.startsWith('return') ||
        mnemonic.endsWith('return') ||
        mnemonic == 'athrow') {
      mnemonicColor = scheme.tertiary;
    } else {
      mnemonicColor = scheme.onSurface;
    }
    final baseStyle = TextStyle(
      fontFamily: mono,
      fontSize: 12,
      height: 1.4,
      color: scheme.onSurface,
    );
    final gutterStyle = baseStyle.copyWith(
      fontSize: 11,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
    );
    final commentStyle = baseStyle.copyWith(
      fontSize: 11.5,
      color: scheme.onSurfaceVariant,
    );

    return Container(
      key: ValueKey<String>('bytecode-instr-${instruction.offset}'),
      decoration: BoxDecoration(
        color: highlighted
            ? scheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        border: Border(
          left: BorderSide(
            color: highlighted ? scheme.primary : Colors.transparent,
            width: 3,
          ),
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.16),
            width: 0.5,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 38,
            child: Text(
              instruction.lineNumber?.toString() ?? '',
              style: gutterStyle,
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              instruction.offset.toString().padLeft(4),
              style: gutterStyle,
            ),
          ),
          if (wide)
            SizedBox(
              width: 118,
              child: Text(
                instruction.bytes,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: gutterStyle.copyWith(fontSize: 10.5),
              ),
            ),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: baseStyle,
                    children: [
                      TextSpan(
                        text: mnemonic,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: mnemonicColor,
                        ),
                      ),
                      if (instruction.operands.isNotEmpty) ...[
                        const TextSpan(text: ' '),
                        TextSpan(
                          text: instruction.operands,
                          style: TextStyle(color: scheme.primary),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!wide &&
                    instruction.comment != null &&
                    instruction.comment!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text('// ${instruction.comment}', style: commentStyle),
                ],
              ],
            ),
          ),
          if (wide)
            Expanded(
              flex: 4,
              child: Text(
                instruction.comment == null ? '' : '// ${instruction.comment}',
                style: commentStyle,
              ),
            ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.32),
        ),
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}

class _LabelChip extends StatelessWidget {
  const _LabelChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.22)),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _FieldChip extends StatelessWidget {
  const _FieldChip({required this.field, required this.mono});

  final BytecodeField field;
  final String mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labels = field.accessLabels.isEmpty
        ? ''
        : '${field.accessLabels.join(' ')} ';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        '$labels${field.name}: ${field.descriptor}',
        style: TextStyle(
          fontFamily: mono,
          fontSize: 11.5,
          color: scheme.onSurface,
        ),
      ),
    );
  }
}
