import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

/// 与 [keepHealth-server](https://github.com/YJMQN/keepHealth-server) 通信的远端客户端。
///
/// 同一套协议同时服务于：鸿蒙手表/手环（ArkTS）、家庭智慧终端（Dart）、
/// 以及 keepHealth Flutter 手机端。断网时遥测进入内存离线队列（携带幂等键），
/// WebSocket 以指数退避自动重连并补发；本地交互永不阻塞。
class IotRemoteClient {
  IotRemoteClient({
    required this.baseUrl,
    this.apiToken = 'kangban-demo-token',
    this.familyId = 'family-default',
    this.deviceId = 'iot-terminal',
    this.deviceName = '康伴家庭智慧终端',
    this.model = 'screen',
    this.platform = 'flutter',
    this.maxQueueSize = 50,
    this.heartbeatInterval = const Duration(seconds: 20),
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final String apiToken;
  final String familyId;
  final String deviceId;
  final String deviceName;
  final String model;
  final String platform;
  final int maxQueueSize;
  final Duration heartbeatInterval;
  final http.Client _http;

  String? deviceToken;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeat;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  bool _manualDisconnect = false;
  bool _flushing = false;
  final Random _random = Random();
  final List<Map<String, dynamic>> _offlineQueue = <Map<String, dynamic>>[];

  final StreamController<Map<String, dynamic>> _incoming =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<bool> _status =
      StreamController<bool>.broadcast();

  Stream<Map<String, dynamic>> get incoming => _incoming.stream;
  Stream<bool> get status => _status.stream;
  bool get connected => _channel != null && !_manualDisconnect;
  List<Map<String, dynamic>> get offlineQueue =>
      List<Map<String, dynamic>>.unmodifiable(_offlineQueue);
  int get pendingCount => _offlineQueue.length;

  Uri _uri(String path, [Map<String, String>? query]) => Uri.parse(
        '${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path',
      ).replace(queryParameters: query);

  Map<String, String> get _apiHeaders => <String, String>{
        'Content-Type': 'application/json',
        'X-API-Token': apiToken,
      };

  Map<String, String> _deviceHeaders({String? idempotencyKey}) {
    final Map<String, String> h = <String, String>{
      'Content-Type': 'application/json',
      'X-API-Token': apiToken,
    };
    if (deviceToken != null) h['X-Device-Token'] = deviceToken!;
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      h['Idempotency-Key'] = idempotencyKey;
    }
    return h;
  }

  String _newKey(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}-${_random.nextInt(1000000)}';

  Future<void> registerDevice() async {
    final http.Response r = await _http.post(
      _uri('/api/v1/auth/device'),
      headers: _apiHeaders,
      body: jsonEncode(<String, String>{
        'id': deviceId,
        'familyId': familyId,
        'name': deviceName,
        'model': model,
        'platform': platform,
      }),
    );
    if (r.statusCode >= 300) {
      throw Exception('注册终端失败: ${r.statusCode} ${r.body}');
    }
    final Map<String, dynamic> body =
        jsonDecode(r.body) as Map<String, dynamic>;
    deviceToken = body['token'] as String?;
  }

  Future<void> connect() async {
    _manualDisconnect = false;
    _cancelReconnect();
    _reconnectAttempt = 0;
    await _openSocket();
  }

  Future<void> _openSocket() async {
    if (_manualDisconnect) return;
    try {
      if (deviceToken == null) await registerDevice();
      await _closeSocketOnly();
      final Uri ws = _uri('/api/v1/ws', <String, String>{'token': deviceToken!});
      _channel = WebSocketChannel.connect(
        ws.scheme == 'https'
            ? ws.replace(scheme: 'wss')
            : ws.replace(scheme: 'ws'),
      );
      _status.add(true);
      _sub = _channel!.stream.listen(
        (dynamic raw) {
          try {
            final Map<String, dynamic> msg =
                jsonDecode(raw as String) as Map<String, dynamic>;
            _incoming.add(msg);
          } catch (_) {
            // 忽略非 JSON 帧
          }
        },
        onError: (Object error) {
          _onConnectionLost();
        },
        onDone: () {
          _onConnectionLost();
        },
        cancelOnError: true,
      );
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(heartbeatInterval, (Timer t) {
        _send('ping', null);
      });
      unawaited(flushQueue());
    } catch (_) {
      _onConnectionLost();
    }
  }

  void _onConnectionLost() {
    _heartbeat?.cancel();
    _heartbeat = null;
    if (_channel != null) {
      _channel = null;
      _status.add(false);
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manualDisconnect || _reconnectTimer != null) return;
    final Duration delay = Duration(
      milliseconds: min(30000, 1000 * (1 << min(_reconnectAttempt, 5))),
    );
    _reconnectAttempt++;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      unawaited(_openSocket());
    });
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  Future<void> _closeSocketOnly() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {
      // 连接已断开时忽略关闭异常
    }
    _channel = null;
    _status.add(false);
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _cancelReconnect();
    await _closeSocketOnly();
  }

  void _send(String type, Object? payload) {
    if (!connected) return;
    try {
      _channel!.sink.add(jsonEncode(<String, dynamic>{
        'type': type,
        if (payload != null) 'payload': payload,
        'ts': DateTime.now().toIso8601String(),
      }));
    } catch (_) {
      // 写入失败时由断线重连与离线队列兜底
      _onConnectionLost();
    }
  }

  Future<List<dynamic>> pendingCommands() async {
    try {
      final http.Response r = await _http.get(
        _uri('/api/v1/commands', <String, String>{
          'familyId': familyId,
          'deviceId': deviceId,
          'status': 'pending',
        }),
        headers: _deviceHeaders(),
      );
      if (r.statusCode >= 300) return const <dynamic>[];
      final Map<String, dynamic> body =
          jsonDecode(r.body) as Map<String, dynamic>;
      return body['commands'] as List<dynamic>? ?? const <dynamic>[];
    } catch (_) {
      return const <dynamic>[];
    }
  }

  Future<void> sendCommand(String intent, String text,
      {String source = 'button'}) async {
    final String key = _newKey('cmd');
    try {
      await _http.post(
        _uri('/api/v1/commands'),
        headers: _deviceHeaders(idempotencyKey: key),
        body: jsonEncode(<String, String>{
          'familyId': familyId,
          'intent': intent,
          'source': source,
          'text': text,
        }),
      );
    } catch (_) {
      // 离线时本地撤回仍生效，网络恢复后由上层重试
    }
  }

  Future<void> ackCommand(String commandId, String replyText,
      {String status = 'acked'}) async {
    _send('ack', <String, String>{
      'commandId': commandId,
      'status': status,
      'replyText': replyText,
    });
    try {
      await _http.post(
        _uri('/api/v1/commands/$commandId/ack'),
        headers: _deviceHeaders(),
        body: jsonEncode(<String, String>{
          'status': status,
          'replyText': replyText,
        }),
      );
    } catch (_) {
      // WS 已投递，离线时由 REST 补发兜底
    }
  }

  void _enqueue(Map<String, dynamic> payload) {
    final String key = payload['idempotencyKey'] as String? ?? _newKey('evt');
    payload['idempotencyKey'] = key;
    _offlineQueue.removeWhere(
        (Map<String, dynamic> e) => e['idempotencyKey'] == key);
    _offlineQueue.add(payload);
    while (_offlineQueue.length > maxQueueSize) {
      // 紧急事件优先保留
      final int normalIdx = _offlineQueue.indexWhere(
          (Map<String, dynamic> e) =>
              e['kind'] != 'sos' && e['kind'] != 'fall');
      _offlineQueue.removeAt(normalIdx >= 0 ? normalIdx : 0);
    }
  }

  /// 遥测先入离线队列，再尝试 WS + HTTP 双通道上报；成功后确认出队。
  Future<void> reportEvent(Map<String, dynamic> event) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'familyId': familyId,
      'deviceId': deviceId,
      ...event,
    };
    _enqueue(payload);
    final String key = payload['idempotencyKey'] as String;
    _send('telemetry', payload);
    try {
      final http.Response r = await _http.post(
        _uri('/api/v1/telemetry'),
        headers: _deviceHeaders(idempotencyKey: key),
        body: jsonEncode(payload),
      );
      if (r.statusCode < 300) {
        _offlineQueue.removeWhere(
            (Map<String, dynamic> e) => e['idempotencyKey'] == key);
      }
    } catch (_) {
      // 断网保留在离线队列，重连后补发
    }
  }

  /// 重连后按序补发离线队列（幂等键保证服务端不重复告警）。
  Future<void> flushQueue() async {
    if (_flushing || _offlineQueue.isEmpty) return;
    _flushing = true;
    try {
      for (final Map<String, dynamic> item in List<Map<String, dynamic>>.from(_offlineQueue)) {
        final String key = item['idempotencyKey'] as String? ?? '';
        try {
          final http.Response r = await _http.post(
            _uri('/api/v1/telemetry'),
            headers: _deviceHeaders(idempotencyKey: key),
            body: jsonEncode(item),
          );
          if (r.statusCode < 300) {
            _offlineQueue.removeWhere(
                (Map<String, dynamic> e) => e['idempotencyKey'] == key);
          } else {
            break;
          }
        } catch (_) {
          break;
        }
      }
    } finally {
      _flushing = false;
    }
  }

  Future<void> dispose() async {
    await disconnect();
    await _incoming.close();
    await _status.close();
    _http.close();
  }
}
