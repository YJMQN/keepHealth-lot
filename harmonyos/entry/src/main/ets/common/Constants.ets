/**
 * 全局常量：服务端地址、家庭标识与意图枚举键（与 keepHealth-server / iot-dart 保持一致）。
 */
export class Constants {
  static readonly DEFAULT_SERVER_URL: string = 'http://127.0.0.1:8081';
  static readonly DEFAULT_API_TOKEN: string = 'kangban-demo-token';
  static readonly DEFAULT_FAMILY_ID: string = 'family-default';
  static readonly DEFAULT_DEVICE_NAME: string = '长辈华为手表';
  static readonly WAKE_WORDS: string[] = ['小康小康', '你好康伴', '您好康伴', '小伴'];

  static readonly INTENT_SOS: string = 'sos';
  static readonly INTENT_CANCEL_SOS: string = 'cancelSos';
  static readonly INTENT_CHECK_IN: string = 'checkIn';
  static readonly INTENT_MED_SUMMARY: string = 'medSummary';
  static readonly INTENT_MED_TAKEN: string = 'medTaken';
  static readonly INTENT_MEASURE_BP: string = 'measureBp';
  static readonly INTENT_MEASURE_SUGAR: string = 'measureSugar';
  static readonly INTENT_MEASURE_WEIGHT: string = 'measureWeight';
  static readonly INTENT_CALL_CHILD: string = 'callChild';
  static readonly INTENT_HEALTH_QUERY: string = 'healthQuery';
  static readonly INTENT_DOCTOR_ADVICE: string = 'doctorAdvice';
  static readonly INTENT_FALL_ON: string = 'fallOn';
  static readonly INTENT_FALL_OFF: string = 'fallOff';
  static readonly INTENT_AI_QUESTION: string = 'aiQuestion';
  static readonly INTENT_SYNC: string = 'sync';
  static readonly INTENT_TTS: string = 'tts';
  static readonly INTENT_UNKNOWN: string = 'unknown';

  static readonly SOURCE_VOICE: string = 'voice';
  static readonly SOURCE_BUTTON: string = 'button';
  static readonly SOURCE_HARDWARE: string = 'hardware';

  static readonly SENSITIVITY_HIGH: string = 'high';
  static readonly SENSITIVITY_MEDIUM: string = 'medium';
  static readonly SENSITIVITY_LOW: string = 'low';
}
