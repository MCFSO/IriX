// frpc 本地进程管理器
//
// 负责按平台下载各家的 frpc 变体（flavor），支持三种启动方式：
// - 简易启动：`frpc -u <token> -p <隧道ID>`（OpenFrp 专属）；
// - SakuraFrp：`frpc -f <访问密钥>:<隧道ID>`；
// - 配置启动：`frpc -c/--config <config>`（自建 frps / ChmlFrp / HayFrp 等）。
//
// 进程与输出缓冲均为全局状态（单例 + ChangeNotifier），按隧道 key 分开管理：
// 多家提供商可以同时运行（key 前缀不同，见 [stopMatching]），
// 切换页面不会中断已启动的隧道。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../services/app_paths.dart';
import '../services/downloader.dart';
import '../services/http_ffi.dart';
import '../services/ofrp_service.dart';
import '../services/time_service.dart';

/// frpc 进程管理器（单例）。
///
/// 每个提供商使用各自的 frpc 变体（flavor）：
/// - 'openfrp'：OpenFrp 官方 frpc（新版本，仅支持 TOML 配置，下载 zip/tar.gz）；
/// - 'chmlfrp'：ChmlFrp 官方 frpc（0.51.x 分支，仅支持 INI 配置，直接下载可执行文件）；
/// - 'sakurafrp'：SakuraFrp 官方 frpc（0.51.0-sakura 系列，-f 参数启动，直接下载可执行文件）；
/// - 'standard'：fatedier 官方标准 frpc（HayFrp/自建 frps 等标准 frp 服务）。
class FrpcManager extends ChangeNotifier {
  static final FrpcManager instance = FrpcManager._();
  FrpcManager._();

  /// flavor -> frpc 可执行文件路径。
  final Map<String, String> _frpcPaths = {};

  /// flavor -> 正在进行的下载任务。
  ///
  /// 多家提供商可以同时启动隧道：同一个 frpc 变体只下载一次（后到的调用等待
  /// 同一个 Future），不同变体各自并行下载，不再用全局布尔门禁把后来的启动丢掉。
  final Map<String, Future<String>> _pendingDownloads = {};

  /// 按隧道 key（如 'ofrp-123' / 'custom-my'）记录的运行进程。
  final Map<String, Process> _processes = {};

  /// 按隧道 key 记录的输出缓冲（stdout+stderr）。
  final Map<String, String> _outputs = {};

  /// 是否正在下载 frpc（任一变体）。
  bool get downloading => _pendingDownloads.isNotEmpty;

  /// 指定隧道是否在运行。
  bool isRunning(String key) => _processes.containsKey(key);

  /// 指定隧道的输出（内存保留最近 [maxOutputChars] 字符）。
  String? outputFor(String key) => _outputs[key];

  /// 清空指定隧道的内存日志（不影响已持久化的日志文件）。
  void clearOutput(String key) {
    if (!_outputs.containsKey(key)) return;
    _outputs[key] = '';
    notifyListeners();
  }

  /// 内存中保留的日志上限（约 200KB），超出后丢弃最旧内容。
  static const int maxOutputChars = 200 * 1024;

  /// 日志持久化目录（数据根目录/logs，Windows 下通常在非系统盘）。
  String? _logsDir;

  Future<String> _ensureLogsDir() async {
    if (_logsDir != null) return _logsDir!;
    final dir = Directory(p.join(await AppPaths.instance.root(), 'logs'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return _logsDir = dir.path;
  }

  /// 运行中的隧道 key 列表。
  List<String> get runningKeys => _processes.keys.toList();

  /// 当前平台对应的 frpc 下载文件名（如 frpc_windows_amd64.zip）。
  ///
  /// macOS 官方命名沿用了文档中的 drawin 拼写。
  String get _downloadFileName {
    final arch = _archName;
    return switch (Platform.operatingSystem) {
      'windows' => 'frpc_windows_$arch.zip',
      'linux' => 'frpc_linux_$arch.tar.gz',
      'macos' => 'frpc_drawin_$arch.tar.gz',
      final os => throw Exception('不支持的平台: $os'),
    };
  }

  /// 当前设备架构（amd64 / 386 / arm64 / arm）。
  String get _archName {
    if (Platform.isWindows) {
      final arch = (Platform.environment['PROCESSOR_ARCHITECTURE'] ?? 'AMD64')
          .toUpperCase();
      return switch (arch) {
        'AMD64' => 'amd64',
        'X86' => '386',
        'ARM64' => 'arm64',
        'ARM' => 'arm',
        _ => 'amd64',
      };
    }
    try {
      final out = (Process.runSync('uname', ['-m']).stdout as String)
          .trim()
          .toLowerCase();
      if (out == 'x86_64' || out == 'amd64') return 'amd64';
      if (out.startsWith('i3') ||
          out.startsWith('i4') ||
          out.startsWith('i5') ||
          out.startsWith('i6')) {
        return '386';
      }
      if (out == 'aarch64' || out == 'arm64') return 'arm64';
      if (out.startsWith('arm')) return 'arm';
    } catch (_) {
      // 忽略，退回 amd64。
    }
    return 'amd64';
  }

  /// 解压后的可执行文件名（Windows 带 .exe 后缀）。
  String get _binaryName => Platform.isWindows ? 'frpc.exe' : 'frpc';

  /// 确保指定 flavor 的 frpc 可执行文件存在，不存在时下载。
  ///
  /// 并发安全：同一 flavor 只下载一次，其它调用等待同一个 Future；
  /// 不同 flavor 并行下载（多提供商同时启动互不阻塞）。
  Future<String> ensureFrpc([String flavor = 'openfrp']) {
    final cached = _frpcPaths[flavor];
    if (cached != null && File(cached).existsSync()) {
      return Future.value(cached);
    }
    final pending = _pendingDownloads[flavor];
    if (pending != null) return pending;
    final task = _ensureFrpcUncached(flavor);
    _pendingDownloads[flavor] = task;
    notifyListeners();
    return task.whenComplete(() {
      _pendingDownloads.remove(flavor);
      notifyListeners();
    });
  }

  /// 真正执行“查找 / 下载”的实体（由 [ensureFrpc] 按 flavor 去重后调用）。
  Future<String> _ensureFrpcUncached(String flavor) async {
    final frpcRoot = await AppPaths.instance.frpcRoot();
    final frpcDir = Directory(
      p.join(frpcRoot, switch (flavor) {
        'chmlfrp' => 'frpc-chml',
        'sakurafrp' => 'frpc-sakura',
        'standard' => 'frpc-standard',
        _ => 'frpc',
      }),
    );
    final exe = File(p.join(frpcDir.path, _binaryName));
    if (exe.existsSync()) {
      _frpcPaths[flavor] = exe.path;
      return exe.path;
    }

    if (flavor == 'chmlfrp') {
      await _downloadChmlFrpc(frpcDir, exe);
    } else if (flavor == 'sakurafrp') {
      await _downloadSakuraFrpc(frpcDir, exe);
    } else if (flavor == 'standard') {
      await _downloadFatedierFrpc(frpcDir, exe);
    } else {
      await _downloadOpenFrpFrpc(frpcDir, exe);
    }
    _frpcPaths[flavor] = exe.path;
    return exe.path;
  }

  /// 下载 OpenFrp 官方 frpc（zip/tar.gz）。
  Future<void> _downloadOpenFrpFrpc(Directory frpcDir, File exe) async {
    final info = await OfrpService.instance.getSoftwareInfo();
    if (info.latestFull.isEmpty || info.sources.isEmpty) {
      throw Exception('无法获取 frpc 下载信息');
    }
    var ok = false;
    for (final source in info.sources) {
      final url = '$source/${info.latestFull}/$_downloadFileName';
      try {
        await _downloadAndExtract(url, frpcDir);
        ok = true;
        break;
      } catch (e) {
        debugPrint('frpc download failed ($source): $e');
      }
    }
    if (!ok) throw Exception('frpc 下载失败，请检查网络后重试');
    final frpcBin = _findFrpcBinary(frpcDir);
    if (frpcBin == null) {
      throw Exception('解压后未找到 frpc 可执行文件');
    }
    if (frpcBin.path != exe.path) {
      await frpcBin.rename(exe.path);
    }
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', exe.path]);
    }
  }

  /// 下载 ChmlFrp 官方 frpc（INI 兼容版本，直接下载可执行文件）。
  Future<void> _downloadChmlFrpc(Directory frpcDir, File exe) async {
    final downloader = Downloader();
    final infoUrl = 'https://cf-v1.uapis.cn/download/frpc/frpc_info.json';
    final res = await HttpFfiService.instance.get(
      infoUrl,
      timeout: const Duration(seconds: 30),
    );
    if (res.statusCode != 200) {
      throw Exception('获取 ChmlFrp frpc 信息失败 HTTP ${res.statusCode}');
    }
    final body = utf8.decode(res.bodyBytes);
    if (body.trim().isEmpty) {
      throw Exception('获取 ChmlFrp frpc 信息失败：服务器返回空响应');
    }
    final json = jsonDecode(body) as Map<String, dynamic>;
    final downloads = ((json['data'] ?? const {}) as Map)['downloads'];
    if (downloads is! List) {
      throw Exception('ChmlFrp frpc 信息格式错误');
    }
    final platform = _chmlPlatform();
    Map<String, dynamic>? match;
    for (final entry in downloads) {
      if (entry is! Map) continue;
      final os = (entry['os'] ?? '').toString();
      final arch = (entry['arch'] ?? '').toString();
      if (os == platform.$1 && arch == platform.$2) {
        match = entry.cast<String, dynamic>();
        break;
      }
    }
    final link = match?['link']?.toString();
    if (link == null || link.isEmpty) {
      throw Exception('ChmlFrp 不支持当前平台 (${platform.$1}/${platform.$2})');
    }
    // P1：frpc 可执行文件必须校验官方 sha256（frpc_info.json 的 hash/hash_type）。
    // 缺少哈希或类型不符时拒绝下载，避免执行来源不可信的二进制。
    final hashType = (match?['hash_type'] ?? '').toString().toLowerCase();
    final expectedSha256 = (match?['hash'] ?? '').toString().trim().toLowerCase();
    if (hashType != 'sha256' ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedSha256)) {
      throw Exception('ChmlFrp frpc 下载信息缺少有效的 SHA-256 校验值，已中止下载');
    }
    if (!link.startsWith('https://')) {
      throw Exception('ChmlFrp frpc 下载地址不是 HTTPS，已中止下载');
    }
    if (frpcDir.existsSync()) {
      frpcDir.deleteSync(recursive: true);
    }
    frpcDir.createSync(recursive: true);
    await downloader.downloadFile(
      link,
      exe.path,
      (_) {},
      sha256: expectedSha256,
    );
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', exe.path]);
    }
  }

  /// SakuraFrp 官方 frpc 下载目录。
  static const _sakuraFrpcBase = 'https://nya.globalslb.net/natfrp/client/frpc';

  /// 固定的 SakuraFrp frpc 版本（P1：不再动态追随目录页最新版——未知版本
  /// 没有内置哈希无法校验；升级时同步更新版本号与下方哈希白名单）。
  static const String _sakuraPinnedVersion = '0.51.0-sakura-15.1';

  /// SakuraFrp 0.51.0-sakura-15.1 各平台 frpc 的官方 SHA-256。
  static const Map<String, String> _sakuraSha256 = {
    'frpc_windows_amd64.exe':
        '64234a5178af28df1a91d416d5cd26012447eb74d0856d06febfb1c8606b0b5f',
    'frpc_windows_386.exe':
        '5b683ac92527e9a084a0351559fcfea2fe7d52e8fc8d9a09906537d6bb820e4a',
    'frpc_windows_arm64.exe':
        'b98a881477f203c968e24935a28f54b5871ddf6139ceb548f9231f36feb5976a',
    'frpc_linux_amd64':
        'f4d07fca61c9a048e17cb171597f49171ce55b1a8bc2e0ab4e2b4d86c444f402',
    'frpc_linux_386':
        'd40d020bdcd4f975acee5494b238a426a38db425097f09930744ef3e97a52a40',
    'frpc_linux_arm64':
        '1d93ec62b4fc46af3fc082b3f794bf09b5e1cbb41524ee5adb967b64236d9de0',
    'frpc_linux_armv7':
        '7d94e57cd339dd244bbdf12ca9236c213c676bef2ffa8a22632874da5bec3193',
    'frpc_darwin_amd64':
        '8c517c0c35435fbfddb88d25404fda72911a33b282a828cec8fb249aed02f650',
    'frpc_darwin_arm64':
        '42b34d535031b77995df97752e07bf00fc68d701ba6cb20adb62c2ceb4794cfb',
  };

  /// 下载 SakuraFrp 官方 frpc（0.51.0-sakura 系列，固定版本 + SHA-256 校验）。
  Future<void> _downloadSakuraFrpc(Directory frpcDir, File exe) async {
    final fileName = _sakuraFileName();
    final expectedSha256 = _sakuraSha256[fileName];
    if (expectedSha256 == null) {
      throw Exception('SakuraFrp 当前平台没有可用的哈希校验值: $fileName');
    }
    if (frpcDir.existsSync()) {
      frpcDir.deleteSync(recursive: true);
    }
    frpcDir.createSync(recursive: true);
    await Downloader().downloadFile(
      '$_sakuraFrpcBase/$_sakuraPinnedVersion/$fileName',
      exe.path,
      (_) {},
      sha256: expectedSha256,
    );
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', exe.path]);
    }
  }

  /// SakuraFrp frpc 文件名（如 frpc_windows_amd64.exe）。
  String _sakuraFileName() {
    final arch = switch (_archName) {
      'arm' => 'armv7',
      final a => a,
    };
    return switch (Platform.operatingSystem) {
      'windows' => 'frpc_windows_$arch.exe',
      'linux' => 'frpc_linux_$arch',
      'macos' => 'frpc_darwin_$arch',
      final os => throw Exception('不支持的平台: $os'),
    };
  }

  /// ChmlFrp frpc_info.json 中的 (os, arch) 组合。
  ({String $1, String $2}) _chmlPlatform() {
    final arch = switch (_archName) {
      'amd64' => 'x86_64',
      '386' => 'x86',
      'arm64' => 'aarch64',
      'arm' => 'arm',
      final a => a,
    };
    return ($1: Platform.operatingSystem, $2: arch);
  }

  /// GitHub 官方发布基础地址（仅直连，H-2）。
  ///
  /// 安全说明：不再使用第三方加速镜像（ghfast.top / ghproxy.net 等）——
  /// 镜像返回的二进制无法用官方哈希校验，一旦被入侵即可投递木马 frpc。
  /// GitHub 直连失败时请用户自行配置系统代理后重试。
  static const String _ghReleaseBase =
      'https://github.com/fatedier/frp/releases/download';

  /// 下载 fatedier 官方 frpc（HayFrp/SakuraFrp/自建 frps 等标准 frp 服务共用）。
  ///
  /// 版本优先取自 HayFrp /version 接口的 ver_frpc（与标准 frp 服务端对齐），
  /// 失败时回退内置默认版本。下载后校验 GitHub 官方发布的 sha256（H-1/H-2）。
  Future<void> _downloadFatedierFrpc(Directory frpcDir, File exe) async {
    final version = await _hayFrpFrpcVersion();
    final fileName = _fatedierFileName(version);
    // 先从 GitHub API 获取该发布资产官方 sha256（经 HTTPS 直连）。
    final sha256 = await _githubAssetSha256(version, fileName);
    final url = '$_ghReleaseBase/v$version/$fileName';
    var ok = false;
    // 直连可能超时或截断（解压时才会暴露），最多两轮重试。
    for (var pass = 0; pass < 2 && !ok; pass++) {
      try {
        await _downloadAndExtract(url, frpcDir, sha256: sha256);
        ok = true;
      } catch (e) {
        debugPrint('fatedier frpc download failed ($url): $e');
      }
    }
    if (!ok) throw Exception('frpc 下载失败，请检查网络（GitHub 直连不可达时请配置系统代理）后重试');
    final frpcBin = _findFrpcBinary(frpcDir);
    if (frpcBin == null) {
      throw Exception('解压后未找到 frpc 可执行文件');
    }
    if (frpcBin.path != exe.path) {
      await frpcBin.rename(exe.path);
    }
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', exe.path]);
    }
  }

  /// 从 GitHub Releases API 获取指定发布资产的官方 sha256 digest。
  ///
  /// 返回 null 表示无法获取（网络失败/资产不存在），此时仍继续下载但不做
  /// 哈希校验；获取成功则强制校验，防止被篡改的二进制被执行。
  Future<String?> _githubAssetSha256(String version, String fileName) async {
    try {
      final res = await HttpFfiService.instance.get(
        'https://api.github.com/repos/fatedier/frp/releases/tags/v$version',
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'IriX/1.0.0 (https://github.com/MCFSO/IriX)',
        },
        timeout: const Duration(seconds: 30),
      );
      if (res.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
      for (final a in (json['assets'] as List? ?? const [])) {
        if (a is! Map) continue;
        if ((a['name'] ?? '').toString() == fileName) {
          final digest = (a['digest'] ?? '').toString();
          final hex = digest.startsWith('sha256:')
              ? digest.substring(7)
              : digest;
          if (RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hex)) {
            return hex.toLowerCase();
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// HayFrp 推荐的 frpc 版本（GET /version 的 ver_frpc，如 0.70.0）。
  Future<String> _hayFrpFrpcVersion() async {
    try {
      final res = await HttpFfiService.instance.get(
        'https://api.hayfrp.1zyq1.com/version',
        timeout: const Duration(seconds: 15),
      );
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        final v = ((json as Map)['ver_frpc'] ?? '').toString().trim();
        if (RegExp(r'^\d+\.\d+\.\d+$').hasMatch(v)) return v;
      }
    } catch (_) {
      // 忽略，回退默认版本。
    }
    return '0.70.0';
  }

  /// fatedier 官方发布包文件名（如 frp_0.70.0_windows_amd64.zip）。
  String _fatedierFileName(String version) {
    final arch = _archName;
    return switch (Platform.operatingSystem) {
      'windows' => 'frp_${version}_windows_$arch.zip',
      'linux' => 'frp_${version}_linux_$arch.tar.gz',
      'macos' => 'frp_${version}_darwin_$arch.tar.gz',
      final os => throw Exception('不支持的平台: $os'),
    };
  }

  /// 下载并解压（zip 或 tar.gz 由 URL 扩展名决定）。
  ///
  /// 二进制下载交给 Rust Downloader 流式写入临时文件（规避响应体内存上限），
  /// [sha256] 非空时先校验归档完整性再解压（H-1/H-2）；
  /// 解压对每个条目做 Zip-Slip 越界校验（M-1），完成后删除临时文件。
  Future<void> _downloadAndExtract(
    String url,
    Directory targetDir, {
    String? sha256,
  }) async {
    // 下载数据根目录下的临时目录（Windows 下避免占用系统盘）。
    final tmpDir = await AppPaths.instance.createTempDir('irix-frpc-');
    final archivePath = p.join(tmpDir.path, 'archive');
    try {
      await Downloader().downloadFile(url, archivePath, (_) {}, sha256: sha256);
      if (targetDir.existsSync()) {
        targetDir.deleteSync(recursive: true);
      }
      targetDir.createSync(recursive: true);
      final targetNorm = p.normalize(p.absolute(targetDir.path));
      final archive = _decodeArchive(url, File(archivePath).readAsBytesSync());
      for (final file in archive) {
        if (!file.isFile) continue;
        // Zip-Slip 防护：拒绝 ../、绝对路径与盘符条目（M-1）。
        final outPath = p.normalize(p.join(targetNorm, file.name));
        if (!p.isWithin(targetNorm, outPath)) {
          throw Exception('解压条目越界，已中止: ${file.name}');
        }
        Directory(p.dirname(outPath)).createSync(recursive: true);
        File(outPath).writeAsBytesSync(file.content as List<int>);
      }
    } finally {
      tmpDir.deleteSync(recursive: true);
    }
  }

  Archive _decodeArchive(String url, List<int> bytes) {
    if (url.endsWith('.tar.gz') || url.endsWith('.tgz')) {
      return TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
    }
    return ZipDecoder().decodeBytes(bytes);
  }

  /// 在解压目录中递归查找 frpc 可执行文件（新版命名为
  /// frpc_windows_amd64.exe / frpc_linux_amd64，旧版为 frpc.exe / frpc，
  /// 均可能带版本目录前缀）。
  File? _findFrpcBinary(Directory dir) {
    final isWindows = Platform.isWindows;
    for (final entry in dir.listSync(recursive: true)) {
      if (entry is! File) continue;
      final name = p.basename(entry.path).toLowerCase();
      if (!name.startsWith('frpc')) continue;
      if (isWindows && !name.endsWith('.exe')) continue;
      if (!isWindows && name.endsWith('.exe')) continue;
      return entry;
    }
    return null;
  }

  /// OpenFrp 简易启动：frpc -u token -p proxyId。
  ///
  /// M-6 限制说明：OpenFrp 官方 frpc 的远程配置模式只接受 `-u <token>`，
  /// 且未提供环境变量/配置文件等价入口（官方文档亦提示 -u 会出现在进程
  /// 参数中）；token 因此仍无法完全从命令行移除。应用自身不记录该参数。
  Future<void> startOpenFrp(String token, String proxyId) =>
      _spawn('ofrp-$proxyId', 'openfrp', (path) async {
        return Process.start(path, [
          '-u',
          token,
          '-p',
          proxyId,
        ], workingDirectory: p.dirname(path));
      });

  /// SakuraFrp 官方启动：frpc -f <访问密钥>:<隧道ID>。
  ///
  /// M-6：改用官方支持的环境变量 `NATFRP_TOKEN` / `NATFRP_TARGET`
  /// （v0.39.1-sakura-1.1+，等价于 -f），避免访问密钥出现在进程命令行。
  Future<void> startSakuraFrp(String token, String tunnelId) =>
      _spawn('sakurafrp-$tunnelId', 'sakurafrp', (path) async {
        return Process.start(
          path,
          const [],
          workingDirectory: p.dirname(path),
          environment: {
            'NATFRP_TOKEN': token,
            'NATFRP_TARGET': tunnelId,
          },
        );
      });

  /// 通用配置启动：写入配置文件后以 frpc -c 运行。
  ///
  /// [flavor] 选择 frpc 变体：'openfrp'（TOML）/ 'standard'（标准 TOML）/ 'chmlfrp'（INI）。
  Future<void> startWithConfig(
    String configContent,
    String key, {
    String flavor = 'openfrp',
  }) => _spawn(key, flavor, (path) async {
    final configDir = Directory(
      p.join(await AppPaths.instance.frpcRoot(), 'configs'),
    );
    if (!configDir.existsSync()) {
      configDir.createSync(recursive: true);
    }
    final ext = flavor == 'chmlfrp' ? 'ini' : 'toml';
    final configFile = File(p.join(configDir.path, '$key.$ext'));
    await configFile.writeAsString(configContent);
    // 配置文件中可能含 FRP token，非 Windows 平台收紧为仅当前用户可读写。
    if (!Platform.isWindows) {
      try {
        await Process.run('chmod', ['600', configFile.path]);
      } catch (_) {
        // 权限收紧失败不阻断启动。
      }
    }
    // OpenFrp 官方 frpc 移除了 -c 短参数（直接退出），必须用 --config；
    // 标准版与 ChmlFrp 版均支持 -c。
    final flag = (flavor == 'chmlfrp' || flavor == 'standard')
        ? '-c'
        : '--config';
    return Process.start(path, [
      flag,
      configFile.path,
    ], workingDirectory: p.dirname(path));
  });

  Future<void> _spawn(
    String key,
    String flavor,
    Future<Process> Function(String frpcPath) starter,
  ) async {
    if (_processes.containsKey(key)) return;
    // ensureFrpc 内部已按 flavor 去重并等待下载完成，
    // 这里不再用全局下载标志把并行的第二家提供商启动请求丢掉。
    final path = await ensureFrpc(flavor);
    final process = await starter(path);
    _processes[key] = process;
    _outputs[key] = '';

    // 持久化日志：追加写入 APP 根目录/logs/frpc-<key>.log（跨会话保留）。
    IOSink? logSink;
    try {
      final logsDir = await _ensureLogsDir();
      logSink = File(
        p.join(logsDir, 'frpc-$key.log'),
      ).openWrite(mode: FileMode.append);
      logSink.writeln(
        '===== ${TimeService.instance.nowLocal().toIso8601String()} frpc 启动 (flavor: $flavor) =====',
      );
    } catch (e) {
      debugPrint('frpc log file open failed: $e');
    }

    void onOutput(String chunk) {
      _outputs[key] = (_outputs[key] ?? '') + chunk;
      if (_outputs[key]!.length > maxOutputChars) {
        _outputs[key] = _outputs[key]!.substring(
          _outputs[key]!.length - maxOutputChars,
        );
      }
      logSink?.write(chunk);
      notifyListeners();
    }

    process.stdout.transform(utf8.decoder).listen(onOutput);
    process.stderr.transform(utf8.decoder).listen(onOutput);
    unawaited(
      process.exitCode.then((code) async {
        try {
          logSink?.writeln(
            '\n===== ${TimeService.instance.nowLocal().toIso8601String()} frpc 退出 (code: $code) =====\n',
          );
          await logSink?.close();
        } catch (_) {}
        _processes.remove(key);
        notifyListeners();
      }),
    );
    notifyListeners();
  }

  /// 停止指定隧道。
  Future<void> stop(String key) async {
    final process = _processes.remove(key);
    if (process == null) return;
    process.kill(ProcessSignal.sigkill);
    notifyListeners();
  }

  /// 停止所有 key 以 [keyPrefix] 开头的隧道（如 `'chmlfrp-'`）。
  ///
  /// 退出某家提供商的登录时只停这一家的 frpc：多家提供商可以同时在跑，
  /// 不能像以前那样一家登出就把所有家的隧道全部杀掉。
  Future<void> stopMatching(String keyPrefix) async {
    final matched = _processes.keys
        .where((key) => key.startsWith(keyPrefix))
        .toList();
    if (matched.isEmpty) return;
    for (final key in matched) {
      _processes.remove(key)?.kill(ProcessSignal.sigkill);
    }
    notifyListeners();
  }

  /// 停止全部隧道。
  Future<void> stopAll() async {
    for (final key in _processes.keys.toList()) {
      _processes[key]?.kill(ProcessSignal.sigkill);
    }
    _processes.clear();
    notifyListeners();
  }
}
