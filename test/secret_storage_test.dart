// 敏感凭据加密存储（SecretStorage + DatabaseManager 透明加解密）集成测试
//
// 需要先编译并复制 xmc_device_auth 动态库；缺失时自动跳过。

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:irix/services/database_manager.dart';
import 'package:irix/services/db_client_ffi.dart';
import 'package:irix/services/device_auth_ffi.dart';
import 'package:irix/services/remote_db_service.dart';
import 'package:irix/services/secret_storage.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final available = DeviceAuthFfi.isAvailable;
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('xmc_secret_test_');
  });

  tearDown(() async {
    try {
      await DatabaseManager.instance.close();
    } catch (_) {}
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('SecretStorage 加解密往返与旧明文兼容', () async {
    if (!available) return;
    SecretStorage.configure(tempDir.path);

    final enc = await SecretStorage.encrypt('sk-test-123456');
    expect(SecretStorage.isEncrypted(enc), isTrue);
    expect(enc.contains('sk-test-123456'), isFalse);
    expect(await SecretStorage.decrypt(enc), 'sk-test-123456');

    // 旧明文无前缀：按原样返回。
    expect(await SecretStorage.decrypt('legacy-plain'), 'legacy-plain');
    // 空串不加密。
    expect(await SecretStorage.encrypt(''), '');
  });

  test('DatabaseManager 对敏感设置与表字段透明加解密', () async {
    if (!available) return;
    await DatabaseManager.instance.init(
      dbPath: p.join(tempDir.path, 'irix_test.db'),
      dataDir: tempDir.path,
    );

    await DatabaseManager.instance.setSetting('sakurafrp_token', 'frp-secret-1');
    expect(
      await DatabaseManager.instance.getSetting('sakurafrp_token'),
      'frp-secret-1',
    );

    // 非敏感设置不加密、原样存储。
    await DatabaseManager.instance.setSetting('frp_provider', 'custom');
    expect(
      await DatabaseManager.instance.getSetting('frp_provider'),
      'custom',
    );

    // db_connections.password 往返。
    final conn = DbConnectionInfo(
      id: 'c1',
      name: 'test',
      type: DbType.mysql,
      host: 'db.example.com',
      port: 3306,
      username: 'root',
      password: 'db-secret-2',
      databaseName: 'app',
      useSsl: true,
      createdAt: DateTime.now(),
    );
    await RemoteDatabaseService.instance.saveConnection(conn);
    final loaded = await RemoteDatabaseService.instance.getAllConnections();
    expect(loaded, hasLength(1));
    expect(loaded.first.password, 'db-secret-2');
    expect(loaded.first.useSsl, isTrue);

    // nodes.api_key / account_password 往返。
    await DatabaseManager.instance.insertNode({
      'id': 'n1',
      'name': 'node',
      'type': 'node',
      'address': 'https://127.0.0.1:23333',
      'api_key': 'node-api-key-3',
      'account_user': 'admin',
      'account_password': 'node-pass-4',
      'created_at': DateTime.now().toIso8601String(),
    });
    final nodes = await DatabaseManager.instance.getAllNodes();
    expect(nodes, hasLength(1));
    expect(nodes.first['api_key'], 'node-api-key-3');
    expect(nodes.first['account_password'], 'node-pass-4');
  });
}
