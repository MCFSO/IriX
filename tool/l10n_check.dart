// 多语言（l10n）一致性检查工具（纯 dart:io，无额外依赖）
//
// 事实来源：
//   l10n.yaml（模板 ARB、输出类名）
//   lib/l10n/app_zh.arb（模板，含 @key.placeholders 元数据）
//   lib/l10n/app_*.arb（其它语言）
//   lib/**/*.dart（`l.xxx` / `AppLocalizations.of(context).xxx` 的引用）
//
// 四条检查（前三条是错误，会以非零退出码结束，可直接当 CI 步骤）：
//   1. 各语言 ARB 的 key 集合必须与模板完全一致（漏翻 / 多出）；
//   2. 同一个 key 在各语言**消息文本里**出现的占位符必须与模板一致——gen-l10n 只用模板
//      的 @key.placeholders 声明类型，其它语言只要 `{name}` 对得上即可，因此这里比对
//      的是从文本里抽出来的参数名，而不是各语言的 @ 元数据（各语言不必重复声明）；
//   3. 代码里引用的 snake_case 标识符必须存在 —— 抓「删了文案但代码还在用」或
//      手写 key 打错字（生成后编译期才发现，跨语言的漏翻则永远发现不了）；
//   4. 未被任何代码引用的 key 只做提示（打印数量与前若干条），不算失败：
//      有些文案是按语言/平台分支取的，工具不做过度判断。
//
// 用法：
//   dart tool/l10n_check.dart            # 检查（等价于 check）
//   dart tool/l10n_check.dart check      # 同上
//   dart tool/l10n_check.dart unused     # 只列未被引用的 key（便于清理）

import 'dart:convert';
import 'dart:io';

const String _l10nDir = 'lib/l10n';
const String _libDir = 'lib';
const String _templateFile = 'app_zh.arb';

/// 已知的「非 UI 文案」前缀：不算未使用（设置项 key、日志 tag 等）。
const Set<String> _ignoreUnusedPrefixes = {};

void main(List<String> args) {
  final mode = args.isEmpty ? 'check' : args.first;
  if (mode == '-h' || mode == '--help') {
    stdout.writeln(
      '用法:\n'
      '  dart tool/l10n_check.dart [check|unused]',
    );
    exit(0);
  }

  final root = _repoRoot();
  final l10nDir = Directory('${root.path}/$_l10nDir');
  if (!l10nDir.existsSync()) {
    stderr.writeln('找不到 $_l10nDir');
    exit(1);
  }

  final arbFiles =
      l10nDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.arb'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (arbFiles.isEmpty) {
    stderr.writeln('$_l10nDir 下没有 .arb 文件');
    exit(1);
  }

  final locales = <String, _Arb>{};
  for (final file in arbFiles) {
    final name = file.uri.pathSegments.last;
    final locale = name.replaceAll('app_', '').replaceAll('.arb', '');
    locales[locale] = _Arb.parse(file);
  }

  if (!locales.containsKey('zh')) {
    stderr.writeln('缺少模板语言（$_templateFile）');
    exit(1);
  }
  final template = locales['zh']!;

  final codeUsage = _scanCodeUsage('${root.path}/$_libDir');

  final errors = <String>[];
  final warnings = <String>[];

  // 1) key 集合一致
  for (final entry in locales.entries) {
    final locale = entry.key;
    final arb = entry.value;
    if (identical(arb, template)) continue;
    final missing = template.keys.difference(arb.keys).toList()..sort();
    final extra = arb.keys.difference(template.keys).toList()..sort();
    for (final key in missing) {
      errors.add('[$locale] 缺少文案: $key（模板有，本语言没有 → 运行时会回落或直接崩）');
    }
    for (final key in extra) {
      errors.add('[$locale] 多出文案: $key（模板里没有这个 key）');
    }
  }

  // 2) 占位符一致（比对消息文本里实际出现的 {name}，而不是各语言的 @ 元数据）
  final templateKeys = template.keys.toList()..sort();
  for (final key in templateKeys) {
    final expected = template.argNames(key);
    if (expected.isEmpty) {
      // 模板里没有占位符时，别的语言文本里也不该冒出占位符。
    }
    for (final entry in locales.entries) {
      final locale = entry.key;
      if (locale == 'zh') continue;
      final arb = entry.value;
      if (!arb.keys.contains(key)) continue; // 已在第 1 条报过
      final actual = arb.argNames(key);
      if (!_sameSet(expected, actual)) {
        errors.add(
          '[$locale] $key 的占位符不一致: 模板 {${expected.join(', ')}}，'
          '本语言 {${actual.join(', ')}}',
        );
      }
    }
    // 模板自身：@key.placeholders 声明与实际文本对不上时提示（gen-l10n 以声明为准）。
    final declared =
        template.placeholders[key]?.keys.toSet() ?? const <String>{};
    if (!_sameSet(expected, declared)) {
      warnings.add(
        '[$_templateFile] $key 的 @placeholders 声明 {${declared.join(', ')}} '
        '与文本占位符 {${expected.join(', ')}} 不一致',
      );
    }
  }

  // 3) 代码引用的 key 必须存在（只看 snake_case，避免把 l.length 之类算进来）
  final allKeys = template.keys;
  final missingRefs = <String, Set<String>>{};
  for (final entry in codeUsage.byFile.entries) {
    for (final name in entry.value) {
      if (allKeys.contains(name)) continue;
      if (!name.contains('_')) continue;
      missingRefs.putIfAbsent(name, () => <String>{}).add(entry.key);
    }
  }
  for (final entry in missingRefs.entries) {
    errors.add('代码引用了不存在的文案: ${entry.key}（${entry.value.join(', ')}）');
  }

  // 4) 未使用的 key（提示）
  final used = codeUsage.all;
  final unused =
      allKeys
          .where((k) => !used.contains(k))
          .where((k) => !_ignoreUnusedPrefixes.any(k.startsWith))
          .toList()
        ..sort();

  if (mode == 'unused') {
    stdout.writeln('未被代码引用的文案（${unused.length} 个）:');
    for (final key in unused) {
      stdout.writeln('  - $key');
    }
    exit(0);
  }

  // 汇总
  stdout.writeln('=== 多语言一致性检查 ===');
  stdout.writeln('语言: ${locales.keys.join(', ')}');
  stdout.writeln('模板 key 数: ${allKeys.length}');
  for (final entry in locales.entries) {
    stdout.writeln('  ${entry.key}: ${entry.value.keys.length} 个 key');
  }
  stdout.writeln('代码引用 key 数: ${used.length}');
  stdout.writeln('未被引用: ${unused.length} 个（提示，不算失败）');
  if (unused.isNotEmpty) {
    final preview = unused.take(10).join(', ');
    stdout.writeln(
      '  前 10 个: $preview${unused.length > 10 ? ' …' : ''}'
      '（完整列表: dart tool/l10n_check.dart unused）',
    );
  }

  if (warnings.isNotEmpty) {
    stdout.writeln('\n提示:');
    for (final message in warnings) {
      stdout.writeln('  - $message');
    }
  }

  if (errors.isNotEmpty) {
    stderr.writeln('\n发现 ${errors.length} 个错误:');
    for (final message in errors) {
      stderr.writeln('  - $message');
    }
    exit(1);
  }
  stdout.writeln('\n全部通过。');
}

Directory _repoRoot() => File.fromUri(Platform.script).parent.parent;

bool _sameSet(Set<String> a, Set<String> b) {
  if (a.length != b.length) return false;
  for (final value in a) {
    if (!b.contains(value)) return false;
  }
  return true;
}

/// 解析后的 ARB：真实 key、占位符（name → type）、各 key 的消息文本。
class _Arb {
  _Arb._(this.keys, this.placeholders, this.messages);

  final Set<String> keys;

  /// key → (placeholder 名 → 类型)，只读模板里有意义的声明
  final Map<String, Map<String, String>> placeholders;

  /// key → 消息原文
  final Map<String, String> messages;

  /// 从消息文本里抽出的 ICU 参数名（`{name}`、`{name, plural, ...}`）。
  Set<String> argNames(String key) {
    final text = messages[key] ?? '';
    final names = <String>{};
    for (final match in RegExp(
      r'\{([A-Za-z_][A-Za-z0-9_]*)\s*[,}]',
    ).allMatches(text)) {
      names.add(match.group(1)!);
    }
    return names;
  }

  factory _Arb.parse(File file) {
    final raw = jsonDecode(file.readAsStringSync());
    if (raw is! Map) {
      throw FormatException('${file.path} 不是 JSON 对象');
    }
    final keys = <String>{};
    final placeholders = <String, Map<String, String>>{};
    final messages = <String, String>{};
    for (final entry in raw.entries) {
      final name = entry.key.toString();
      if (name.startsWith('@')) continue;
      keys.add(name);
      messages[name] = entry.value.toString();
      final meta = raw['@$name'];
      if (meta is Map && meta['placeholders'] is Map) {
        final map = <String, String>{};
        for (final ph in (meta['placeholders'] as Map).entries) {
          final spec = ph.value;
          map[ph.key.toString()] = spec is Map
              ? (spec['type']?.toString() ?? 'Object')
              : 'Object';
        }
        placeholders[name] = map;
      }
    }
    return _Arb._(keys, placeholders, messages);
  }
}

/// 代码里对文案的引用。
class _CodeUsage {
  _CodeUsage(this.byFile);

  /// 文件 → 引用到的标识符集合
  final Map<String, Set<String>> byFile;

  Set<String> get all => {for (final names in byFile.values) ...names};
}

/// 扫描 Dart 源码里的 `l.xxx` 与 `AppLocalizations.of(context).xxx`。
_CodeUsage _scanCodeUsage(String libPath) {
  final byFile = <String, Set<String>>{};
  final pattern = RegExp(
    r'(?:\bl\.|AppLocalizations\.of\(context\)\.)([A-Za-z][A-Za-z0-9_]*)',
  );
  for (final entity in Directory(libPath).listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    // 生成文件里全是 `String get xxx;`，不参与引用统计。
    if (entity.path.contains('/l10n/')) continue;
    final matches = pattern.allMatches(entity.readAsStringSync());
    if (matches.isEmpty) continue;
    final names = <String>{};
    for (final match in matches) {
      names.add(match.group(1)!);
    }
    byFile[entity.path.substring(libPath.length + 1)] = names;
  }
  return _CodeUsage(byFile);
}
