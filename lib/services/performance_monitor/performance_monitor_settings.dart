// 性能监测器实验开关（设置 → 实验室）。
//
// 开关单独持久化在 SQLite settings 表（perf_monitor_enabled = 1/0），默认关闭。
// 开启/关闭只影响实例页签是否出现，不启动、不停止、不重启任何 Java/服务器进程。

import 'package:flutter/foundation.dart';

import '../settings_repository.dart';

class PerformanceMonitorSettings extends ChangeNotifier {
  PerformanceMonitorSettings._();

  static final PerformanceMonitorSettings instance =
      PerformanceMonitorSettings._();

  static const String settingKey = 'perf_monitor_enabled';

  bool _enabled = false;
  bool _loaded = false;
  Future<void>? _loading;
  int _revision = 0;

  bool get enabled => _enabled;

  /// 是否已从数据库读到初始值；读取失败时回退为关闭。
  bool get loaded => _loaded;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    final revision = _revision;
    final value = await SettingsRepository.instance.getBoolInt(
      settingKey,
      defaultValue: false,
      label: 'performance monitor',
    );
    if (revision == _revision) _enabled = value;
    _loaded = true;
    _loading = null;
    notifyListeners();
  }

  Future<void> setEnabled(bool enabled) async {
    _revision++;
    _enabled = enabled;
    _loaded = true;
    _loading = null;
    notifyListeners();
    await SettingsRepository.instance.setBoolInt(
      settingKey,
      enabled,
      label: 'performance monitor',
    );
  }
}
