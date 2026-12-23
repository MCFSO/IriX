// 敏感凭据本地加密存储（M-3）
//
// SQLite（irix.db）里的 AI API Key、远程数据库密码、节点密钥与 FRP token
// 统一以 `enc:v1:<base64url>` 密文落盘；明文加解密由 Rust `device_auth`
// 的 `secret_encrypt` / `secret_decrypt` 完成（AES-256-GCM，主密钥在
// Windows 上经 DPAPI 以当前用户封装，其他平台为 0600 文件）。
//
// 未带 `enc:v1:` 前缀的旧值按明文读取（兼容旧数据），由 DatabaseManager
// 启动时的一次性迁移与后续写入逐步替换为密文。

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'device_auth_ffi.dart';

class SecretStorage {
  SecretStorage._();

  /// 密文前缀（版本化，便于将来更换算法/格式）。
  static const String prefix = 'enc:v1:';

  static String? _dir;

  /// 配置主密钥目录（由 DatabaseManager.init 传入数据库所在数据目录）。
  static void configure(String dataRoot) {
    _dir = p.join(dataRoot, 'device_keys');
  }

  static void _ensureDir() {
    if (_dir != null) return;
    final root = AppPaths.instance.rootSync;
    if (root != null) _dir = p.join(root, 'device_keys');
  }

  /// 是否已是密文格式。
  static bool isEncrypted(String value) => value.startsWith(prefix);

  /// 加密明文；空串直接返回。加密模块不可用时退回明文（保证功能不中断）。
  static Future<String> encrypt(String plain) async {
    if (plain.isEmpty || isEncrypted(plain)) return plain;
    try {
      _ensureDir();
      final dir = _dir;
      if (dir == null || !DeviceAuthFfi.isAvailable) return plain;
      final data = DeviceAuthFfi.instance.call('secret_encrypt', {
        'dir': dir,
        'plain_b64url': base64Url.encode(utf8.encode(plain)),
      });
      final sealed = data['sealed_b64url'] as String? ?? '';
      if (sealed.isEmpty) return plain;
      return '$prefix$sealed';
    } catch (e) {
      debugPrint('SecretStorage.encrypt failed: $e');
      return plain;
    }
  }

  /// 解密存储值：非密文按原样返回；解密失败返回空串（避免把密文当凭据使用）。
  static Future<String> decrypt(String stored) async {
    if (!isEncrypted(stored)) return stored;
    try {
      _ensureDir();
      final dir = _dir;
      if (dir == null) return '';
      final data = DeviceAuthFfi.instance.call('secret_decrypt', {
        'dir': dir,
        'sealed_b64url': stored.substring(prefix.length),
      });
      final plain = data['plain_b64url'] as String? ?? '';
      if (plain.isEmpty) return '';
      return utf8.decode(base64Url.decode(base64Url.normalize(plain)));
    } catch (e) {
      debugPrint('SecretStorage.decrypt failed: $e');
      return '';
    }
  }
}
