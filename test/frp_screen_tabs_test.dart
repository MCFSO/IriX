// FRP 页面「多家同时可用」的集成契约：
// 1. 顶部是横排切换条（不再有下拉框），五家提供商都排在同一行；
// 2. 切到另一家会创建该家的面板，已激活的面板不会被销毁
//    （IndexedStack 保留登录态、隧道列表与日志选中项）；
// 3. 每家面板各自渲染自己的登录入口，互不影响。

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:irix/l10n/app_localizations.dart';
import 'package:irix/screens/frp_screen.dart';
import 'package:irix/services/database_manager.dart';
import 'package:irix/services/frp_provider.dart';
import 'package:irix/widgets/frp_provider_switcher.dart';

void main() {
  late Directory tempDir;

  setUpAll(() async {
    // 临时目录里的 SQLite：避免 path_provider 平台通道，也不碰用户数据。
    tempDir = await Directory.systemTemp.createTemp('irix_frp_screen_test');
    await DatabaseManager.instance.init(
      dbPath: p.join(tempDir.path, 'test.db'),
      dataDir: tempDir.path,
    );
  });

  tearDownAll(() async {
    await DatabaseManager.instance.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  /// 真实异步环境里推进数据库读取与面板初次加载（不联网）。
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
  }

  Future<void> pumpFrpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const FrpScreen(),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
  }

  testWidgets('顶部是横排切换条，五家都在，且没有下拉框', (tester) async {
    await pumpFrpScreen(tester);

    expect(find.byType(FrpProviderSwitcher), findsOneWidget);
    // 旧的单提供商下拉切换入口已移除。
    expect(find.byType(DropdownButton<String>), findsNothing);

    for (final kind in FrpProviderKind.values) {
      expect(
        find.byKey(ValueKey('frp-tab-${kind.id}')),
        findsOneWidget,
        reason: '${kind.label} 应常驻切换条',
      );
    }
  });

  testWidgets('切换提供商时新建该家面板，已激活的面板保持存活', (tester) async {
    await pumpFrpScreen(tester);

    expect(find.byKey(const ValueKey('frp-pane-openfrp')), findsOneWidget);
    expect(find.byKey(const ValueKey('frp-pane-hayfrp')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('frp-tab-hayfrp')));
    await settle(tester);

    expect(find.byKey(const ValueKey('frp-pane-hayfrp')), findsOneWidget);
    // IndexedStack 保留状态：OpenFrp 面板没被销毁（非当前页被 Offstage 隐藏，
    // 所以 finder 要放宽 skipOffstage），正在跑的 frpc 不受影响。
    expect(
      find.byKey(const ValueKey('frp-pane-openfrp'), skipOffstage: false),
      findsOneWidget,
    );
  });
}
