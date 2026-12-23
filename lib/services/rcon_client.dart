// Minecraft RCON 客户端（Source RCON 协议，纯 Dart）
//
// 协议格式（小端）：
//   [长度 int32][请求 id int32][类型 int32][载荷 UTF-8][0x00][0x00]
// 类型：3 = 登录认证，2 = 执行命令 / 认证响应，0 = 命令响应。
// 仅用于 NBT 编辑器的「连服务器」面板向运行中的服务器下发 /data、/give 等命令。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// RCON 调用异常（连接失败、认证失败、超时等）。
class RconException implements Exception {
  final String message;
  const RconException(this.message);

  @override
  String toString() => message;
}

class RconClient {
  RconClient({required this.host, required this.port, required this.password});

  final String host;
  final int port;
  final String password;

  Socket? _socket;
  StreamSubscription<Uint8List>? _subscription;
  final List<int> _buffer = [];
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};
  int _nextId = 1;
  bool _connected = false;
  bool _authenticating = false;

  bool get isConnected => _connected;

  /// 连接并完成 RCON 认证。
  Future<void> connect({Duration timeout = const Duration(seconds: 8)}) async {
    if (_connected) return;
    Socket socket;
    try {
      socket = await Socket.connect(host, port, timeout: timeout);
    } catch (e) {
      throw RconException('无法连接 $host:$port：$e');
    }
    _socket = socket;
    _buffer.clear();
    _subscription = socket.listen(
      _onData,
      onError: (Object e) => _failAll('RCON 连接错误：$e'),
      onDone: () => _failAll('RCON 连接已断开'),
      cancelOnError: true,
    );

    final auth = await _send(3, password, timeout: timeout);
    if (auth['id'] == -1) {
      await close();
      throw const RconException('RCON 认证失败：密码错误');
    }
    if (auth['type'] != 2) {
      await close();
      throw const RconException('RCON 认证响应异常');
    }
    _authenticating = false;
    _connected = true;
  }

  /// 发送一条命令并等待响应文本。
  Future<String> sendCommand(
    String command, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!_connected || _socket == null) {
      throw const RconException('尚未连接 RCON 服务器');
    }
    final response = await _send(2, command, timeout: timeout);
    return (response['body'] as String? ?? '').trim();
  }

  Future<void> close() async {
    _connected = false;
    await _subscription?.cancel();
    _subscription = null;
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _failAll('连接已关闭');
  }

  Future<Map<String, dynamic>> _send(
    int type,
    String body, {
    required Duration timeout,
  }) {
    final socket = _socket;
    if (socket == null) {
      return Future.error(const RconException('尚未连接 RCON 服务器'));
    }
    final id = type == 3 ? 1 : _nextId++;
    if (type == 3) _authenticating = true;
    final payload = utf8.encode(body);
    final length = 4 + 4 + payload.length + 2;
    final builder = BytesBuilder(copy: false);
    final header = ByteData(4 + 8);
    header.setInt32(0, length, Endian.little);
    header.setInt32(4, id, Endian.little);
    header.setInt32(8, type, Endian.little);
    builder.add(header.buffer.asUint8List());
    builder.add(payload);
    builder.add(const [0, 0]);

    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    socket.add(builder.takeBytes());
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        throw const RconException('RCON 请求超时');
      },
    );
  }

  void _onData(Uint8List chunk) {
    _buffer.addAll(chunk);
    while (_buffer.length >= 4) {
      final lenView = ByteData.sublistView(Uint8List.fromList(_buffer), 0, 4);
      final packetLength = lenView.getInt32(0, Endian.little);
      if (packetLength < 10 || packetLength > 16 * 1024 * 1024) {
        _failAll('RCON 响应格式错误');
        return;
      }
      if (_buffer.length < 4 + packetLength) break;
      final packet = _buffer.sublist(4, 4 + packetLength);
      _buffer.removeRange(0, 4 + packetLength);
      _handlePacket(packet);
    }
  }

  void _handlePacket(List<int> packet) {
    if (packet.length < 10) return;
    final data = ByteData.sublistView(Uint8List.fromList(packet));
    var id = data.getInt32(0, Endian.little);
    final type = data.getInt32(4, Endian.little);
    final bodyBytes = packet.sublist(8, packet.length - 2);
    final body = utf8.decode(bodyBytes, allowMalformed: true);

    // 认证失败时服务器返回 id = -1（对应 id=1 的认证请求）。
    if (type == 2 && id == -1 && _pending.containsKey(1)) {
      _authenticating = false;
      final authCompleter = _pending.remove(1);
      if (authCompleter != null && !authCompleter.isCompleted) {
        authCompleter.complete({'id': -1, 'type': type, 'body': body});
      }
      return;
    }
    // 部分服务端在认证响应前会先发一个空的 RESPONSE_VALUE，忽略它。
    if (_authenticating && id == 1 && type == 0) return;
    if (_authenticating && type == 2) _authenticating = false;
    final completer = _pending.remove(id);
    if (completer != null && !completer.isCompleted) {
      completer.complete({'id': id, 'type': type, 'body': body});
    }
  }

  void _failAll(String reason) {
    _connected = false;
    _authenticating = false;
    final pending = _pending.values.toList();
    _pending.clear();
    for (final c in pending) {
      if (!c.isCompleted) c.completeError(RconException(reason));
    }
  }
}
