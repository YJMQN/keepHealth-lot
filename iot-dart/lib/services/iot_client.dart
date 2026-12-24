import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

/// 与 [keepHealth-server](https://github.com/YJMQN/keepHealth-server) 通信的远端客户端。
///
/// 同一套协议同时服务于：鸿蒙手表/手环（ArkTS）、家庭智慧终端（Dart）、
/// 以及 keepHealth Flutter 手机端。断网时 [IotTerminalController] 自动降级为本地演示。
class IotRemoteClient {
  IotRemoteClient({
    required this.baseUrl,
    this.apiToken = 'kangban-demo-token',
    this.familyId = 'family-default',
    this.deviceId = 'iot-terminal',
    this.deviceName = '康伴家庭智慧终端',
    this.model = 'screen',
    this.platform = 'flutter',
    http.Client? httpClient,
  }) : _http = httpClient ?? http.Client();

  final String baseUrl;
  final String apiToken;
  final String familyId;
  final String deviceId;
  final String deviceName;
  final String model;
  final String platform;
  final http.Client _http;

  String? deviceToken;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  final StreamController<Map<String, dynamic>> _incoming =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get incoming => _incoming.stream;
  bool get connected => _channel != null;

  Uri _uri(String path, [Map<String, String>? query]) => Uri.parse(
        '${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path',
      ).replace(queryParameters: query);

  Map<String, String> get _apiHeaders => <String, String>{
        'Content-Type': 'application/json',
        'X-API-Token': apiToken,
      };

  Map<String, String> get _deviceHeaders => deviceToken != null
      ? <String, String>{
          'Content-Type': 'application/json',
          'X-Device-Token': deviceToken!,
        }
      : _apiHeaders;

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
    if (deviceToken == null) await registerDevice();
    final Uri ws = _uri('/api/v1/ws', <String, String>{'token': deviceToken!});
    _channel = WebSocketChannel.connect(
      ws.scheme == 'https'
          ? ws.replace(scheme: 'wss')
          : ws.replace(scheme: 'ws'),
    );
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
      onError: (Object error) => _incoming.addError(error),
    );
  }

  Future<void> disconnect() async {
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
  }

  void _send(String type, Object? payload) {
    if (_channel == null) return;
    _channel!.sink.add(jsonEncode(<String, dynamic>{
      'type': type,
      if (payload != null) 'payload': payload,
      'ts': DateTime.now().toIso8601String(),
    }));
  }

  Future<List<dynamic>> pendingCommands() async {
    final http.Response r = await _http.get(
      _uri('/api/v1/commands', <String, String>{
        'familyId': familyId,
        'deviceId': deviceId,
        'status': 'pending',
      }),
      headers: _deviceHeaders,
    );
    if (r.statusCode >= 300) return const <dynamic>[];
    final Map<String, dynamic> body =
        jsonDecode(r.body) as Map<String, dynamic>;
    return body['commands'] as List<dynamic>? ?? const <dynamic>[];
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
        headers: _deviceHeaders,
        body: jsonEncode(<String, String>{
          'status': status,
          'replyText': replyText,
        }),
      );
    } catch (_) {
      // WS 已投递，离线时由 REST 补发兜底
    }
  }

  Future<void> reportEvent(Map<String, dynamic> event) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'familyId': familyId,
      'deviceId': deviceId,
      ...event,
    };
    _send('telemetry', payload);
    try {
      await _http.post(
        _uri('/api/v1/telemetry'),
        headers: _deviceHeaders,
        body: jsonEncode(payload),
      );
    } catch (_) {
      // WS 实时通道优先，HTTP 失败不阻塞本地交互
    }
  }

  Future<void> dispose() async {
    await disconnect();
    await _incoming.close();
    _http.close();
  }
}
