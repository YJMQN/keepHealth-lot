import '../models/iot.dart';

/// 物联网端自然语言指令解析器（纯 Dart 规则引擎，离线可用、可单测）。
///
/// 设计原则：紧急呼救优先级最高（“我头晕难受，救命”必须先判 SOS），
/// 先剥离唤醒词（小康小康 / 你好康伴等），再按意图优先级匹配。
class IotCommandParser {
  IotCommandParser._();

  static final List<RegExp> _wakePatterns = <RegExp>[
    RegExp(r'^(你好|您好)?(小康|康伴|小伴)[，,。、\s]*'),
  ];

  static String stripWakeWord(String raw) {
    String s = raw.trim();
    // 多次剥离句首唤醒词，兼容“小康小康，小康，量血压”
    for (int i = 0; i < 3; i++) {
      String next = s;
      for (final RegExp re in _wakePatterns) {
        next = next.replaceFirst(re, '');
      }
      next = next.replaceFirst(RegExp(r'^[，,。、\s]+'), '');
      if (next == s) break;
      s = next;
    }
    return s.isEmpty ? raw.trim() : s;
  }

  static bool _has(String text, String pattern) =>
      RegExp(pattern, caseSensitive: false).hasMatch(text);

  /// 解析一句语音/文字指令。
  static IotIntent parse(String raw) {
    final String text = stripWakeWord(raw);

    // 1. 紧急呼救（最高优先级）
    if (_has(text,
        r'救命|求救|紧急呼叫|紧急求助|呼叫120|拨打120|打120|SOS|快救我|救救我|摔倒了|跌倒了|摔了一跤|摔倒(?!监测|守护|检测)|跌倒(?!监测|守护|检测)|起不来|昏倒|晕倒|胸口疼|胸痛|喘不上气|呼吸困难')) {
      return IotIntent.sos;
    }
    // 2. 误触撤回
    if (_has(text, r'取消呼救|取消报警|取消求助|撤销求救|误触|按错了.*取消')) {
      return IotIntent.cancelSos;
    }
    // 3. 关闭/开启跌倒监测（先于普通开关）
    if (_has(text, r'关闭跌倒|关掉跌倒|停止跌倒')) {
      return IotIntent.fallOff;
    }
    if (_has(text, r'打开跌倒|开启跌倒|启动跌倒')) {
      return IotIntent.fallOn;
    }
    // 4. 报平安（“我没事”单独出现视为报平安）
    if (_has(text, r'报平安|平安无事|我很平安|我今天很好') ||
        RegExp(r'^(我)?没事(了|啦|呀)?[吧吗呢啊!！。]*$').hasMatch(text)) {
      return IotIntent.checkIn;
    }
    // 5. 吃药打卡（先于用药播报，避免“我吃药了吗”误判）
    if (_has(text, r'已经吃药|吃过药了|我吃药了|刚吃药|刚吃完药|吃完了药|药已经吃了|帮我打卡.*药|吃药打卡|打卡吃药|把药吃了')) {
      return IotIntent.medTaken;
    }
    // 6. 用药播报/提醒
    if (_has(text, r'什么药|吃药提醒|用药提醒|该吃药|吃药时间|播报.*药|读一下药|今天.*药|药.*没吃|几点吃药|药怎么吃')) {
      return IotIntent.medSummary;
    }
    // 7. 设备测量
    if (_has(text, r'测.*血压|量.*血压|血压.*测|测个血压')) {
      return IotIntent.measureBp;
    }
    if (_has(text, r'测.*血糖|量.*血糖|血糖.*测|测个血糖')) {
      return IotIntent.measureSugar;
    }
    if (_has(text, r'称.*体重|量.*体重|测.*体重')) {
      return IotIntent.measureWeight;
    }
    // 8. 亲情呼叫（注意“血压高打电话给医生”不强制绑亲情号，仍按呼叫处理并给联系人）
    if (_has(text, r'打电话|拨号|联系.*女儿|联系.*儿子|找女儿|找儿子|叫女儿|叫儿子|给女儿|给儿子|打给|亲情通话|呼叫家人|呼叫子女|呼叫孩子')) {
      return IotIntent.callChild;
    }
    // 9. 医生留言
    if (_has(text, r'医生留言|医嘱|医生说什么|医生.*建议.*听|李医生.*说')) {
      return IotIntent.doctorAdvice;
    }
    // 10. 健康状态查询
    if (_has(text, r'血压多少|血压怎么样|血糖多少|身体怎么样|今日摘要|今天状态|健康摘要|报一下.*健康|我最近怎么样')) {
      return IotIntent.healthQuery;
    }
    // 11. 常见健康问法交给 AI 助手
    if (_has(text, r'能不能|可以.*吗|为什么|怎么办|吃什么|怎么吃|注意什么|高血压|糖尿病|失眠|血压高|血糖高|血脂|骨质疏松|养生')) {
      return IotIntent.aiQuestion;
    }
    return IotIntent.unknown;
  }
}
