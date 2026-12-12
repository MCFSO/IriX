// 关于分区（设置 → 关于）
//
// 展示品牌、版本号（唯一真源 app_version.dart）、运行环境、更新 / 许可 / 仓库
// 入口，以及第三方开源项目鸣谢。
//
// 设计要点：
// 1. 版本号只读 kIrixAppVersion / kIrixAppBuildNumber，与 OTA 更新检查、
//    设备绑定上报用同一个常量，界面上不会出现「显示的版本 ≠ 实际版本」；
// 2. 「开源许可」走 Flutter 自带的 showLicensePage：它会自动收集全部 pub
//    依赖的 LICENSE 文本，不需要在这里手抄许可证；
// 3. 鸣谢按分组列出实际用到的框架、Rust crate、联机/穿透项目、服务 API、
//    设计参考与内置字体；不确定许可证的条目只写名称，不臆造协议。

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/app_paths.dart';
import '../services/app_version.dart';
import '../services/update_service.dart';
import '../utils/apple_widgets.dart';
import '../widgets/update_dialog.dart';

/// 项目主页（也是 OTA 更新源与问题反馈入口）。
const String kIrixProjectUrl = 'https://github.com/MCFSO/IriX';

/// 问题反馈地址。
const String kIrixIssuesUrl = 'https://github.com/MCFSO/IriX/issues';

/// 一条鸣谢记录。
class AboutCredit {
  const AboutCredit({required this.name, this.license = '', this.url});

  /// 项目 / 服务名。
  final String name;

  /// 许可证或性质标签（不确定时留空，不臆造协议）。
  final String license;

  /// 项目主页；为 null 时不提供跳转。
  final String? url;
}

/// 鸣谢分组。
enum CreditKind { ui, rust, tunnel, services, design, fonts }

const List<AboutCredit> _uiCredits = [
  AboutCredit(
    name: 'Flutter',
    license: 'BSD-3-Clause',
    url: 'https://flutter.dev',
  ),
  AboutCredit(
    name: 'Dart SDK',
    license: 'BSD-3-Clause',
    url: 'https://dart.dev',
  ),
  AboutCredit(
    name: 'Rust',
    license: 'MIT / Apache-2.0',
    url: 'https://www.rust-lang.org',
  ),
  AboutCredit(name: 'provider', license: 'MIT'),
  AboutCredit(name: 'sqflite_common_ffi', license: 'MIT'),
  AboutCredit(name: 'archive', license: 'MIT'),
  AboutCredit(name: 'url_launcher', license: 'BSD-3-Clause'),
  AboutCredit(name: 'cryptography', license: 'Apache-2.0'),
  AboutCredit(name: 'flutter_markdown_plus', license: 'MIT'),
];

const List<AboutCredit> _rustCredits = [
  AboutCredit(
    name: 'ureq',
    license: 'MIT',
    url: 'https://github.com/algesten/ureq',
  ),
  AboutCredit(
    name: 'rustls',
    license: 'Apache-2.0 / MIT / ISC',
    url: 'https://github.com/rustls/rustls',
  ),
  AboutCredit(
    name: 'ring',
    license: 'ISC',
    url: 'https://github.com/briansmith/ring',
  ),
  AboutCredit(
    name: 'rayon',
    license: 'MIT / Apache-2.0',
    url: 'https://github.com/rayon-rs/rayon',
  ),
  AboutCredit(
    name: 'sha2',
    license: 'MIT / Apache-2.0',
    url: 'https://github.com/RustCrypto/hashes',
  ),
  AboutCredit(
    name: 'milvus-sdk-rust',
    license: 'Apache-2.0',
    url: 'https://github.com/zilliztech/milvus-sdk-rust',
  ),
  AboutCredit(name: 'zeitstempel / high_precision_clock', license: 'MIT'),
];

const List<AboutCredit> _tunnelCredits = [
  AboutCredit(
    name: 'Terracotta（陶瓦联机）by burningtnt',
    license: 'AGPL-3.0-or-later',
    url: 'https://github.com/burningtnt/Terracotta',
  ),
  AboutCredit(
    name: 'fatedier/frp',
    license: 'Apache-2.0',
    url: 'https://github.com/fatedier/frp',
  ),
  AboutCredit(name: 'irix-node（本项目 Go 守护进程）', license: '本项目'),
];

const List<AboutCredit> _serviceCredits = [
  AboutCredit(name: 'OpenFrp OPENAPI', license: 'API', url: 'https://openfrp.net'),
  AboutCredit(name: 'ChmlFrp API', license: 'API'),
  AboutCredit(
    name: 'SakuraFrp API',
    license: 'API',
    url: 'https://www.natfrp.com',
  ),
  AboutCredit(name: 'HayFrp API', license: 'API'),
  AboutCredit(name: 'Modrinth API', license: 'API', url: 'https://modrinth.com'),
  AboutCredit(
    name: 'Hangar API',
    license: 'API',
    url: 'https://hangar.papermc.io',
  ),
];

const List<AboutCredit> _designCredits = [
  AboutCredit(
    name: 'HMCL',
    license: 'GPL-3.0',
    url: 'https://github.com/HMCL-dev/HMCL',
  ),
  AboutCredit(
    name: 'MCSManager',
    url: 'https://github.com/MCSManager/MCSManager',
  ),
  AboutCredit(name: 'AnkiNBT'),
];

const List<AboutCredit> _fontCredits = [
  AboutCredit(name: 'MiSans（小米）', license: '免费商用'),
  AboutCredit(
    name: 'JetBrains Mono',
    license: 'SIL OFL 1.1',
    url: 'https://github.com/JetBrains/JetBrainsMono',
  ),
  AboutCredit(name: 'Fusion Pixel', license: 'SIL OFL 1.1'),
];

const List<({CreditKind kind, List<AboutCredit> items})> _creditGroups = [
  (kind: CreditKind.ui, items: _uiCredits),
  (kind: CreditKind.rust, items: _rustCredits),
  (kind: CreditKind.tunnel, items: _tunnelCredits),
  (kind: CreditKind.services, items: _serviceCredits),
  (kind: CreditKind.design, items: _designCredits),
  (kind: CreditKind.fonts, items: _fontCredits),
];

/// 设置页「关于」分区。
class AboutSection extends StatefulWidget {
  const AboutSection({
    super.key,
    this.runningInstancesOf,
    this.dataDirResolver,
  });

  /// 运行中的实例数（更新会重启应用，用于提示风险）；缺省视为 0。
  final int Function()? runningInstancesOf;

  /// 数据根目录展示来源（默认取 AppPaths）；测试可注入，避免触碰真实数据目录。
  final Future<String?> Function()? dataDirResolver;

  @override
  State<AboutSection> createState() => _AboutSectionState();
}

class _AboutSectionState extends State<AboutSection> {
  bool _checking = false;

  /// 数据根目录（用于反馈问题时定位安装位置；取不到时不显示）。
  late final Future<String?> _dataDir = (widget.dataDirResolver ?? _loadDataDir)();

  Future<String?> _loadDataDir() async {
    try {
      return await AppPaths.instance.root();
    } catch (_) {
      return null;
    }
  }

  Future<void> _check() async {
    final l = AppLocalizations.of(context);
    setState(() => _checking = true);
    try {
      final info = await UpdateService.instance.checkForUpdates();
      if (!mounted) return;
      if (info == null) {
        _toast(l.about_upToDate(kIrixAppVersionLabel));
      } else {
        await showUpdateDialog(
          context,
          info: info,
          runningInstances: widget.runningInstancesOf?.call() ?? 0,
          manual: true,
        );
      }
    } on UpdateException catch (e) {
      if (mounted) _toast(e.message);
    } catch (e) {
      if (mounted) _toast('$e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openUrl(String url) async {
    final l = AppLocalizations.of(context);
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) _toast(l.about_openFailed);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openLicenses() {
    showLicensePage(
      context: context,
      applicationName: 'IriX',
      applicationVersion: kIrixAppVersionLabel,
      applicationLegalese: '© ${DateTime.now().year} IriX contributors',
      applicationIcon: const _AppBadge(size: 48),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            l.about_title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _buildBrandCard(theme, l),
        const SizedBox(height: 16),
        _buildCreditsCard(theme, l),
        const SizedBox(height: 16),
        Text(
          l.about_servicesNotice,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l.about_copyright('${DateTime.now().year}'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.outline,
          ),
        ),
      ],
    );
  }

  Widget _buildBrandCard(ThemeData theme, AppLocalizations l) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _AppBadge(size: 72),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'IriX',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l.about_tagline,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _Tag(theme: theme, text: l.about_version(kIrixAppVersionLabel)),
                          _Tag(
                            theme: theme,
                            text: l.about_build(kIrixAppBuildNumber),
                            emphasized: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              l.about_runtimeTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _Tag(theme: theme, text: _platformLabel),
                _Tag(theme: theme, text: UpdateService.archTag),
                _Tag(theme: theme, text: 'Dart $_dartVersion'),
              ],
            ),
            FutureBuilder<String?>(
              future: _dataDir,
              builder: (context, snapshot) {
                final dir = snapshot.data;
                if (dir == null || dir.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.folder_outlined,
                        size: 14,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SelectableText(
                          dir,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                AppleButton(
                  onPressed: _checking ? null : _check,
                  child: Text(
                    _checking ? l.about_checking : l.about_checkUpdate,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _openLicenses,
                  icon: const Icon(Icons.article_outlined, size: 16),
                  label: Text(l.about_openLicenses),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openUrl(kIrixProjectUrl),
                  icon: const Icon(Icons.code, size: 16),
                  label: Text(l.about_projectHome),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openUrl(kIrixIssuesUrl),
                  icon: const Icon(Icons.bug_report_outlined, size: 16),
                  label: Text(l.about_feedback),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreditsCard(ThemeData theme, AppLocalizations l) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.about_creditsTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l.about_creditsIntro,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            for (final group in _creditGroups) ...[
              const SizedBox(height: 16),
              Text(
                _creditGroupTitle(l, group.kind),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 4),
              for (final credit in group.items) _buildCreditRow(theme, credit),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCreditRow(ThemeData theme, AboutCredit credit) {
    final url = credit.url;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            Icons.chevron_right,
            size: 14,
            color: theme.colorScheme.outline,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              credit.name,
              style: theme.textTheme.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (credit.license.isNotEmpty) ...[
            const SizedBox(width: 8),
            _Tag(theme: theme, text: credit.license, small: true),
          ],
          if (url != null) ...[
            const SizedBox(width: 4),
            Icon(
              Icons.open_in_new,
              size: 13,
              color: theme.colorScheme.outline,
            ),
          ],
        ],
      ),
    );
    if (url == null) return row;
    return InkWell(
      onTap: () => _openUrl(url),
      borderRadius: BorderRadius.circular(6),
      child: Tooltip(message: url, child: row),
    );
  }

  /// 当前平台显示名（专有名词，不走 l10n）。
  String get _platformLabel => switch (Platform.operatingSystem) {
    'windows' => 'Windows',
    'linux' => 'Linux',
    'macos' => 'macOS',
    final other => other,
  };

  /// `Platform.version` 形如 `3.9.2 (stable) (Tue ...) on 'windows_x64'`，
  /// 取前两段即可（Dart 版本 + 渠道）。
  String get _dartVersion {
    final parts = Platform.version.split(' ');
    return parts.take(2).join(' ');
  }

  String _creditGroupTitle(AppLocalizations l, CreditKind kind) =>
      switch (kind) {
        CreditKind.ui => l.about_creditsUi,
        CreditKind.rust => l.about_creditsRust,
        CreditKind.tunnel => l.about_creditsTunnel,
        CreditKind.services => l.about_creditsServices,
        CreditKind.design => l.about_creditsDesign,
        CreditKind.fonts => l.about_creditsFonts,
      };
}

/// 应用标识（渐变圆角方块 + IX），避免依赖平台图标资源。
class _AppBadge extends StatelessWidget {
  const _AppBadge({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.tertiary],
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.35),
            blurRadius: size * 0.25,
            offset: Offset(0, size * 0.08),
          ),
        ],
      ),
      child: Center(
        child: Text(
          'IX',
          style: TextStyle(
            fontSize: size * 0.36,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: scheme.onPrimary,
          ),
        ),
      ),
    );
  }
}

/// 小标签（版本号、平台、许可证）。
class _Tag extends StatelessWidget {
  const _Tag({
    required this.theme,
    required this.text,
    this.emphasized = false,
    this.small = false,
  });

  final ThemeData theme;
  final String text;
  final bool emphasized;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final scheme = theme.colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8,
        vertical: small ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: emphasized
            ? scheme.primary.withValues(alpha: 0.16)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(small ? 6 : 8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: small ? 10.5 : 12,
          color: emphasized ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
