// 设置 → 实验室：性能监测器实验开关的界面与 SQLite 持久化测试。

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irix/l10n/app_localizations.dart';
import 'package:irix/screens/settings_screen.dart';
import 'package:irix/services/database_manager.dart';
import 'package:irix/services/font_settings.dart';
import 'package:irix/services/locale_settings.dart';
import 'package:irix/services/performance_monitor/performance_monitor_settings.dart';
import 'package:irix/services/settings_repository.dart';
import 'package:irix/state/app_state.dart';
import 'package:irix/state/cluster_state.dart';
import 'package:irix/state/node_state.dart';
import 'package:irix/utils/apple_widgets.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('irix_perf_settings');
    await DatabaseManager.instance.init(
      dbPath: p.join(tempDir.path, 'test.db'),
      dataDir: tempDir.path,
    );
    await SettingsRepository.instance.setBoolInt(
      PerformanceMonitorSettings.settingKey,
      false,
    );
    await PerformanceMonitorSettings.instance.ensureLoaded();
  });

  tearDownAll(() async {
    await DatabaseManager.instance.close();
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  testWidgets('实验室分区展示并持久化性能监测器开关', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppState()),
          ChangeNotifierProvider(create: (_) => NodeState()),
          ChangeNotifierProvider(create: (_) => ClusterState()),
          ChangeNotifierProvider(create: (_) => FontSettings.instance),
          ChangeNotifierProvider(create: (_) => LocaleSettings.instance),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SettingsScreen(initialSection: SettingsSection.labs),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('实验室'), findsWidgets);
    expect(find.text('性能监测器'), findsOneWidget);
    expect(find.text('实验性'), findsOneWidget);
    expect(find.textContaining('已关闭 · 不会采集'), findsOneWidget);
    expect(find.textContaining('JDK 14+'), findsOneWidget);
    expect(find.textContaining('不向外部发送性能数据'), findsOneWidget);
    final switchFinder = find.byType(AppleSwitch);
    expect(switchFinder, findsOneWidget);
    expect(tester.widget<AppleSwitch>(switchFinder).value, isFalse);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    expect(find.textContaining('已开启 · 每个本地实例详情页'), findsOneWidget);
    expect(tester.widget<AppleSwitch>(switchFinder).value, isTrue);
    expect(PerformanceMonitorSettings.instance.enabled, isTrue);
    final persisted = await tester.runAsync(
      () => SettingsRepository.instance.getBoolInt(
        PerformanceMonitorSettings.settingKey,
        defaultValue: false,
      ),
    );
    expect(persisted, isTrue);
    expect(tester.takeException(), isNull);

    // 恢复默认值，避免影响同一临时数据库上的后续测试。
    await tester.runAsync(
      () => PerformanceMonitorSettings.instance.setEnabled(false),
    );
    await tester.pump();
  });
}
