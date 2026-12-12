// 关于分区测试：
// 1. 版本号 / 构建号取自 app_version.dart（与 OTA 检查同一个常量）；
// 2. 运行环境显示当前平台、架构与 Dart 版本；
// 3. 鸣谢列表覆盖主要开源项目（含必须署名的 Terracotta 与 frp）；
// 4. 设置分区里有「关于」入口。

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:irix/l10n/app_localizations.dart';
import 'package:irix/screens/settings_screen.dart';
import 'package:irix/services/app_version.dart';
import 'package:irix/services/update_service.dart';
import 'package:irix/widgets/about_section.dart';

void main() {
  /// 与组件内一致的平台显示名（专有名词，不走 l10n）。
  String platformLabel() => switch (Platform.operatingSystem) {
    'windows' => 'Windows',
    'linux' => 'Linux',
    'macos' => 'macOS',
    final other => other,
  };

  Future<void> pumpAbout(
    WidgetTester tester, {
    Future<String?> Function()? dataDirResolver,
  }) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: AboutSection(
              dataDirResolver: dataDirResolver ?? () async => 'D:/irix-data',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('显示应用名、版本号与构建号', (tester) async {
    await pumpAbout(tester);

    expect(find.text('IriX'), findsOneWidget);
    expect(find.text('Minecraft 服务器管理工具'), findsOneWidget);
    expect(find.text('版本 $kIrixAppVersionLabel'), findsOneWidget);
    expect(find.text('构建号 $kIrixAppBuildNumber'), findsOneWidget);
  });

  testWidgets('显示运行环境：平台、架构、Dart 版本与数据目录', (tester) async {
    await pumpAbout(tester, dataDirResolver: () async => 'D:/irix-data');

    expect(find.text('运行环境'), findsOneWidget);
    expect(find.text(platformLabel()), findsOneWidget);
    expect(find.text(UpdateService.archTag), findsOneWidget);
    // Dart 版本 chip（与组件里的取值方式一致：Platform.version 前两段）。
    final dartVersion = Platform.version.split(' ').take(2).join(' ');
    expect(find.text('Dart $dartVersion'), findsOneWidget);
    // 数据目录用于反馈问题时定位安装位置。
    expect(find.text('D:/irix-data'), findsOneWidget);
  });

  testWidgets('鸣谢列出主要开源项目与字体', (tester) async {
    await pumpAbout(tester);

    expect(find.text('鸣谢'), findsOneWidget);
    // 分组标题
    expect(find.text('界面与运行时'), findsOneWidget);
    expect(find.text('Rust 底层依赖'), findsOneWidget);
    expect(find.text('联机与内网穿透'), findsOneWidget);
    expect(find.text('第三方服务与 API'), findsOneWidget);
    expect(find.text('设计参考'), findsOneWidget);
    expect(find.text('内置字体'), findsOneWidget);

    // 必须署名的项目（AGPL IPC 例外与 frp 生态）
    expect(find.text('Flutter'), findsOneWidget);
    expect(find.text('Rust'), findsOneWidget);
    expect(find.text('Terracotta（陶瓦联机）by burningtnt'), findsOneWidget);
    expect(find.text('fatedier/frp'), findsOneWidget);
    expect(find.text('AGPL-3.0-or-later'), findsOneWidget);
    expect(find.text('MiSans（小米）'), findsOneWidget);
    expect(find.text('JetBrains Mono'), findsOneWidget);
  });

  testWidgets('提供检查更新、开源许可、项目主页与问题反馈入口', (tester) async {
    await pumpAbout(tester);

    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('开源许可'), findsOneWidget);
    expect(find.text('项目主页'), findsOneWidget);
    expect(find.text('问题反馈'), findsOneWidget);
  });

  testWidgets('数据目录取不到时该行不渲染', (tester) async {
    await pumpAbout(tester, dataDirResolver: () async => null);

    expect(find.byIcon(Icons.folder_outlined), findsNothing);
  });

  test('设置分区包含「关于」', () {
    final labels = SettingsSection.values.map((s) => s.label).toList();
    expect(labels, contains('关于'));
    expect(
      SettingsSection.values.last,
      SettingsSection.about,
      reason: '关于放在分区列表最后，和常见桌面应用的习惯一致',
    );
  });
}
