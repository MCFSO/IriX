# 多语言（l10n / i18n）实现说明

IriX 的界面文案全部走 Flutter 官方的 `gen-l10n`（ARB → 生成的 `AppLocalizations`），
**没有任何硬编码中文/英文在 widget 里**。当前规模：**2 种语言（`zh` 模板 / `en`）×
1607 条文案**，代码引用 1578 条。

本文讲四件事：怎么组织、怎么加文案、怎么被自动检查、以及历史上踩过的坑（2026-11 这轮就
一次性修掉了 35 条「占位符丢失」的文案）。

---

## 1. 文件与数据流

```
lib/l10n/
├── app_zh.arb                     ← 模板（事实来源：key、占位符类型、description）
├── app_en.arb                     ← 英文（key 必须与模板一致）
├── app_localizations.dart         ← 生成，勿手改
├── app_localizations_zh.dart      ← 生成，勿手改
└── app_localizations_en.dart      ← 生成，勿手改
l10n.yaml                          ← gen-l10n 配置（模板文件、输出类名、nullable-getter: false）
```

```
ARB（zh/en） --flutter gen-l10n--> AppLocalizations（抽象类 + 两个实现）
                                        │
                    LocaleSettings（settings 表持久化）─┐
                                                        ▼
                        main.dart：MaterialApp.locale / supportedLocales / localizationsDelegates
                                                        │
                                             `final l = AppLocalizations.of(context);`
                                                        ▼
                                                  各页面/组件
```

- **`l10n.yaml` 关键项**：`template-arb-file: app_zh.arb`、`output-class: AppLocalizations`、
  `nullable-getter: false`（因此 `AppLocalizations.of(context)` 返回非空，调用处不用 `!`）。
- **语言选择**：`LocaleSettings`（`lib/services/locale_settings.dart`）三档——跟随系统 / 中文 /
  英文，落库在 settings 表；`main.dart` 用 `Consumer<LocaleSettings>` 重建 `MaterialApp`，
  切换语言立即生效、无需重启。
- **字体**：与语言解耦，见 `FontSettings`（UI 默认 MiSans、终端 JetBrains Mono、点阵 Fusion Pixel）。

## 2. 写法规范

| 约定 | 说明 |
| --- | --- |
| key 命名 | `前缀_驼峰`，前缀按模块：`instanceDetail_`、`node_`、`multiplayer_`、`common_` … |
| 模板必须有 `@key.description` | 说明这条文案出现在哪里，方便翻译与排查 |
| 占位符只在模板声明类型 | `@key.placeholders = { "url": { "type": "String" } }`；其它语言**不用**重复声明，正文里写 `{url}` 即可 |
| 类型选择 | 数字用 `int`/`double`（生成 `int`/`double` 形参），其余用 `String`；动态对象用 `Object` |
| 富文本 | 需要换行的用 `\n`，需要强调的用 Markdown（部分页面用 `flutter_markdown_plus` 渲染） |
| 不写死文案 | 组件里禁止裸中文字符串；`SnackBar`/`Dialog`/`tooltip` 一律走 `l.*` |

## 3. 加一条文案（三步）

```bash
# 1. 模板加「正文 + @元数据」（占位符要写类型）
#    编辑 lib/l10n/app_zh.arb
# 2. 其它语言加同 key 的正文（占位符名字必须一致，不需要 @ 块）
#    编辑 lib/l10n/app_en.arb
# 3. 重新生成 + 自检
flutter gen-l10n
dart tool/l10n_check.dart
```

生成后在代码里用 `l.<key>`；跨语言漏翻、占位符写错都会被第 4 节的工具和 CI 拦住。

## 4. 自动校验：`tool/l10n_check.dart`

纯 `dart:io`、无依赖，CI 步骤名为 **“Verify localization ARB files are consistent”**。

```bash
dart tool/l10n_check.dart          # 检查（等价于 check）
dart tool/l10n_check.dart unused   # 只列未被代码引用的 key
```

四条检查：

| # | 检查 | 失败后果 |
| --- | --- | --- |
| 1 | 各语言 ARB 的 key 集合与模板完全一致 | 退出码 1（漏翻/多出的 key 直接点名） |
| 2 | 同一 key 在**消息文本里**的 `{占位符}` 与模板一致 | 退出码 1（英文少写/多写占位符，运行时会渲染出 `{xxx}` 或丢掉数据） |
| 3 | 代码里引用的 `l.xxx` 必须存在（只查 snake_case，避免误报 `l.length`） | 退出码 1（删了文案但代码还在用、手写 key 打错字） |
| 4 | 未被引用的 key 只提示数量与前 10 条 | 不算失败（有些文案按语言/平台分支取用） |

第 2 条刻意**比对正文而不是比对 `@` 元数据**：`gen-l10n` 只用模板的 `@placeholders`
决定 Dart 形参类型，其它语言只要正文里的 `{name}` 对得上即可——拿 `@` 元数据做跨语言
比对会产出 19 条假错误（历史上真的踩过）。同时工具会额外提示模板自身「`@` 声明与正文
不一致」的情况。

## 5. 这轮订正了什么（真实缺陷）

工具第一次跑就抓出两类**用户在界面上真能看到**的问题，均已修复：

### 5.1 文案丢了占位符（35 条，zh/en 各一套）

`@` 元数据声明了参数、正文里却没有 `{name}`，于是生成的代码是「有形参但不用」，
界面上直接露出空格与断句。典型：

| key | 修前（实际渲染） | 修后 |
| --- | --- | --- |
| `instanceDetail_selectedCount` | `已选择  /  项` | `已选择 {selected} / {total} 项` |
| `nodeDetail_onlineWithAddr` | `节点在线 ·  ` | `节点在线 · {address}` |
| `nodeDetail_jdkInstalled` | `JDK  安装完成` | `JDK {major} 安装完成` |
| `nodeDetail_daemonListLine` | ` ·  · ` | `{status} · {version} · {ip}:{port}` |
| `nodeDetail_notLocalAddress` | `「」不是本地地址…` | `「{name}」不是本地地址…` |

完整 35 条的分布：`nodeDetail_*` 24 条、`nbt_*` 5 条、`configEditor_*` 2 条、
`instanceDetail_*` 4 条。

### 5.2 模板缺 `@placeholders` 声明（16 条 + 4 条补漏）

正文用了 `{name}` 但模板没声明类型（`gen-l10n` 能靠正文兜底生成 `Object` 形参，所以一直
没报错）。现在补齐为显式声明，保证形参类型稳定、翻译端有据可依。

### 5.3 为什么之前没发现

- Dart 编译只校验「模板 → 生成类」的签名一致性，**不会校验正文里有没有用到占位符**；
- 英文侧没有 `@` 声明，跨语言比对若不看正文就必然误报（见第 4 节）；
- 这些文案大多在「异常路径」与「节点详情」里，日常点不到。

## 6. 常见坑

1. **ICU 转义**：正文里要显示字面量 `{`/`}` 时用单引号包裹（`'{'`），否则会被当成占位符。
2. **复数**：需要复数形式时写 ICU `plural`（`{count, plural, =0{...} other{...}}`），
   模板里同时声明 `"type": "int"`。
3. **生成文件不要手改**：`app_localizations*.dart` 会在下次 `gen-l10n` 时被覆盖；
   要改就改 ARB。
4. **测试里要挂 delegates**：widget 测试用 `MaterialApp(localizationsDelegates: [AppLocalizations.delegate, GlobalMaterialLocalizations.delegate, …], supportedLocales: AppLocalizations.supportedLocales)`，
   否则 `AppLocalizations.of(context)` 抛异常。
5. **新增语言**：加 `lib/l10n/app_<code>.arb` → `main.dart` 的 `supportedLocales` 加 locale →
   `LocaleSettings`（`AppLanguage` 枚举 + `options` + 设置页选项）同步 → 跑一次
   `dart tool/l10n_check.dart`（key 集合必须与模板完全一致，否则 CI 直接红）。
6. **`nullable-getter: false`**：`AppLocalizations.of(context)` 直接可用，不要写 `!`；
   但也意味着**组件树里必须有 `MaterialApp`/`Localizations` 祖先**。

## 7. 与其他模块的关系

- 架构图（[architecture.md](architecture.md)）里 `l10n` 是一张横切节点，连边是
  `ui -.-> l10n`；其规模数字（语言数 / key 数 / 未引用数）由
  `tool/architecture_diagram.dart` 自动统计，所以本文件的数字会随代码变化。
- 与「实例联机」「插件」等模块无关：它们只是文案使用方。
