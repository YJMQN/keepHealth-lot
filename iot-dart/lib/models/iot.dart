/// 物联网端可识别的语音/按钮意图。
enum IotIntent {
  sos,
  cancelSos,
  checkIn,
  medSummary,
  medTaken,
  measureBp,
  measureSugar,
  measureWeight,
  callChild,
  healthQuery,
  doctorAdvice,
  fallOn,
  fallOff,
  aiQuestion,
  tts,
  sync,
  unknown,
}

extension IotIntentX on IotIntent {
  String get key {
    switch (this) {
      case IotIntent.sos:
        return 'sos';
      case IotIntent.cancelSos:
        return 'cancelSos';
      case IotIntent.checkIn:
        return 'checkIn';
      case IotIntent.medSummary:
        return 'medSummary';
      case IotIntent.medTaken:
        return 'medTaken';
      case IotIntent.measureBp:
        return 'measureBp';
      case IotIntent.measureSugar:
        return 'measureSugar';
      case IotIntent.measureWeight:
        return 'measureWeight';
      case IotIntent.callChild:
        return 'callChild';
      case IotIntent.healthQuery:
        return 'healthQuery';
      case IotIntent.doctorAdvice:
        return 'doctorAdvice';
      case IotIntent.fallOn:
        return 'fallOn';
      case IotIntent.fallOff:
        return 'fallOff';
      case IotIntent.aiQuestion:
        return 'aiQuestion';
      case IotIntent.tts:
        return 'tts';
      case IotIntent.sync:
        return 'sync';
      case IotIntent.unknown:
        return 'unknown';
    }
  }

  String get label {
    switch (this) {
      case IotIntent.sos:
        return '紧急呼救';
      case IotIntent.cancelSos:
        return '取消呼救';
      case IotIntent.checkIn:
        return '一键报平安';
      case IotIntent.medSummary:
        return '播报今日用药';
      case IotIntent.medTaken:
        return '服药打卡';
      case IotIntent.measureBp:
        return '测量血压';
      case IotIntent.measureSugar:
        return '测量血糖';
      case IotIntent.measureWeight:
        return '测量体重';
      case IotIntent.callChild:
        return '呼叫子女';
      case IotIntent.healthQuery:
        return '查询健康状态';
      case IotIntent.doctorAdvice:
        return '收听医生留言';
      case IotIntent.fallOn:
        return '开启跌倒守护';
      case IotIntent.fallOff:
        return '关闭跌倒守护';
      case IotIntent.aiQuestion:
        return 'AI 健康问答';
      case IotIntent.tts:
        return '语音留言播报';
      case IotIntent.sync:
        return '远端状态同步';
      case IotIntent.unknown:
        return '待确认指令';
    }
  }

  static IotIntent fromKey(String? key) {
    for (final IotIntent v in IotIntent.values) {
      if (v.key == key) return v;
    }
    return IotIntent.unknown;
  }
}

/// 一条终端触达记录：语音、屏幕大按钮或机身实体键。
class IotEvent {
  IotEvent({
    required this.id,
    required this.time,
    required this.source,
    required this.inputText,
    required this.intent,
    required this.replyText,
    this.success = true,
  });

  final String id;
  final DateTime time;

  /// voice（语音输入）/ button（屏幕按钮）/ hardware（机身实体键）
  final String source;
  final String inputText;
  final IotIntent intent;
  final String replyText;
  final bool success;

  String get sourceLabel {
    switch (source) {
      case 'voice':
        return '语音';
      case 'hardware':
        return '机身键';
      case 'child':
        return '子女端';
      default:
        return '一键';
    }
  }

  factory IotEvent.fromJson(Map<String, dynamic> json) => IotEvent(
        id: json['id'] as String? ?? '',
        time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
        source: json['source'] as String? ?? 'button',
        inputText: json['inputText'] as String? ?? '',
        intent: IotIntentX.fromKey(json['intent'] as String?),
        replyText: json['replyText'] as String? ?? '',
        success: json['success'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'time': time.toIso8601String(),
        'source': source,
        'inputText': inputText,
        'intent': intent.key,
        'replyText': replyText,
        'success': success,
      };
}

/// 一次指令执行结果，供 UI 展示与播报。
class IotCommandResult {
  IotCommandResult({
    required this.intent,
    required this.replyText,
    this.success = true,
    this.speak = true,
    this.actionPhone,
    this.actionRoute,
    this.record,
  });

  final IotIntent intent;
  final String replyText;
  final bool success;

  /// 是否交给扬声器朗读（夜间免打扰时非紧急指令为 false）。
  final bool speak;

  /// 需要跳转拨号（如 tel:xxx）的电话号码。
  final String? actionPhone;

  /// 建议跳转的 App 内页面。
  final String? actionRoute;

  /// 本次测量产生的新健康记录。
  /// 测量生成的数据（与 keepHealth-server telemetry 结构一致）。
  final Map<String, dynamic>? record;
}
