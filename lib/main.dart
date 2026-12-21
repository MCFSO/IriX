// IriX 应用入口文件
// 提供应用根组件、主题配置与全局状态容器（MultiProvider）。
// 启动时初始化 AppState（加载持久化实例列表），主页为 HomeScreen。

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'l10n/app_localizations.dart';
import 'screens/home_screen.dart';
import 'services/adb_bridge.dart';
import 'services/app_paths.dart';
import 'services/config_annotation_service.dart';
import 'services/database_manager.dart';
import 'services/dev_log.dart';
import 'services/font_settings.dart';
import 'services/locale_settings.dart';
import 'services/performance_monitor/performance_monitor_settings.dart';
import 'services/terracotta/terracotta_manager.dart';
import 'services/time_service.dart';
import 'state/app_state.dart';
import 'state/cluster_state.dart';
import 'state/node_state.dart';
import 'widgets/app_activity_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 解析数据根目录（Windows 下优先非系统盘，避免占用 C 盘）并同步迁移
  // 数据库等小文件，必须在数据库初始化前完成。
  await AppPaths.instance.ensureInitialized();
  await DatabaseManager.instance.init(dataDir: AppPaths.instance.rootSync);
  // 统一时间系统：启动 NTP 校准线程，之后所有“现在”都走 TimeService。
  // 失败（未编译 xmc_time）时内部自动退化为 DateTime.now()，不阻塞启动。
  await TimeService.instance.initialize();
  // 自动把手机 GNSS 时间桥的端口经 USB 映射到桌面（adb reverse）。
  // 失败（无设备/未授权/无 adb）不阻塞启动，时间系统页会显示状态。
  unawaited(AdbBridge.instance.applyReverse());
  await ConfigAnnotationService.instance.init();
  // 旧文档目录下的大数据（日志 / JDK / frpc / 集群镜像）后台搬迁到数据根目录。
  AppPaths.instance.startBackgroundMigration();
  // 字体设置（UI / 终端分开管理）在构建 UI 前加载。
  await FontSettings.instance.load();
  // 界面语言偏好在构建 UI 前加载。
  await LocaleSettings.instance.load();
  // 实验室开关在构建实例页签前加载；关闭时实例页不显示「性能」页签。
  await PerformanceMonitorSettings.instance.ensureLoaded();

  // 开发者日志：开启时新建会话日志文件并接入全局崩溃兜底。
  await DevLog.instance.init();
  final devLog = DevLog.instance;
  if (devLog.enabled) {
    devLog.devAction('app', '应用启动：绑定初始化完成');
  }

  // 全局未捕获异常兜底：Flutter 框架错误 + Zone 内异步异常写入开发者日志。
  FlutterError.onError = (details) {
    devLog.devError(
      'flutter_error',
      '${details.exception}\n${details.stack ?? ""}'.trim(),
    );
  };
  // 关窗退出时结束陶瓦联机核心子进程（否则它会被系统当成孤儿进程常驻）。
  // AppLifecycleListener 自己会注册到 WidgetsBinding 观察者列表，无需外部持有。
  AppLifecycleListener(
    onExitRequested: () async {
      await TerracottaManager.instance.shutdown();
      return AppExitResponse.exit;
    },
  );
  runZonedGuarded(() => runApp(const MyApp()), (error, stack) {
    devLog.devError('uncaught', '$error\n$stack'.trim());
  });
}

/// 应用根组件。
///
/// 使用 [MultiProvider] 包裹 [MaterialApp]，注入 [AppState] 作为全局状态。
/// 启动时触发 [AppState.init] 加载持久化实例列表。
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final state = AppState();
            // 异步加载持久化实例列表，加载后 notifyListeners 会刷新 UI。
            state.init();
            return state;
          },
        ),
        ChangeNotifierProvider(
          create: (_) {
            final state = NodeState();
            // 异步加载持久化节点列表，加载后 notifyListeners 会刷新 UI。
            state.init();
            return state;
          },
        ),
        ChangeNotifierProvider(
          create: (_) {
            final state = ClusterState();
            // 异步加载管理模式、监控节点与集群实例列表。
            state.init();
            return state;
          },
        ),
        // 字体设置（UI / 终端分开管理）。修改后通过 Consumer 重建整个
        // MaterialApp，使字体变更立即生效。
        ChangeNotifierProvider(create: (_) => FontSettings.instance),
        // 界面语言偏好。修改后通过 Consumer 重建 MaterialApp，使 locale
        // 切换立即生效。
        ChangeNotifierProvider(create: (_) => LocaleSettings.instance),
      ],
      child: Consumer<LocaleSettings>(
        builder: (context, locale, _) => Consumer<FontSettings>(
          builder: (context, fonts, _) => MaterialApp(
            title: 'IriX',
            debugShowCheckedModeBanner: false,
            // i18n：locale 为 null 时跟随系统；支持 zh / en。
            locale: locale.localeCode == null
                ? null
                : (locale.localeCode == 'zh'
                      ? const Locale('zh')
                      : const Locale('en')),
            supportedLocales: const [Locale('zh'), Locale('en')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.green,
                brightness: Brightness.dark,
              ),
              useMaterial3: true,
              // 全局 UI 字体（默认内置 MiSans；空字符串 = 系统默认）。
              fontFamily: fonts.uiFontFamily,
            ),
            // 最小化时暂停绘制/动画（AppActivityGate），恢复时原样补回。
            builder: (context, child) =>
                AppActivityGate(child: child ?? const SizedBox.shrink()),
            home: const HomeScreen(),
          ),
        ),
      ),
    );
  }
}
