// RCON 客户端单元测试（本地回环 mock 服务器，不连真实 Minecraft 服务器）

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:irix/services/rcon_client.dart';

/// 极简 Source RCON 测试服务器：校验密码并回显命令。
class _MockRconServer {
  late ServerSocket _server;
  final List<Socket> _clients = [];
  final String password;

  _MockRconServer(this.password);

  int get port => _server.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((socket) {
      _clients.add(socket);
      final buffer = <int>[];
      socket.listen((chunk) {
        buffer.addAll(chunk);
        while (buffer.length >= 4) {
          final view = ByteData.sublistView(Uint8List.fromList(buffer), 0, 4);
          final len = view.getInt32(0, Endian.little);
          if (buffer.length < 4 + len) break;
          final packet = buffer.sublist(4, 4 + len);
          buffer.removeRange(0, 4 + len);
          final data = ByteData.sublistView(Uint8List.fromList(packet));
          final id = data.getInt32(0, Endian.little);
          final type = data.getInt32(4, Endian.little);
          final body = utf8.decode(packet.sublist(8, packet.length - 2));
          if (type == 3) {
            // 与部分服务端一致：先发一个空的 RESPONSE_VALUE，再发认证结果。
            _send(socket, id, 0, '');
            _send(socket, id == 1 ? (body == password ? id : -1) : id, 2, '');
          } else if (type == 2) {
            _send(socket, id, 0, 'echo:$body');
          }
        }
      });
    });
  }

  void _send(Socket socket, int id, int type, String body) {
    final payload = utf8.encode(body);
    final len = 4 + 4 + payload.length + 2;
    final bytes = BytesBuilder(copy: false);
    final header = ByteData(12);
    header.setInt32(0, len, Endian.little);
    header.setInt32(4, id, Endian.little);
    header.setInt32(8, type, Endian.little);
    bytes.add(header.buffer.asUint8List());
    bytes.add(payload);
    bytes.add(const [0, 0]);
    socket.add(bytes.takeBytes());
  }

  Future<void> close() async {
    for (final c in _clients) {
      try {
        await c.close();
      } catch (_) {}
    }
    await _server.close();
  }
}

void main() {
  test('RCON 认证与命令往返', () async {
    final server = _MockRconServer('s3cret');
    await server.start();
    addTearDown(server.close);

    final client = RconClient(
      host: '127.0.0.1',
      port: server.port,
      password: 's3cret',
    );
    await client.connect();
    expect(client.isConnected, isTrue);

    expect(await client.sendCommand('list'), 'echo:list');
    expect(await client.sendCommand('data get entity @p'), 'echo:data get entity @p');

    await client.close();
    expect(client.isConnected, isFalse);
  });

  test('密码错误时认证失败并抛出 RconException', () async {
    final server = _MockRconServer('right');
    await server.start();
    addTearDown(server.close);

    final client = RconClient(
      host: '127.0.0.1',
      port: server.port,
      password: 'wrong',
    );
    await expectLater(client.connect(), throwsA(isA<RconException>()));
    expect(client.isConnected, isFalse);
    await client.close();
  });

  test('未连接时发送命令抛出 RconException', () async {
    final client = RconClient(host: '127.0.0.1', port: 1, password: 'x');
    await expectLater(
      client.sendCommand('list'),
      throwsA(isA<RconException>()),
    );
  });
}
