// 架构图生成器（纯 dart:io，无额外依赖）
//
// 这个仓库的架构图**不手写**：手写图必然和代码漂移，维护成本比收益高。
// 本工具从代码里推导两张 Mermaid 图 + 两张表，CI 校验文件是否过期：
//
//   dart tool/architecture_diagram.dart          # 重新生成 docs/architecture.md
//   dart tool/architecture_diagram.dart check    # 校验是否与代码一致（CI 用）
//
// 事实来源（全部是代码本身，无人工节点清单）：
//   rust/Cargo.toml + rust/*/Cargo.toml   workspace 成员、crate 依赖、crate-type
//   lib/services/*_ffi.dart              openRustLibrary('x') → 绑定的是哪个 Rust 库
//   lib/services/**/*.dart               import 关系、sqflite / Process.start / WebSocket 用法
//   lib/screens/*.dart                   页面 → 服务 的引用关系
//   lib/**/ 里出现的 https:// 字面量      外部集成点（只统计真正用 HTTP 层发请求的文件）
//   lib/l10n/*.arb                       多语言规模（横切能力节点）
//
// 输出顺序完全排序，因此同一份代码永远生成同一份文件（CI 才能做一致性校验）。

import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final mode = args.isEmpty ? 'write' : args.first;
  if (mode == '-h' || mode == '--help') {
    stdout.writeln(
      '用法:\n'
      '  dart tool/architecture_diagram.dart [write|check]',
    );
    exit(0);
  }

  final root = File.fromUri(Platform.script).parent.parent;
  final target = File('${root.path}/docs/architecture.md');
  final generated = _generate(root);

  if (mode == 'check') {
    if (!target.existsSync()) {
      stderr.writeln(
        '${target.path} 不存在，请运行 dart tool/architecture_diagram.dart',
      );
      exit(1);
    }
    if (target.readAsStringSync() != generated) {
      stderr.writeln(
        '架构图已过期（docs/architecture.md 与代码不一致）。\n'
        '请运行：dart tool/architecture_diagram.dart',
      );
      exit(1);
    }
    stdout.writeln('架构图与代码一致。');
    exit(0);
  }

  if (mode != 'write') {
    stderr.writeln('未知子命令: $mode');
    exit(64);
  }
  target.parent.createSync(recursive: true);
  target.writeAsStringSync(generated);
  stdout.writeln('已生成 ${target.path}');
}

// ==== 数据模型 ====

class _Crate {
  _Crate(this.name, this.dirName, this.cdylib, this.deps);

  /// 包名（`xmc_backup`）
  final String name;

  /// workspace 成员目录名（`backup`）
  final String dirName;

  /// 是否产出动态库（crate-type 含 cdylib）
  final bool cdylib;

  /// 依赖到的其它 workspace crate 包名
  final Set<String> deps;

  String get shortName => name.replaceFirst('xmc_', '');

  String get dylibBase => 'xmc_$dirName';
}

class _ServiceInfo {
  _ServiceInfo(this.path);

  /// 相对 lib/ 的路径，例如 `services/backup_manager.dart`
  final String path;

  String get baseName => path.split('/').last.replaceAll('.dart', '');

  /// 绑定的 Rust crate 目录名（`backup`），来自 openRustLibrary('backup')
  final Set<String> bindings = <String>{};

  /// 直接用到的 Rust 库（HTTP/下载 等非 *_ffi.dart 封装）
  final Set<String> libs = <String>{};

  bool usesSqlite = false;
  bool usesProcess = false;
  bool usesWebSocket = false;

  /// 文件里出现的外部主机 → 协议
  final Map<String, String> hosts = <String, String>{};

  /// 被哪些页面引用
  final Set<String> screens = <String>{};
}

// ==== 生成 ====

String _generate(Directory root) {
  final crates = _readCrates(root);
  final ffiBindingToCrate = _readFfiBindings(root, crates);
  final services = _readServices(root, crates, ffiBindingToCrate);
  final l10n = _readL10n(root);

  final buffer = StringBuffer()
    ..writeln('<!-- 本文件由 `dart tool/architecture_diagram.dart` 自动生成，请勿手改。 -->')
    ..writeln('<!-- 结构变了就跑一次生成器；CI 会校验本文件与代码一致。 -->')
    ..writeln()
    ..writeln('# 架构图（自动生成）')
    ..writeln()
    ..writeln(
      '> 图的唯一事实来源是代码本身：`rust/Cargo.toml` 的 workspace 成员与各 crate 的依赖、'
      '`lib/services/*_ffi.dart` 里的 `openRustLibrary(...)`、`lib/**` 的 import 关系、'
      '以及代码里出现的 URL 字面量。**没有任何人工维护的节点清单**，改代码 → 重新生成即可。',
    )
    ..writeln('>')
    ..writeln(
      '> 重新生成：`dart tool/architecture_diagram.dart`　校验：`dart tool/architecture_diagram.dart check`',
    )
    ..writeln()
    ..writeln('## 图例')
    ..writeln()
    ..writeln('| 写法 | 含义 |')
    ..writeln('| --- | --- |')
    ..writeln('| `A --> B` | 同步调用（函数调用 / FFI 调用 / HTTP 请求） |')
    ..writeln('| `A -.-> B` | 横切依赖（编译期或运行时注入，不参与调用链） |')
    ..writeln('| 边上的文字 | 协议或契约：`FFI`、`HTTPS`、`WSS`、`SQL`、`stdin/stdout` |')
    ..writeln('| `[( )]` | 数据落点（本地文件 / 数据库 / 远端存储） |')
    ..writeln();

  // --- 图 1：Rust workspace 依赖 ---
  buffer
    ..writeln('## 1. Rust workspace 依赖关系')
    ..writeln()
    ..writeln(
      '按 dependency 特征自动分组（`ureq/rustls` → 传输，`zip/sha2/mysql/milvus` → 存储，'
      '`ring` → 密码学，其余 → 编解码与基础层）。方括号内是产物类型。',
    )
    ..writeln()
    ..writeln('```mermaid')
    ..writeln('flowchart LR');
  _writeRustGraph(buffer, crates);
  buffer
    ..writeln('```')
    ..writeln();

  // --- 图 2：Dart ⇄ Rust ⇄ 外部 ---
  buffer
    ..writeln('## 2. 运行时边界：Dart ⇄ Rust ⇄ 外部')
    ..writeln()
    ..writeln(
      '上半部分是 Flutter 侧，`FFI` 边跨过的就是原生边界（每条边都标了它真正落到哪个 '
      '`xmc_*` 动态库）；外部主机由代码里的 URL 字面量推导，协议按 scheme 判定。',
    )
    ..writeln()
    ..writeln('```mermaid')
    ..writeln('flowchart TB');
  _writeRuntimeGraph(buffer, services, crates, l10n);
  buffer
    ..writeln('```')
    ..writeln();

  // --- 表 1：crate → 产物 → 绑定 → 使用方 ---
  buffer
    ..writeln('## 3. Rust 模块清单')
    ..writeln()
    ..writeln('| crate | 产物 | Dart 绑定 | 直接使用它的 Dart 服务 |')
    ..writeln('| --- | --- | --- | --- |');
  final sortedCrates = crates.values.toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  for (final crate in sortedCrates) {
    final binding =
        ffiBindingToCrate.entries
            .where((e) => e.value == crate.dirName)
            .map((e) => '`${e.key.split('/').last}`')
            .toList()
          ..sort();
    final bindingText = binding.toSet().join('、');
    final users =
        services.values
            .where(
              (s) =>
                  s.bindings.contains(crate.dirName) ||
                  s.libs.contains(crate.dirName),
            )
            .map((s) => s.baseName)
            .toList()
          ..sort();
    final userText = users.isEmpty
        ? '—'
        : (users.length <= 3
              ? users.map((u) => '`$u`').join('、')
              : '`${users.first}` 等 ${users.length} 个');
    buffer.writeln(
      '| ${crate.name} | ${crate.cdylib ? '动态库 `${crate.dylibBase}`' : '静态库（rlib）'} '
      '| ${bindingText.isEmpty ? '—' : bindingText} | $userText |',
    );
  }
  buffer.writeln();

  // --- 表 2：多语言 ---
  buffer
    ..writeln('## 4. 多语言（横切能力）')
    ..writeln()
    ..writeln('| 项 | 值 |')
    ..writeln('| --- | --- |')
    ..writeln('| 语言 | ${l10n.locales.join(' / ')} |')
    ..writeln('| 模板 | `${l10n.template}` |')
    ..writeln('| 文案 key 总数 | ${l10n.keys} |')
    ..writeln('| 代码引用到的 key | ${l10n.referenced} |')
    ..writeln(
      '| 暂未被引用 | ${l10n.unused}（`dart tool/l10n_check.dart unused` 可列出） |',
    )
    ..writeln('| 一致性校验 | `dart tool/l10n_check.dart`（CI 步骤） |')
    ..writeln()
    ..writeln('详见 [localization.md](localization.md)。');

  return buffer.toString();
}

/// 图 1：crate → crate 的真实依赖边。
void _writeRustGraph(StringBuffer buffer, Map<String, _Crate> crates) {
  final groups = <String, List<_Crate>>{};
  for (final crate in crates.values) {
    groups.putIfAbsent(_categoryOf(crate), () => <_Crate>[]).add(crate);
  }
  final groupNames = groups.keys.toList()..sort();
  final nodeId = <String, String>{};
  var groupIndex = 0;
  for (final group in groupNames) {
    final members = groups[group]!..sort((a, b) => a.name.compareTo(b.name));
    // 组的 Mermaid id 用序号，避免中文/符号被压成同一个 id（会让 subgraph 合并）。
    buffer.writeln('  subgraph g$groupIndex["$group"]');
    buffer.writeln('    direction TB');
    for (final crate in members) {
      nodeId[crate.name] = 'rust_${_id(crate.dirName)}';
      final shape = crate.cdylib
          ? '["${crate.name}<br/>dylib"]'
          : '["${crate.name}<br/>rlib"]';
      buffer.writeln('    ${nodeId[crate.name]}$shape');
    }
    buffer.writeln('  end');
    groupIndex++;
  }
  final edges = <String>{};
  for (final crate in crates.values) {
    for (final dep in crate.deps) {
      final from = nodeId[crate.name];
      final to = nodeId[dep];
      if (from == null || to == null) continue;
      edges.add('  $from --> $to');
    }
  }
  final sorted = edges.toList()..sort();
  buffer.writeln(sorted.join('\n'));
}

/// 图 2：页面 → 服务组 → (FFI / 外部主机 / 本地存储 / 子进程)，外加横切的多语言。
///
/// 服务按文件名前缀聚合（`frp_*` / `terracotta_*` / `node_*` …），否则几十个文件
/// 平铺成一张图会变成毛线球；聚合规则是「前缀出现 ≥2 次才聚合」，仍然完全由文件名推导。
void _writeRuntimeGraph(
  StringBuffer buffer,
  Map<String, _ServiceInfo> services,
  Map<String, _Crate> crates,
  _L10nInfo l10n,
) {
  final relevant = services.values
      .where(
        (s) =>
            s.bindings.isNotEmpty ||
            s.libs.isNotEmpty ||
            s.hosts.isNotEmpty ||
            s.usesProcess ||
            s.usesSqlite && s.screens.isNotEmpty,
      )
      .toList();

  // 前缀分组
  final prefixCount = <String, int>{};
  for (final service in relevant) {
    final prefix = service.baseName.split('_').first;
    prefixCount[prefix] = (prefixCount[prefix] ?? 0) + 1;
  }
  String groupKeyOf(_ServiceInfo s) {
    final prefix = s.baseName.split('_').first;
    return (prefixCount[prefix] ?? 0) >= 2 ? prefix : s.baseName;
  }

  final groups = <String, _ServiceGroup>{};
  for (final service in relevant) {
    groups.putIfAbsent(groupKeyOf(service), () => _ServiceGroup()).add(service);
  }
  final groupNames = groups.keys.toList()..sort();

  buffer.writeln('  subgraph flutter["Flutter（Dart）"]');
  buffer.writeln('    direction TB');
  buffer.writeln('    ui["lib/screens/*<br/>页面层"]');
  for (final name in groupNames) {
    final group = groups[name]!;
    final label = group.members.length > 1
        ? '$name<br/>${group.members.length} 个服务'
        : name;
    buffer.writeln('    svc_${_id(name)}["$label"]');
  }
  buffer.writeln('  end');

  final usedCrates = <String, _Crate>{};
  for (final group in groups.values) {
    for (final lib in {...group.bindings, ...group.libs}) {
      final crate = crates['xmc_$lib'];
      if (crate != null) usedCrates[crate.dirName] = crate;
    }
  }
  buffer.writeln('  subgraph native["Rust（FFI 动态库）"]');
  buffer.writeln('    direction TB');
  for (final crate
      in (usedCrates.values.toList()
        ..sort((a, b) => a.name.compareTo(b.name)))) {
    buffer.writeln('    rust2_${_id(crate.dirName)}[["${crate.dylibBase}"]]');
  }
  buffer.writeln('  end');

  final hosts = <String, String>{};
  for (final group in groups.values) {
    hosts.addAll(group.hosts);
  }
  final hasSqlite = groups.values.any((g) => g.usesSqlite);
  final hasProcess = groups.values.any((g) => g.usesProcess);

  if (hosts.isNotEmpty || hasSqlite || hasProcess) {
    buffer.writeln('  subgraph external["外部 / 本机资源"]');
    buffer.writeln('    direction TB');
    if (hasSqlite) {
      buffer.writeln('    store_sqlite[("SQLite<br/>实例 / 节点 / 设置")]');
    }
    if (hasProcess) {
      buffer.writeln('    proc_child["本机子进程<br/>java / adb / frpc / 联机核心"]');
    }
    for (final host in (hosts.keys.toList()..sort())) {
      buffer.writeln('    ext_${_id(host)}["$host"]');
    }
    buffer.writeln('  end');
  }

  buffer.writeln(
    '  l10n["AppLocalizations<br/>${l10n.locales.join(" / ")} · ${l10n.keys} keys<br/>（gen-l10n 生成）"]',
  );

  final edges = <String>{};
  for (final name in groupNames) {
    final group = groups[name]!;
    final id = 'svc_${_id(name)}';
    if (group.screens.isNotEmpty) edges.add('  ui --> $id');
    for (final lib in {...group.bindings, ...group.libs}) {
      if (!usedCrates.values.any((c) => c.dirName == lib)) continue;
      edges.add('  $id -->|FFI| rust2_${_id(lib)}');
    }
    if (group.usesSqlite) edges.add('  $id -->|SQL| store_sqlite');
    if (group.usesProcess) edges.add('  $id -->|stdin/stdout| proc_child');
    final byProtocol = <String, List<String>>{};
    group.hosts.forEach((host, protocol) {
      byProtocol.putIfAbsent(protocol, () => <String>[]).add(host);
    });
    byProtocol.forEach((protocol, hostList) {
      hostList.sort();
      for (final host in hostList) {
        edges.add('  $id -->|$protocol| ext_${_id(host)}');
      }
    });
  }
  edges.add('  ui -.->|l10n| l10n');
  final sorted = edges.toList()..sort();
  buffer.writeln(sorted.join('\n'));
}

/// 一个服务聚合组（同一前缀的若干服务文件）。
class _ServiceGroup {
  final List<_ServiceInfo> members = <_ServiceInfo>[];
  final Set<String> bindings = <String>{};
  final Set<String> libs = <String>{};
  final Map<String, String> hosts = <String, String>{};
  final Set<String> screens = <String>{};
  bool usesSqlite = false;
  bool usesProcess = false;

  void add(_ServiceInfo service) {
    members.add(service);
    bindings.addAll(service.bindings);
    libs.addAll(service.libs);
    hosts.addAll(service.hosts);
    screens.addAll(service.screens);
    usesSqlite |= service.usesSqlite;
    usesProcess |= service.usesProcess;
  }
}

/// 按依赖特征自动归类（只用 Cargo.toml 里真实出现的依赖名）。
String _categoryOf(_Crate crate) {
  const transfer = {'ureq', 'rustls', 'hyper'};
  const storage = {
    'zip',
    'flate2',
    'crc32fast',
    'sha2',
    'mysql',
    'postgres',
    'redis',
    'milvus-sdk-rust',
    'rusqlite',
    'walkdir',
  };
  const crypto = {'ring', 'ed25519-dalek', 'p256'};
  if (crate.deps.any(crypto.contains)) return '密码学';
  if (crate.deps.any(transfer.contains)) return '传输 / 网络';
  if (crate.deps.any(storage.contains)) return '存储 / 压缩';
  return '编解码 / 基础层';
}

String _id(String raw) => raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '_');

/// 导入语句的文件名 → 它绑定的 Rust crate 目录名（跨目录导入也能对上）。
String? _crateForBindingFile(
  String baseName,
  Map<String, String> bindingToCrate,
) {
  for (final entry in bindingToCrate.entries) {
    if (entry.key.split('/').last == baseName) return entry.value;
  }
  return null;
}

/// 只接受干净的域名/点分 IP（去掉 URL 里被正则一起吞进来的中文标点等噪声）。
bool _isPlainHost(String host) {
  if (host.isEmpty || host == 'localhost') return false;
  if (!RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(host)) return false;
  if (host.contains('..') || host.startsWith('.') || host.endsWith('.')) {
    return false;
  }
  // 至少一个点（排除 `https://http` 这类匹配残渣），或本机回环。
  return host == '127.0.0.1' || host.contains('.');
}

// ==== 读取代码 ====

Map<String, _Crate> _readCrates(Directory root) {
  final workspace = File('${root.path}/rust/Cargo.toml').readAsStringSync();
  final membersBlock =
      RegExp(r'members\s*=\s*\[([\s\S]*?)\]').firstMatch(workspace)?.group(1) ??
      '';
  final members = RegExp(
    r'"([^"]+)"',
  ).allMatches(membersBlock).map((m) => m.group(1)!).toList();

  final crates = <String, _Crate>{};
  for (final member in members) {
    final file = File('${root.path}/rust/$member/Cargo.toml');
    if (!file.existsSync()) continue;
    final text = file.readAsStringSync();
    final name =
        RegExp(
          r'^name\s*=\s*"([^"]+)"',
          multiLine: true,
        ).firstMatch(text)?.group(1) ??
        member;
    final cdylib =
        RegExp(
          r'crate-type\s*=\s*\[([^\]]*)\]',
        ).firstMatch(text)?.group(1)?.contains('cdylib') ??
        false;
    // 收集依赖名（含 workspace 内 `xmc_*` 与外部 crate），只看依赖小节里的行。
    // 图 1 的边会自然过滤掉非 workspace 成员；外部依赖名用于自动归类。
    final deps = <String>{};
    var inDeps = false;
    for (final line in const LineSplitter().convert(text)) {
      final trimmed = line.trim();
      if (trimmed.startsWith('[')) {
        inDeps = trimmed.contains('dependencies');
        continue;
      }
      if (!inDeps) continue;
      final match = RegExp(r'^([A-Za-z0-9_-]+)\s*=').firstMatch(trimmed);
      if (match != null) deps.add(match.group(1)!);
    }
    deps.remove(name);
    crates[name] = _Crate(name, member, cdylib, deps);
  }
  return crates;
}

/// `lib/services/*.dart` 里 `openRustLibrary('x')` → 绑定的 crate 目录名。
///
/// 不限定文件名必须叫 `*_ffi.dart`：`downloader.dart`、`jar_metadata_service.dart`
/// 也直接开库；调用可能跨行（带 `notFoundHint`），所以按跨行空白做匹配。
Map<String, String> _readFfiBindings(
  Directory root,
  Map<String, _Crate> crates,
) {
  final result = <String, String>{};
  final dir = Directory('${root.path}/lib/services');
  if (!dir.existsSync()) return result;
  final pattern = RegExp(
    r"openRustLibrary\(\s*'([a-z0-9_]+)'",
    multiLine: true,
  );
  for (final file in dir.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    if (file.path.endsWith('rust_lib.dart')) continue; // 通用加载器本身
    final match = pattern.firstMatch(file.readAsStringSync());
    if (match == null) continue;
    final binding = match.group(1)!;
    if (!crates.containsKey('xmc_$binding')) continue;
    final relative = file.path
        .substring('${root.path}/lib/services/'.length)
        .replaceAll(r'\', '/');
    result[relative] = binding;
  }
  return result;
}

Map<String, _ServiceInfo> _readServices(
  Directory root,
  Map<String, _Crate> crates,
  Map<String, String> ffiBindingToCrate,
) {
  final services = <String, _ServiceInfo>{};
  final servicesDir = Directory('${root.path}/lib/services');
  if (!servicesDir.existsSync()) return services;

  for (final file in servicesDir.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    if (file.path.endsWith('_ffi.dart')) continue;
    final relative = file.path
        .substring('${root.path}/lib/'.length)
        .replaceAll(r'\', '/');
    final text = file.readAsStringSync();
    final info = _ServiceInfo(relative);

    for (final match in RegExp(r"import\s+'([^']+)'").allMatches(text)) {
      final imported = match.group(1)!;
      final base = imported.split('/').last;
      final crate = _crateForBindingFile(base, ffiBindingToCrate);
      if (crate != null) info.bindings.add(crate);
      if (base == 'http_ffi.dart') info.libs.add('http_client');
      if (base == 'downloader.dart') info.libs.add('downloader');
    }

    info.usesSqlite =
        RegExp(r"import\s+'[^']*database_manager\.dart'").hasMatch(text) ||
        RegExp(r"import\s+'package:sqflite").hasMatch(text) ||
        RegExp(r'DatabaseManager\.instance\.').hasMatch(text);
    info.usesProcess = RegExp(r'Process\.(start|run)\(').hasMatch(text);
    info.usesWebSocket = text.contains('WebSocket.connect');

    // 只统计真正用 HTTP 层发请求的文件里的 URL，且跳过注释行——
    // 否则文档链接（papermc/modrinth docs、github 仓库页）会被误当成运行时依赖。
    final usesHttp =
        info.libs.contains('http_client') ||
        info.libs.contains('downloader') ||
        text.contains('HttpFfiService') ||
        text.contains('Downloader()');
    if (usesHttp) {
      for (final line in const LineSplitter().convert(text)) {
        final trimmed = line.trimLeft();
        if (trimmed.startsWith('//') || trimmed.startsWith('*')) continue;
        for (final match in RegExp(
          r'''(?:https?|wss?)://[^\s'"<>()，。：；、）]+''',
        ).allMatches(line)) {
          final raw = match.group(0)!;
          if (raw.contains(r'$')) continue; // 字符串插值拼出来的地址
          final uri = Uri.tryParse(raw);
          if (uri == null) continue;
          final host = uri.host;
          if (!_isPlainHost(host)) continue;
          final protocol = switch (uri.scheme) {
            'wss' => 'WSS',
            'ws' => 'WS',
            _ => host == '127.0.0.1' ? '本地 HTTP' : 'HTTPS',
          };
          info.hosts[host] = protocol;
        }
      }
    }
    services[relative] = info;
  }

  // 页面 → 服务 的引用
  final screensDir = Directory('${root.path}/lib/screens');
  if (screensDir.existsSync()) {
    for (final file in screensDir.listSync().whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      if (file.path.contains('/l10n/')) continue;
      final text = file.readAsStringSync();
      for (final match in RegExp(
        r"(?:import\s+|part\s+)'([^']*services/[^']+\.dart)'",
      ).allMatches(text)) {
        final base = match.group(1)!.split('/').last;
        for (final service in services.values) {
          if (service.path.split('/').last == base) {
            service.screens.add(file.uri.pathSegments.last);
          }
        }
      }
    }
  }
  return services;
}

class _L10nInfo {
  _L10nInfo(
    this.locales,
    this.template,
    this.keys,
    this.referenced,
    this.unused,
  );

  final List<String> locales;
  final String template;
  final int keys;
  final int referenced;
  final int unused;
}

_L10nInfo _readL10n(Directory root) {
  final dir = Directory('${root.path}/lib/l10n');
  if (!dir.existsSync()) {
    return _L10nInfo(const [], '—', 0, 0, 0);
  }
  final arbFiles =
      dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.arb'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final locales = arbFiles
      .map(
        (f) => f.uri.pathSegments.last
            .replaceAll('app_', '')
            .replaceAll('.arb', ''),
      )
      .toList();
  Set<String> keysOf(File f) {
    final raw = jsonDecode(f.readAsStringSync());
    if (raw is! Map) return <String>{};
    return raw.keys
        .map((k) => k.toString())
        .where((k) => !k.startsWith('@'))
        .toSet();
  }

  final templateFile = arbFiles.firstWhere(
    (f) => f.path.endsWith('app_zh.arb'),
    orElse: () => arbFiles.first,
  );
  final keys = keysOf(templateFile);

  // 代码引用：`l.xxx` / `AppLocalizations.of(...).xxx`
  final referenced = <String>{};
  final pattern = RegExp(
    r'(?:\bl\??\.|AppLocalizations\.of\([^)]*\)\??\.)([A-Za-z][A-Za-z0-9_]*)',
  );
  for (final entity in Directory(
    '${root.path}/lib',
  ).listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    if (entity.path.contains('/l10n/')) continue;
    for (final match in pattern.allMatches(entity.readAsStringSync())) {
      referenced.add(match.group(1)!);
    }
  }
  final unused = keys.where((k) => !referenced.contains(k)).length;
  return _L10nInfo(
    locales,
    templateFile.uri.pathSegments.last,
    keys.length,
    keys.where(referenced.contains).length,
    unused,
  );
}
