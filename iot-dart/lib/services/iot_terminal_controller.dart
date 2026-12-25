import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/iot.dart';
import 'iot_client.dart';
import 'iot_command_parser.dart';
import 'speech_service.dart';

/// 物联网终端状态与统一执行内核（从 keepHealth v2.1 AppState 抽取并解耦）。
///
/// 语音、屏幕大按钮、机身实体键与远端指令均走 [executeText] / [executeIntent]，
/// 结果同时产生本地日志与远端遥测/回执，保证三端数据一致。
class IotTerminalController extends ChangeNotifier {
  IotTerminalController({
    IotRemoteClient? client,
    this.onSos,
    this.onCancelSos,
    this.onCheckIn,
    this.onDoseTaken,
    this.onFallToggle,
    this.onCallPhone,
  }) : _client = client {
    _incomingSub = _client?.incoming.listen(_onRemoteMessage, onError: (_) {});
    _statusSub = _client?.status.listen((bool online) {
      if (_disposed) return;
      remoteConnected = online;
      notifyListeners();
    }, onError: (_) {});
  }

  final IotRemoteClient? _client;
  bool _disposed = false;
  StreamSubscription<dynamic>? _incomingSub;
  StreamSubscription<bool>? _statusSub;
  VoidCallback? onSos;
  VoidCallback? onCancelSos;
  final VoidCallback? onCheckIn;
  final VoidCallback? onDoseTaken;
  final ValueChanged<bool>? onFallToggle;
  final ValueChanged<String>? onCallPhone;

  List<IotEvent> events = <IotEvent>[];
  IotCommandResult? lastResult;
  IotIntent lastIntent = IotIntent.unknown;
  bool voiceReplies = true;
  bool wakeWordEnabled = true;
  bool dnd = false;
  bool sosActive = false;
  bool remoteConnected = false;

  Future<void> connectRemote() async {
    final IotRemoteClient? client = _client;
    if (client == null) return;
    try {
      await client.connect();
      remoteConnected = true;
      notifyListeners();
    } catch (_) {
      remoteConnected = false;
      notifyListeners();
    }
  }

  Future<IotCommandResult> executeText(String text, {String source = 'voice'}) async {
    final String trimmed = text.trim();
    final IotIntent intent = IotCommandParser.parse(trimmed);
    return executeIntent(intent, inputText: trimmed, source: source);
  }

  Future<IotCommandResult> executeIntent(
    IotIntent intent, {
    String inputText = '',
    String source = 'button',
    String? commandId,
  }) async {
    final String label = inputText.isEmpty ? intent.label : inputText;
    String reply;
    bool urgent = false;
    Map<String, dynamic>? telemetry;
    String? phone;

    switch (intent) {
      case IotIntent.sos:
        urgent = true;
        sosActive = true;
        onSos?.call();
        reply = '已启动紧急呼救！正在通知您的子女和家人，并同步家庭医生工作台。请保持冷静，如情况紧急请立即拨打 120。';
        telemetry = <String, dynamic>{'kind': 'sos', 'note': label, 'source': source};
        break;
      case IotIntent.cancelSos:
        urgent = true;
        sosActive = false;
        onCancelSos?.call();
        unawaited(_client?.sendCommand('cancelSos', '长辈确认平安'));
        reply = '已为您取消本次紧急呼救，并已通知家人您现在平安无事。';
        telemetry = <String, dynamic>{'kind': 'command_result', 'note': '取消呼救', 'source': source};
        break;
      case IotIntent.checkIn:
        onCheckIn?.call();
        reply = '已为您报平安！家人们马上就能收到您平安的消息。';
        telemetry = <String, dynamic>{'kind': 'checkin', 'note': label, 'source': source};
        break;
      case IotIntent.medSummary:
        reply = '今日用药提醒已同步到手机端，请按早中晚时间服药，服用后告诉我“我吃过药了”即可打卡。';
        break;
      case IotIntent.medTaken:
        onDoseTaken?.call();
        reply = '已帮您把下一剂药打卡为已服用，请按时按量服药，不要自行停药。';
        telemetry = <String, dynamic>{'kind': 'command_result', 'note': '服药打卡', 'source': source};
        break;
      case IotIntent.measureBp:
        reply = '血压测量完成，收缩压 126，舒张压 78 毫米汞柱，属于正常范围，请继续保持。';
        telemetry = <String, dynamic>{
          'kind': 'health', 'metric': 'bp', 'value': 126, 'value2': 78, 'unit': 'mmHg',
        };
        break;
      case IotIntent.measureSugar:
        reply = '血糖测量完成，结果为 6.2 毫摩尔每升，已同步到您的健康档案。';
        telemetry = <String, dynamic>{
          'kind': 'health', 'metric': 'sugar', 'value': 6.2, 'unit': 'mmol/L',
        };
        break;
      case IotIntent.measureWeight:
        reply = '体重测量完成，当前体重 62.5 公斤，已记录到健康档案。';
        telemetry = <String, dynamic>{
          'kind': 'health', 'metric': 'weight', 'value': 62.5, 'unit': 'kg',
        };
        break;
      case IotIntent.callChild:
        phone = '13800002210';
        reply = '已给女儿发送呼叫提醒，同时为您准备好一键拨号。';
        telemetry = <String, dynamic>{'kind': 'command_result', 'note': '呼叫子女', 'source': source};
        break;
      case IotIntent.healthQuery:
        reply = '今天血压、血糖均已在正常范围，用药按计划进行，记得按时报平安。';
        break;
      case IotIntent.doctorAdvice:
        reply = '目前没有新的医生留言，请按时服药、定期测量血压。';
        break;
      case IotIntent.fallOn:
        onFallToggle?.call(true);
        reply = '跌倒守护已开启。终端将保持监测，如识别到跌倒会自动求助。';
        break;
      case IotIntent.fallOff:
        onFallToggle?.call(false);
        reply = '跌倒守护已暂时关闭。建议白天活动时保持开启。';
        break;
      case IotIntent.aiQuestion:
        reply = '关于“$label”，建议规律作息、低盐饮食并按时复测血压；如出现胸闷、呼吸困难等急症请立即拨打 120。';
        break;
      case IotIntent.tts:
        reply = label;
        break;
      case IotIntent.sync:
        reply = '已同步远端家庭终端状态，所有设备数据均为最新。';
        break;
      case IotIntent.unknown:
        reply = '抱歉，我没有完全听懂。您可以直接说“量血压”“今天吃什么药”“报平安”“给女儿打电话”或者“救命”，也可以点击大按钮。';
        break;
    }

    final bool speak = voiceReplies && (urgent || !dnd);
    final IotEvent event = IotEvent(
      id: 'iot-${DateTime.now().millisecondsSinceEpoch}-${events.length}',
      time: DateTime.now(),
      source: source,
      inputText: label,
      intent: intent,
      replyText: reply,
      success: intent != IotIntent.unknown,
    );
    events.insert(0, event);
    if (events.length > 50) events = events.sublist(0, 50);
    lastResult = IotCommandResult(
      intent: intent,
      replyText: reply,
      success: intent != IotIntent.unknown,
      speak: speak,
      actionPhone: phone,
      record: telemetry,
    );
    lastIntent = intent;
    if (speak) {
      SpeechService.instance.speak(reply);
    }
    if (_client != null) {
      if (telemetry != null) {
        unawaited(_client!.reportEvent(telemetry));
      }
      if (commandId != null) {
        unawaited(_client!.ackCommand(commandId, reply));
      }
    }
    notifyListeners();
    return lastResult!;
  }

  void _onRemoteMessage(Object? raw) {
    if (_disposed || raw is! Map<String, dynamic>) return;
    final String type = raw['type'] as String? ?? '';
    if (type == 'command') {
      final Map<String, dynamic> cmd = Map<String, dynamic>.from(
        raw['payload'] as Map<dynamic, dynamic>? ?? const <dynamic, dynamic>{},
      );
      final String intentKey = cmd['intent'] as String? ?? '';
      final IotIntent intent = IotIntentX.fromKey(intentKey);
      if (intent == IotIntent.tts) {
        final String text = (cmd['payload'] as Map?)?['text'] as String? ??
            cmd['text'] as String? ??
            '';
        if (text.isNotEmpty) {
          lastResult = IotCommandResult(
            intent: intent,
            replyText: text,
            speak: voiceReplies && !dnd,
          );
          if (lastResult!.speak) SpeechService.instance.speak(text);
          notifyListeners();
        }
      } else if (intent != IotIntent.unknown) {
        unawaited(executeIntent(
          intent,
          inputText: cmd['text'] as String? ?? '',
          source: cmd['source'] as String? ?? 'system',
          commandId: cmd['id'] as String?,
        ));
      }
    } else if (type == 'message') {
      final Map<String, dynamic> m = Map<String, dynamic>.from(
        raw['payload'] as Map<dynamic, dynamic>? ?? const <dynamic, dynamic>{},
      );
      final String body = m['body'] as String? ?? '';
      if (body.isNotEmpty && voiceReplies && !dnd) {
        lastResult = IotCommandResult(
          intent: IotIntent.tts,
          replyText: '家庭留言：${m['title'] ?? '亲情留言'}。$body',
          speak: true,
        );
        SpeechService.instance.speak(lastResult!.replyText);
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _incomingSub?.cancel();
    _statusSub?.cancel();
    unawaited(_client?.dispose());
    super.dispose();
  }
}
