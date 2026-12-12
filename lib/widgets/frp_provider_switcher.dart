// FRP 提供商横向切换条（原先是一个下拉框，现在摊平成一横列）。
//
// 设计要点：
// 1. 五家提供商（OpenFrp / 自建 frps / ChmlFrp / SakuraFrp / HayFrp）横向排成
//    一列胶囊，可用鼠标横向滚动，点击即切换到该家的面板；
// 2. 每个胶囊自带「登录状态点」与「运行中隧道数徽标」——因此可以同时登录多家、
//    同时启动多家的 frpc，各自映射不同的 MC 服务器；
// 3. 背景色由 Material 承载（InkWell 的悬浮高亮/水波纹画在最近一层 Material 的
//    墨迹层上），圆角同时交给 Material 裁剪与 InkWell 高亮形状，避免高亮溢出。

import 'package:flutter/material.dart';

import '../services/frp_provider.dart';

/// FRP 提供商横向切换条。
class FrpProviderSwitcher extends StatelessWidget {
  const FrpProviderSwitcher({
    super.key,
    required this.selectedId,
    required this.onChanged,
    this.runningCounts = const {},
    this.loggedIn = const {},
    this.runningTooltip,
  });

  /// 当前选中的提供商 id（[FrpProviderKind.id]）。
  final String selectedId;

  /// 切换提供商回调，参数为新的提供商 id。
  final ValueChanged<String> onChanged;

  /// 每家提供商正在运行的隧道数量（键为 [FrpProviderKind.id]）；缺省视为 0。
  final Map<String, int> runningCounts;

  /// 每家提供商是否已登录（键为 [FrpProviderKind.id]）；缺省视为未登录。
  final Map<String, bool> loggedIn;

  /// 运行数徽标的 tooltip 文案生成器，如 `(n) => '3 条隧道运行中'`。
  final String Function(int count)? runningTooltip;

  /// 胶囊圆角半径：背景、裁剪与高亮形状保持一致。
  static const double radius = 10;

  /// 胶囊内容高度（不含上下留白）。
  static const double chipHeight = 34;

  /// 切换条整体高度（含纵向留白，供悬浮高亮与滚动条使用）。
  static const double barHeight = chipHeight + 12;

  @override
  Widget build(BuildContext context) {
    final kinds = FrpProviderKind.values;
    return SizedBox(
      height: barHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: kinds.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final kind = kinds[index];
          return FrpProviderTab(
            key: ValueKey('frp-tab-${kind.id}'),
            kind: kind,
            selected: kind.id == selectedId,
            running: runningCounts[kind.id] ?? 0,
            isLoggedIn: loggedIn[kind.id] ?? false,
            runningTooltip: runningTooltip,
            onTap: () => onChanged(kind.id),
          );
        },
      ),
    );
  }
}

/// 单个提供商胶囊（状态点 + 名称 + 运行数徽标）。
class FrpProviderTab extends StatelessWidget {
  const FrpProviderTab({
    super.key,
    required this.kind,
    required this.selected,
    required this.running,
    required this.isLoggedIn,
    required this.onTap,
    this.runningTooltip,
  });

  final FrpProviderKind kind;
  final bool selected;
  final int running;
  final bool isLoggedIn;
  final VoidCallback onTap;
  final String Function(int count)? runningTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = selected
        ? scheme.primaryContainer.withValues(alpha: 0.9)
        : scheme.surfaceContainerHighest.withValues(alpha: 0.45);
    final foreground = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final badge = running > 0
        ? Container(
            key: ValueKey('frp-tab-badge-${kind.id}'),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: selected ? scheme.primary : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$running',
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: selected ? scheme.onPrimary : scheme.onPrimaryContainer,
              ),
            ),
          )
        : null;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(FrpProviderSwitcher.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(FrpProviderSwitcher.radius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                key: ValueKey('frp-tab-status-${kind.id}'),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isLoggedIn ? Colors.greenAccent : scheme.outline,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                kind.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                runningTooltip == null
                    ? badge
                    : Tooltip(message: runningTooltip!(running), child: badge),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
