import { Constants } from '../common/Constants';
import { IotIntent } from '../model/IotIntent';

/**
 * 物联网端自然语言指令解析器（ArkTS 版，与 iot-dart 的规则完全对齐）。
 * - 先剥离唤醒词（小康小康 / 你好康伴 / 小伴）
 * - 紧急呼救优先级最高，且排除“打开跌倒监测”等歧义
 */
export class IotCommandParser {
  private static readonly WAKE_PATTERN: RegExp = /^(你好|您好)?(小康|康伴|小伴)[，,。、\s]*/;

  static stripWakeWord(raw: string): string {
    let s: string = raw.trim();
    for (let i: number = 0; i < 3; i++) {
      let next: string = s.replace(IotCommandParser.WAKE_PATTERN, '');
      next = next.replace(/^[，,。、\s]+/, '');
      if (next === s) {
        break;
      }
      s = next;
    }
    return s.length === 0 ? raw.trim() : s;
  }

  private static has(text: string, pattern: string): boolean {
    return new RegExp(pattern, 'i').test(text);
  }

  static parse(raw: string): IotIntent {
    const text: string = IotCommandParser.stripWakeWord(raw);

    // 1. 紧急呼救（最高优先级）
    if (IotCommandParser.has(text,
      '救命|求救|紧急呼叫|紧急求助|呼叫120|拨打120|打120|SOS|快救我|救救我|摔倒了|跌倒了|摔了一跤|摔倒(?!监测|守护|检测)|跌倒(?!监测|守护|检测)|起不来|昏倒|晕倒|胸口疼|胸痛|喘不上气|呼吸困难')) {
      return IotIntent.SOS;
    }
    // 2. 误触撤回
    if (IotCommandParser.has(text, '取消呼救|取消报警|取消求助|撤销求救|误触|按错了.*取消')) {
      return IotIntent.CANCEL_SOS;
    }
    // 3. 跌倒开关（先于普通解除/开启）
    if (IotCommandParser.has(text, '关闭跌倒|关掉跌倒|停止跌倒')) {
      return IotIntent.FALL_OFF;
    }
    if (IotCommandParser.has(text, '打开跌倒|开启跌倒|启动跌倒')) {
      return IotIntent.FALL_ON;
    }
    // 4. 报平安
    if (IotCommandParser.has(text, '报平安|我没事|报个平安|平安打卡')) {
      return IotIntent.CHECK_IN;
    }
    // 5. 服药
    if (IotCommandParser.has(text, '吃过药|吃过了|服药打卡|已服药|吃完药')) {
      return IotIntent.MED_TAKEN;
    }
    if (IotCommandParser.has(text, '吃什么药|用药提醒|今日用药|该吃药|药怎么吃')) {
      return IotIntent.MED_SUMMARY;
    }
    // 6. 测量
    if (IotCommandParser.has(text, '血压|量压')) {
      return IotIntent.MEASURE_BP;
    }
    if (IotCommandParser.has(text, '血糖')) {
      return IotIntent.MEASURE_SUGAR;
    }
    if (IotCommandParser.has(text, '体重|称重')) {
      return IotIntent.MEASURE_WEIGHT;
    }
    // 7. 亲情呼叫
    if (IotCommandParser.has(text, '打电话|联系.*(儿子|女儿|家人)|呼叫.*(儿子|女儿)|打给')) {
      return IotIntent.CALL_CHILD;
    }
    // 8. 医嘱与健康查询
    if (IotCommandParser.has(text, '医生.*(留言|说什么|医嘱)|最新医嘱')) {
      return IotIntent.DOCTOR_ADVICE;
    }
    if (IotCommandParser.has(text, '身体怎么样|健康状态|最近怎么样|我的健康|查一下健康')) {
      return IotIntent.HEALTH_QUERY;
    }
    // 9. 兜底健康问答
    if (IotCommandParser.has(text, '能不能吃|怎么办|注意什么|吃什么好|高血压|糖尿病|血糖高|血压高|头晕|感冒|吃药|养生')) {
      return IotIntent.AI_QUESTION;
    }
    return IotIntent.UNKNOWN;
  }

  static quickPhrases(): string[] {
    return [
      '小康小康，帮我量一下血压',
      '今天该吃什么药？',
      '帮我报平安',
      '给女儿打个电话',
      '打开跌倒监测',
      '小康小康，救命我摔倒了'
    ];
  }
}
