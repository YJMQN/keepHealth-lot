import { Constants } from '../common/Constants';

export enum IotIntent {
  SOS = 'sos',
  CANCEL_SOS = 'cancelSos',
  CHECK_IN = 'checkIn',
  MED_SUMMARY = 'medSummary',
  MED_TAKEN = 'medTaken',
  MEASURE_BP = 'measureBp',
  MEASURE_SUGAR = 'measureSugar',
  MEASURE_WEIGHT = 'measureWeight',
  CALL_CHILD = 'callChild',
  HEALTH_QUERY = 'healthQuery',
  DOCTOR_ADVICE = 'doctorAdvice',
  FALL_ON = 'fallOn',
  FALL_OFF = 'fallOff',
  AI_QUESTION = 'aiQuestion',
  TTS = 'tts',
  UNKNOWN = 'unknown'
}

export class IotIntentLabel {
  static of(intent: IotIntent): string {
    switch (intent) {
      case IotIntent.SOS: return '紧急呼救';
      case IotIntent.CANCEL_SOS: return '取消呼救';
      case IotIntent.CHECK_IN: return '一键报平安';
      case IotIntent.MED_SUMMARY: return '播报今日用药';
      case IotIntent.MED_TAKEN: return '服药打卡';
      case IotIntent.MEASURE_BP: return '测量血压';
      case IotIntent.MEASURE_SUGAR: return '测量血糖';
      case IotIntent.MEASURE_WEIGHT: return '测量体重';
      case IotIntent.CALL_CHILD: return '呼叫子女';
      case IotIntent.HEALTH_QUERY: return '查询健康状态';
      case IotIntent.DOCTOR_ADVICE: return '收听医生留言';
      case IotIntent.FALL_ON: return '开启跌倒守护';
      case IotIntent.FALL_OFF: return '关闭跌倒守护';
      case IotIntent.AI_QUESTION: return 'AI 健康问答';
      case IotIntent.TTS: return '亲情留言播报';
      default: return '待确认指令';
    }
  }

  static fromKey(key: string): IotIntent {
    switch (key) {
      case Constants.INTENT_SOS: return IotIntent.SOS;
      case Constants.INTENT_CANCEL_SOS: return IotIntent.CANCEL_SOS;
      case Constants.INTENT_CHECK_IN: return IotIntent.CHECK_IN;
      case Constants.INTENT_MED_SUMMARY: return IotIntent.MED_SUMMARY;
      case Constants.INTENT_MED_TAKEN: return IotIntent.MED_TAKEN;
      case Constants.INTENT_MEASURE_BP: return IotIntent.MEASURE_BP;
      case Constants.INTENT_MEASURE_SUGAR: return IotIntent.MEASURE_SUGAR;
      case Constants.INTENT_MEASURE_WEIGHT: return IotIntent.MEASURE_WEIGHT;
      case Constants.INTENT_CALL_CHILD: return IotIntent.CALL_CHILD;
      case Constants.INTENT_HEALTH_QUERY: return IotIntent.HEALTH_QUERY;
      case Constants.INTENT_DOCTOR_ADVICE: return IotIntent.DOCTOR_ADVICE;
      case Constants.INTENT_FALL_ON: return IotIntent.FALL_ON;
      case Constants.INTENT_FALL_OFF: return IotIntent.FALL_OFF;
      case Constants.INTENT_AI_QUESTION: return IotIntent.AI_QUESTION;
      case Constants.INTENT_TTS: return IotIntent.TTS;
      default: return IotIntent.UNKNOWN;
    }
  }
}
