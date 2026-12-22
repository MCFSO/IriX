// Hangar 项目详情页面
// 展示项目图标、描述、版本列表，支持安装到本地实例或节点实例的
// plugins/ 目录

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/hangar.dart';
import '../services/app_paths.dart';
import '../services/downloader.dart';
import '../services/hangar_api_service.dart';
import '../state/app_state.dart';
import '../utils/install_target_picker.dart';

/// Hangar 项目详情页面。
class HangarDetailScreen extends StatefulWidget {
  const HangarDetailScreen({super.key, required this.slug});

  final String slug;

  @override
  State<HangarDetailScreen> createState() => _HangarDetailScreenState();
}

class _HangarDetailScreenState extends State<HangarDetailScreen> {
  final HangarApiService _api = HangarApiService();
  final Downloader _downloader = Downloader();

  HangarProject? _project;
  List<HangarVersion> _versions = [];
  bool _isLoading = true;
  String? _error;

  // 下载进度: "<versionName>:<platform>" -> percent
  final Map<String, double> _downloadProgress = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final project = await _api.getProject(widget.slug);
      final versions = await _api.getVersions(widget.slug);
      if (mounted) {
        setState(() {
          _project = project;
          _versions = versions;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// 选择一个安装目标（本地实例 / 节点实例），返回 null 表示用户取消。
  Future<InstallTarget?> _pickTarget() => pickInstallTarget(context);

  Future<void> _downloadPlatform(
    HangarVersion version,
    HangarPlatformDownload pd,
  ) async {
    final project = _project;
    if (project == null) return;

    final l = AppLocalizations.of(context);
    final threads = context.read<AppState>().downloadThreads;
    final target = await _pickTarget();
    if (target == null) return;

    // M-2：文件名由远端 API 的 slug/version.name 拼接而来，落盘前净化，
    // 拒绝含路径分隔符/../ 的名称，防止越出实例目录写任意路径。
    final rawName = '${project.slug}-${version.name}-${pd.platform}.jar';
    final filename = p.basename(rawName);
    if (filename.isEmpty ||
        filename.contains('..') ||
        filename.contains('/') ||
        filename.contains(r'\')) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l.hangar_downloadRejected)));
      }
      return;
    }
    final progressKey = '${version.name}:${pd.platform}';

    setState(() => _downloadProgress[progressKey] = 0.0);

    try {
      if (target.isRemote) {
        // 下载到临时目录后上传到节点实例 plugins/ 目录。
        // 下载数据根目录下的临时目录（Windows 下避免占用系统盘）。
        final tempDir = await AppPaths.instance.createTempDir('irix_install_');
        final tempPath = p.join(tempDir.path, filename);
        try {
          await _downloader.downloadFile(
            pd.downloadUrl,
            tempPath,
            (progress) {
              if (mounted) {
                setState(() {
                  _downloadProgress[progressKey] = progress.percent;
                });
              }
            },
            threads: threads,
            // H-1：Hangar 官方响应含 fileInfo.sha256Hash，下载后校验完整性。
            sha256: pd.sha256,
          );
          await installFileToRemote(
            target: target,
            localPath: tempPath,
            subdir: 'plugins',
          );
          if (mounted) {
            setState(() => _downloadProgress.remove(progressKey));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l.hangar_installedToNode(target.displayName)),
              ),
            );
          }
        } finally {
          try {
            await tempDir.delete(recursive: true);
          } catch (_) {
            // 忽略临时目录清理失败。
          }
        }
      } else {
        final targetDir = p.join(target.localInstance!.rootPath, 'plugins');
        final targetPath = p.join(targetDir, filename);
        await _downloader.downloadFile(
          pd.downloadUrl,
          targetPath,
          (progress) {
            if (mounted) {
              setState(() {
                _downloadProgress[progressKey] = progress.percent;
              });
            }
          },
          threads: threads,
          // H-1：Hangar 官方响应含 fileInfo.sha256Hash，下载后校验完整性。
          sha256: pd.sha256,
        );
        if (mounted) {
          setState(() => _downloadProgress.remove(progressKey));
          final messenger = ScaffoldMessenger.of(context);
          messenger.showSnackBar(
            SnackBar(
              content: Text(l.hangar_downloadedTo('plugins/$filename')),
              // Flutter 3.50 起带 action 的 SnackBar 默认常驻（persist = action != null），
              // 必须显式关闭常驻并设置较短时长，避免只能点按钮才能消失。
              duration: const Duration(seconds: 2),
              persist: false,
              action: SnackBarAction(
                label: l.hangar_viewPath,
                onPressed: () => messenger.showSnackBar(
                  SnackBar(
                    content: Text(l.hangar_directory(targetDir)),
                    duration: const Duration(seconds: 2),
                  ),
                ),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _downloadProgress.remove(progressKey));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.hangar_downloadFailed(e.toString()))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_project?.name ?? l.common_loading)),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final l = AppLocalizations.of(context);
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 8),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _loadData, child: Text(l.common_retry)),
          ],
        ),
      );
    }
    final project = _project;
    if (project == null) return Center(child: Text(l.hangar_notFound));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildHeader(project),
        const SizedBox(height: 16),
        _buildStats(project),
        const SizedBox(height: 16),
        Text(
          l.hangar_description,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(project.description),
        const SizedBox(height: 24),
        Text(
          l.hangar_versionList(_versions.length),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        ..._versions.map(_buildVersionTile),
      ],
    );
  }

  Widget _buildHeader(HangarProject project) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: project.avatarUrl != null && project.avatarUrl!.isNotEmpty
              ? Image.network(
                  project.avatarUrl!,
                  width: 96,
                  height: 96,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _placeholderIcon(theme),
                )
              : _placeholderIcon(theme),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(project.name, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(project.slug, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  _tag(project.category),
                  ...project.platforms.take(4).map(_tag),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStats(HangarProject project) {
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        _statItem(
          Icons.download,
          '${_formatNumber(project.downloads)} ${l.hangar_downloads}',
        ),
        const SizedBox(width: 16),
        _statItem(
          Icons.star,
          '${_formatNumber(project.stars)} ${l.hangar_stars}',
        ),
      ],
    );
  }

  Widget _buildVersionTile(HangarVersion version) {
    final l = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        title: Text(version.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l.hangar_platform}: ${version.downloadsPerPlatform.map((d) => d.platform).join(', ')}',
              style: const TextStyle(fontSize: 12),
            ),
            if (version.createdAt != null)
              Text(
                l.hangar_publishedOn(version.createdAt!.substring(0, 10)),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
          ],
        ),
        children: version.downloadsPerPlatform.map((pd) {
          final progressKey = '${version.name}:${pd.platform}';
          final progress = _downloadProgress[progressKey];
          final isDownloading = progress != null;
          return ListTile(
            leading: const Icon(Icons.download, size: 20),
            title: Text('${pd.platform} · MC ${pd.gameVersions.join(', ')}'),
            subtitle: isDownloading
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(value: progress / 100),
                      Text(
                        '${progress.toStringAsFixed(1)}%',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  )
                : null,
            trailing: isDownloading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : FilledButton(
                    onPressed: () => _downloadPlatform(version, pd),
                    child: Text(l.common_download),
                  ),
          );
        }).toList(),
      ),
    );
  }

  Widget _placeholderIcon(ThemeData theme) {
    return Container(
      width: 96,
      height: 96,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Icon(Icons.extension, color: theme.colorScheme.outline, size: 40),
    );
  }

  Widget _statItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Colors.grey),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: Colors.grey)),
      ],
    );
  }

  Widget _tag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontSize: 11,
        ),
      ),
    );
  }

  String _formatNumber(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }
}
