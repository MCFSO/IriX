// 陶瓦联机管理器状态机测试。
//
// 用假的控制 API 与假的启动器把 `TerracottaManager` 的完整流程跑一遍：
// 初始化 → 启动核心 → 轮询 /state → 房主扫描 → 房客加入 → 回退 → 通讯失败恢复。
// 这样不用真的下载 8MiB 联机核心、也不用真的起子进程，保持 CI 离线可跑。

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irix/services/terracotta/terracotta_manager.dart';
import 'package:irix/services/terracotta/terracotta_state.dart';
import 'package:path/path.dart' as p;

import 'support/terracotta_fakes.dart';

void main() {
  late Directory tempDir;
  late FakeControlApi api;
  late FakeLauncher launcher;
  late TerracottaManager manager;

  void build({List<Map<String, dynamic>> states = const []}) {
    api = FakeControlApi(states);
    launcher = FakeLauncher(25566);
    final bundle = buildTestBundle(tempDir.path);
    manager = TerracottaManager(
      api: api,
      launcher: launcher,
      terracottaRootProvider: () async => tempDir.path,
      bundleBuilder: (_) => bundle,
      pollActive: const Duration(milliseconds: 10),
      pollIdle: const Duration(milliseconds: 10),
    );
    manager.playerName = 'TestInstance';
    addTearDown(manager.dispose);
  }

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('irix-terracotta-mgr-');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 120));

  test('已安装 → 启动核心 → 轮询到空闲态', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    expect(launcher.launches, 1);
    expect(manager.coreReady, isTrue);

    await settle();
    expect(manager.state, isA<TerracottaWaiting>());
    expect((manager.state as TerracottaWaiting).index, 1);
  });

  test('未安装时进入「未下载联机核心」状态且不启动进程', () async {
    build();
    Directory(p.join(tempDir.path, '0.4.2')).deleteSync(recursive: true);
    manager.setActive(true);
    await manager.ensureInitialized();
    expect(manager.state, isA<TerracottaUninitialized>());
    expect((manager.state as TerracottaUninitialized).hasLegacy, isFalse);
    expect(launcher.launches, 0);
  });

  test('存在旧版本目录时提示「需更新联机核心」', () async {
    build();
    Directory(p.join(tempDir.path, '0.4.2')).deleteSync(recursive: true);
    Directory(p.join(tempDir.path, '0.4.1')).createSync(recursive: true);
    manager.setActive(true);
    await manager.ensureInitialized();
    expect((manager.state as TerracottaUninitialized).hasLegacy, isTrue);
  });

  test('房主扫描 → 房间创建成功（邀请码 + 玩家列表）', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    expect(manager.state, isA<TerracottaWaiting>());

    api.nextState = {'state': 'host-scanning', 'index': 2};
    await manager.startHostScanning(instanceId: 'inst-a', instanceName: '生存服');
    expect(api.scanningCalls, 1);
    expect(api.lastScanningPlayer, 'TestInstance');
    expect(api.lastNodes, ['wss://node-a.example']);
    expect(manager.state, isA<TerracottaHostScanning>());

    api.nextState = {
      'state': 'host-ok',
      'index': 3,
      'room': '246813579',
      'profile_index': 1,
      'profiles': [
        {'machine_id': 'a', 'name': 'Alice', 'vendor': 'HMCL', 'kind': 'host'},
      ],
    };
    await settle();
    final state = manager.state;
    expect(state, isA<TerracottaHostOk>());
    expect((state as TerracottaHostOk).room, '246813579');
    expect(state.profiles.single.name, 'Alice');
  });

  test('房客：邀请码被拒绝时返回 invalidRoom，成功时进入连接中', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();

    api.throwOnGuesting = true;
    expect(
      await manager.joinRoom('123', instanceId: 'inst-a', instanceName: '生存服'),
      TerracottaJoinResult.invalidRoom,
    );
    expect(manager.state, isA<TerracottaWaiting>());

    api.throwOnGuesting = false;
    expect(
      await manager.joinRoom(
        ' 246813579 ',
        instanceId: 'inst-a',
        instanceName: '生存服',
      ),
      TerracottaJoinResult.accepted,
    );
    expect(api.lastGuestingRoom, '246813579');
    expect(api.lastGuestingPlayer, 'TestInstance');
    expect(manager.state, isA<TerracottaGuestConnecting>());
  });

  test('回到空闲态会调用 /state/ide', () async {
    build(
      states: [
        {'state': 'host-scanning', 'index': 5},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    await manager.backToWaiting();
    expect(api.ideCalls, 1);
    expect(manager.state, isA<TerracottaWaiting>());
  });

  test('乱序的旧状态快照不会覆盖当前状态', () async {
    build(
      states: [
        {'state': 'host-ok', 'index': 9, 'room': '777', 'profiles': []},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    expect((manager.state as TerracottaHostOk).room, '777');

    api.nextState = {'state': 'waiting', 'index': 4};
    await settle();
    expect(manager.state, isA<TerracottaHostOk>());
  });

  test('连续拉取失败判定为「无法与联机核心通讯」，恢复后重新启动', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();

    api.throwOnState = true;
    await settle();
    expect(manager.state, isA<TerracottaFatal>());
    expect(
      (manager.state as TerracottaFatal).type,
      TerracottaFatalType.terracotta,
    );

    api.throwOnState = false;
    api.nextState = {'state': 'waiting', 'index': 2};
    await manager.recover();
    expect(launcher.launches, 2);
    await settle();
    expect(manager.state, isA<TerracottaWaiting>());
  });

  test('本地安装包名不匹配时直接拒绝', () async {
    build();
    manager.setActive(true);
    await manager.ensureInitialized();
    final result = await manager.installFromLocalBundle('D:/tmp/hmcl.zip');
    expect(result, TerracottaInstallResult.invalidPackage);
    expect(manager.lastActionError, contains('pkg.tar.gz'));
  });

  test('shutdown 结束联机核心进程并清空端口（不留孤儿进程）', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    final process = launcher.process;
    expect(process.isRunning, isTrue);

    await manager.shutdown();
    expect(process.isRunning, isFalse);
    expect(manager.coreReady, isFalse);
  });

  test('导出日志生成可解压的 ZIP（含核心日志与进程日志）', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();

    final logsDir = p.join(tempDir.path, 'logs');
    final path = await manager.exportLogs(outputDir: logsDir);
    expect(path, isNotNull);
    final file = File(path!);
    expect(file.existsSync(), isTrue);

    final archive = ZipDecoder().decodeBytes(file.readAsBytesSync());
    final names = archive.files.map((f) => f.name).toSet();
    expect(names, contains('terracotta.log'));
    expect(names, contains('irix-terracotta.log'));
    final core = archive.files.firstWhere((f) => f.name == 'terracotta.log');
    expect(utf8.decode(core.content), contains('core log line'));
  });

  test('同一时刻只允许一个实例使用：占用后其它实例被拒，回到空闲即释放', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    expect(manager.owner, isNull);
    expect(manager.isAvailableFor('inst-a'), isTrue);
    expect(manager.isAvailableFor('inst-b'), isTrue);

    // A 开房：占用归 A。
    api.nextState = {'state': 'host-scanning', 'index': 2};
    expect(
      await manager.startHostScanning(
        instanceId: 'inst-a',
        instanceName: '生存服',
      ),
      TerracottaActionOutcome.ok,
    );
    expect(manager.owner?.instanceId, 'inst-a');
    expect(manager.owner?.instanceName, '生存服');
    expect(manager.isAvailableFor('inst-a'), isTrue);
    expect(manager.isAvailableFor('inst-b'), isFalse);

    // B 想用房主/房客都被拒，且不会打到控制 API 上。
    final scanningBefore = api.scanningCalls;
    final guestingBefore = api.guestingCalls;
    expect(
      await manager.startHostScanning(
        instanceId: 'inst-b',
        instanceName: '创造服',
      ),
      TerracottaActionOutcome.busyOtherInstance,
    );
    expect(
      await manager.joinRoom('123', instanceId: 'inst-b', instanceName: '创造服'),
      TerracottaJoinResult.busyOtherInstance,
    );
    expect(api.scanningCalls, scanningBefore);
    expect(api.guestingCalls, guestingBefore);
    expect(manager.owner?.instanceId, 'inst-a');

    // A 退出房间（回到空闲）→ 占用释放，B 可用了。
    api.nextState = {'state': 'waiting', 'index': 3};
    await manager.backToWaiting();
    expect(manager.owner, isNull);
    expect(manager.isAvailableFor('inst-b'), isTrue);
  });

  test('强制接管会结束占用者的房间并释放占用', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    api.nextState = {
      'state': 'host-ok',
      'index': 2,
      'room': '111',
      'profiles': [],
    };
    await manager.startHostScanning(instanceId: 'inst-a', instanceName: '生存服');
    await settle();
    expect(manager.owner?.instanceId, 'inst-a');
    expect(manager.state, isA<TerracottaHostOk>());

    await manager.takeOverBy('inst-b');
    expect(api.ideCalls, 1);
    expect(manager.owner, isNull);
    expect(manager.state, isA<TerracottaWaiting>());
    expect(
      await manager.startHostScanning(
        instanceId: 'inst-b',
        instanceName: '创造服',
      ),
      TerracottaActionOutcome.ok,
    );
    expect(manager.owner?.instanceId, 'inst-b');
  });

  test('加入房间失败（邀请码错误）会立刻归还占用', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();

    api.throwOnGuesting = true;
    expect(
      await manager.joinRoom('123', instanceId: 'inst-a', instanceName: '生存服'),
      TerracottaJoinResult.invalidRoom,
    );
    expect(manager.owner, isNull);
    expect(manager.isAvailableFor('inst-b'), isTrue);
  });

  test('重置联机核心会清空占用', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    await manager.startHostScanning(instanceId: 'inst-a', instanceName: '生存服');
    expect(manager.owner, isNotNull);

    await manager.resetCore();
    expect(manager.owner, isNull);
  });

  test('进程退出后判为通讯失败', () async {
    build(
      states: [
        {'state': 'waiting', 'index': 1},
      ],
    );
    manager.setActive(true);
    await manager.ensureInitialized();
    await settle();
    expect(manager.state, isA<TerracottaWaiting>());

    api.throwOnState = true;
    await launcher.process.kill();
    await settle();
    expect(manager.state, isA<TerracottaFatal>());
  });
}
