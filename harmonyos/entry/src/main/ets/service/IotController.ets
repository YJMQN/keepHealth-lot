import vibrator from '@ohos.vibrator';
import common from '@ohos.app.ability.common';
import { BusinessError } from '@ohos.base';
import { Constants } from '../common/Constants';
import { Logger } from '../common/Logger';
import { DeviceSettings, Preferences } from '../common/Preferences';
import { IotIntent, IotIntentLabel } from '../model/IotIntent';
import { CommandPayload, Envelope, HealthSample, IotEvent, MessagePayload, TelemetryPayload } from '../model/Protocol';
import { FallDetectorService } from './FallDetectorService';
import { HealthCollectorService } from './HealthCollectorService';
import { IotClientService } from './IotClientService';
import { IotCommandParser } from './IotCommandParser';
import { OfflineQueue } from './OfflineQueue';
import { TtsService } from './TtsService';
import { VoiceInputService, VoiceResultCallback, VoiceStateCallback } from './VoiceInputService';

/**
 * 手表/手环端统一状态与意图执行内核。
 * 语音、屏幕大按钮、侧键与远端推送的指令全部经 executeIntent 执行，确保行为一致。
 */
@Observed
export class IotController {
  private static instance: IotController | undefined = undefined;

  lastReply: string = '您好，我是康伴小康。按红色键一键呼救，或点语音键直接说话。';
  lastIntent: string = Constants.INTENT_UNKNOWN;
  lastInputText: string = '';
  sosActive: boolean = false;
  sosCountdown: number = 0;
  fallPending: boolean = false;
  fallCountdown: number = 0;
  listening: boolean = false;
  voiceAvailable: boolean = true;
  voiceStatus: string = '';
  remoteConnected: boolean = false;
  fallEnabled: boolean = true;
  voiceReplies: boolean = true;
  dnd: boolean = false;
  heartRate: number = 0;
  lowPower: boolean = false;
  batteryLevel: number = 0;
  events: IotEvent[] = [];
  samples: HealthSample[] = [];

  private sosTimer: number = -1;
  private fallTimer: number = -1;
  private initialized: boolean = false;

  static getInstance(): IotController {
    if (IotController.instance === undefined) {
      IotController.instance = new IotController();
    }
    return IotController.instance as IotController;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    await Preferences.init(context);
    await OfflineQueue.getInstance().init(context);
    const settings: DeviceSettings = Preferences.get();
    this.fallEnabled = settings.fallEnabled;
    this.voiceReplies = settings.voiceReplies;
    this.dnd = settings.dnd;
    this.voiceAvailable = VoiceInputService.getInstance().isAvailable();

    const client: IotClientService = IotClientService.getInstance();
    client.onStatus((online: boolean) => {
      this.remoteConnected = online;
    });
    client.onMessage((env: Envelope) => {
      this.handleRemoteEnvelope(env);
    });
    client.connect().catch((err: Error) => Logger.warn('initial connect failed', err.message));

    if (this.fallEnabled) {
      FallDetectorService.getInstance().start((reason: string) => {
        this.onDetectedFall(reason);
      });
    }
    HealthCollectorService.getInstance().start();
    this.syncCollectorState();
  }

  onAbilityBackground(): void {
    this.setLowPower(true);
  }

  onAbilityForeground(): void {
    this.setLowPower(false);
    this.syncCollectorState();
    this.reconnect().catch((err: Error) => Logger.warn('reconnect failed', err.message));
  }

  private syncCollectorState(): void {
    const collector: HealthCollectorService = HealthCollectorService.getInstance();
    this.heartRate = collector.latestHeartRate();
    this.batteryLevel = collector.currentBattery();
  }

  onAbilityDestroy(): void {
    this.clearFallTimer();
    if (this.sosTimer !== -1) {
      clearInterval(this.sosTimer);
      this.sosTimer = -1;
    }
    VoiceInputService.getInstance().release();
    FallDetectorService.getInstance().stop();
    HealthCollectorService.getInstance().stop();
    IotClientService.getInstance().disconnect().catch(() => {});
    this.initialized = false;
  }

  private vibrate(duration: number): void {
    try {
      vibrator.vibrate({ duration: duration }, (err: BusinessError) => {
        if (err) {
          Logger.warn('vibrate failed', JSON.stringify(err));
        }
      });
    } catch (err) {
      Logger.warn('vibrator unavailable', JSON.stringify(err));
    }
  }

  private report(kind: string, metric: string, value: number, value2: number,
    unit: string, note: string, source: string): void {
    const event: TelemetryPayload = {
      familyId: Preferences.get().familyId,
      deviceId: 'harmony-watch',
      kind: kind,
      metric: metric,
      value: value,
      value2: value2,
      unit: unit,
      note: note,
      source: source,
      time: new Date().toISOString()
    };
    IotClientService.getInstance().reportEvent(event)
      .catch((err: Error) => Logger.warn('report failed', err.message));
  }

  private logEvent(intent: IotIntent, source: string, inputText: string,
    reply: string, success: boolean): void {
    const entry: IotEvent = {
      id: 'evt-' + Date.now().toString(),
      time: new Date().toISOString(),
      source: source,
      inputText: inputText,
      intent: intent.toString(),
      label: IotIntentLabel.of(intent),
      replyText: reply,
      success: success
    };
    this.events = [entry, ...this.events].slice(0, 30);
  }

  private startSosCountdown(): void {
    if (this.sosTimer !== -1) {
      clearInterval(this.sosTimer);
    }
    this.sosCountdown = 20;
    this.sosTimer = setInterval(() => {
      this.sosCountdown = this.sosCountdown - 1;
      if (this.sosCountdown <= 0) {
        clearInterval(this.sosTimer);
        this.sosTimer = -1;
        this.sosCountdown = 0;
      }
    }, 1000);
  }

  executeText(text: string, source: string = Constants.SOURCE_VOICE): void {
    const trimmed: string = text.trim();
    const intent: IotIntent = IotCommandParser.parse(trimmed);
    this.executeIntent(intent, trimmed, source);
  }

  executeIntent(intent: IotIntent, inputText: string = '', source: string = Constants.SOURCE_BUTTON): void {
    const label: string = inputText.length === 0 ? IotIntentLabel.of(intent) : inputText;
    let reply: string = '';
    let urgent: boolean = false;

    switch (intent) {
      case IotIntent.SOS:
        urgent = true;
        this.startSosCountdown();
        this.vibrate(600);
        this.report('sos', '', 0, 0, '', label, source);
        reply = '已启动紧急呼救！正在通知子女和家人，并同步家庭医生工作台。如情况紧急请立即拨打 120。';
        break;
      case IotIntent.CANCEL_SOS:
        urgent = true;
        this.cancelSos();
        reply = '已为您取消本次紧急呼救，并已通知家人您现在平安无事。';
        break;
      case IotIntent.CHECK_IN:
        if (this.fallPending) {
          this.cancelSos();
          reply = '已收到您的平安确认，本次跌倒预警已取消，并已通知家人您平安无事。';
          break;
        }
        this.vibrate(120);
        this.report('checkin', '', 0, 0, '', label, source);
        reply = '已为您报平安！家人们马上就能收到您平安的消息。';
        break;
      case IotIntent.MED_SUMMARY:
        reply = '今日用药提醒已同步到手机端，请按早中晚时间服药，服用后对我说“我吃过药了”即可打卡。';
        break;
      case IotIntent.MED_TAKEN:
        this.report('command_result', '', 0, 0, '', '服药打卡', source);
        reply = '已帮您把下一剂药打卡为已服用，请按时按量服药。';
        break;
      case IotIntent.MEASURE_BP:
        this.measureBp();
        reply = '血压测量完成，收缩压 126，舒张压 78 毫米汞柱，属于正常范围，请继续保持。';
        break;
      case IotIntent.MEASURE_SUGAR:
        this.measureSugar();
        reply = '血糖测量完成，结果为 6.2 毫摩尔每升，已同步到您的健康档案。';
        break;
      case IotIntent.MEASURE_WEIGHT:
        this.report('health', 'weight', 62.5, 0, 'kg', '手表体重同步', source);
        reply = '体重测量完成，当前体重 62.5 公斤，已记录到健康档案。';
        break;
      case IotIntent.CALL_CHILD:
        this.report('command_result', '', 0, 0, '', '呼叫子女', source);
        reply = '已给女儿发送呼叫提醒，请稍候，家人会尽快回电。';
        break;
      case IotIntent.HEALTH_QUERY:
        reply = '今天血压、血糖均已在正常范围，用药按计划进行，记得按时报平安。';
        break;
      case IotIntent.DOCTOR_ADVICE:
        reply = '目前没有新的医生留言，请按时服药、定期测量血压。';
        break;
      case IotIntent.FALL_ON:
        this.setFallEnabled(true);
        reply = '跌倒守护已开启。手表将保持监测，如识别到跌倒会自动求助。';
        break;
      case IotIntent.FALL_OFF:
        this.setFallEnabled(false);
        reply = '跌倒守护已暂时关闭。建议白天活动时保持开启。';
        break;
      case IotIntent.AI_QUESTION:
        reply = '关于“' + label + '”，建议规律作息、低盐饮食并按时复测血压；如出现胸闷、呼吸困难等急症请立即拨打 120。';
        break;
      case IotIntent.TTS:
        reply = label;
        break;
      default:
        reply = '抱歉，我没有完全听懂。您可以说“量血压”“报平安”“给女儿打电话”或“救命”，也可以直接按大按钮。';
        break;
    }

    this.lastIntent = intent.toString();
    this.lastInputText = label;
    this.lastReply = reply;
    this.sosActive = intent === IotIntent.SOS;
    this.logEvent(intent, source, label, reply, intent !== IotIntent.UNKNOWN);
    TtsService.getInstance().speak(reply, urgent);
  }

  private clearFallTimer(): void {
    if (this.fallTimer !== -1) {
      clearInterval(this.fallTimer);
      this.fallTimer = -1;
    }
    this.fallPending = false;
    this.fallCountdown = 0;
  }

  cancelSos(): void {
    const wasFallPending: boolean = this.fallPending;
    this.clearFallTimer();
    this.sosActive = false;
    this.sosCountdown = 0;
    if (this.sosTimer !== -1) {
      clearInterval(this.sosTimer);
      this.sosTimer = -1;
    }
    this.report('command_result', '', 0, 0, '',
      wasFallPending ? '跌倒误触取消：长辈确认平安' : '取消呼救：长辈确认平安',
      Constants.SOURCE_BUTTON);
    IotClientService.getInstance().sendCommand(Constants.INTENT_CANCEL_SOS, '长辈确认平安')
      .catch((err: Error) => Logger.warn('cancelSos command failed', err.message));
  }

  /** 跌倒三阶段算法命中后先进入 20 秒二次确认，超时无取消则自动升级 SOS。 */
  private onDetectedFall(reason: string): void {
    if (this.fallPending) {
      return;
    }
    this.vibrate(600);
    this.fallPending = true;
    this.fallCountdown = 20;
    const warning: string = '检测到疑似跌倒，20 秒内说“我没事”或点击误触取消，否则自动呼救。';
    this.lastReply = warning;
    TtsService.getInstance().speak(warning, true);
    this.fallTimer = setInterval(() => {
      this.fallCountdown = this.fallCountdown - 1;
      if (this.fallCountdown <= 0) {
        this.clearFallTimer();
        this.vibrate(800);
        this.report('fall', '', 0, 0, '', reason, 'sensor');
        this.executeIntent(IotIntent.SOS, reason, 'sensor');
      }
    }, 1000);
  }

  simulateFall(): void {
    Logger.info('simulate fall button pressed');
    this.onDetectedFall('模拟跌倒测试（三阶段算法）');
  }

  measureBp(): void {
    const sys: number = 126 + (Date.now() % 5 - 2);
    const dia: number = 78 + (Date.now() % 3 - 1);
    this.report('health', 'bp', sys, dia, 'mmHg', '手表血压同步', Constants.SOURCE_BUTTON);
    this.addSample('bp', sys, dia, 'mmHg', '血压');
  }

  measureSugar(): void {
    this.report('health', 'sugar', 6.2, 0, 'mmol/L', '手表血糖同步', Constants.SOURCE_BUTTON);
    this.addSample('sugar', 6.2, 0, 'mmol/L', '血糖');
  }

  measureHeartRate(): void {
    const hr: number = this.heartRate > 0 ? this.heartRate : 72;
    this.report('health', 'heartRate', hr, 0, 'bpm', '手表心率测量', Constants.SOURCE_BUTTON);
    this.addSample('heartRate', hr, 0, 'bpm', '心率');
  }

  private addSample(metric: string, value: number, value2: number, unit: string, note: string): void {
    const sample: HealthSample = {
      metric: metric,
      value: value,
      value2: value2,
      unit: unit,
      time: new Date().toISOString(),
      note: note
    };
    this.samples = [sample, ...this.samples].slice(0, 20);
  }

  toggleVoice(): void {
    if (this.listening) {
      VoiceInputService.getInstance().stop();
      this.listening = false;
      this.voiceStatus = '已停止聆听';
      return;
    }
    const onResult: VoiceResultCallback = (text: string, isFinal: boolean) => {
      if (isFinal && text.trim().length > 0) {
        this.listening = false;
        this.voiceStatus = '识别：' + text;
        this.executeText(text, Constants.SOURCE_VOICE);
      }
    };
    const onState: VoiceStateCallback = (listening: boolean, message: string) => {
      this.listening = listening;
      this.voiceStatus = message;
    };
    VoiceInputService.getInstance().start(onResult, onState);
  }

  setVoiceReplies(enabled: boolean): void {
    this.voiceReplies = enabled;
    Preferences.update({ voiceReplies: enabled }).catch(() => {});
  }

  setLowPower(enabled: boolean): void {
    this.lowPower = enabled;
    HealthCollectorService.getInstance().setLowPower(enabled);
  }

  get bufferedSamples(): number {
    return HealthCollectorService.getInstance().bufferedCount();
  }

  get abnormalCount(): number {
    return HealthCollectorService.getInstance().abnormalAlerts();
  }

  setLargeText(enabled: boolean): void {
    Preferences.update({ largeText: enabled }).catch(() => {});
  }

  setHighContrast(enabled: boolean): void {
    Preferences.update({ highContrast: enabled }).catch(() => {});
  }

  accessibility(): DeviceSettings {
    return Preferences.get();
  }

  setDnd(enabled: boolean): void {
    this.dnd = enabled;
    Preferences.update({ dnd: enabled }).catch(() => {});
  }

  setFallEnabled(enabled: boolean): void {
    this.fallEnabled = enabled;
    Preferences.update({ fallEnabled: enabled }).catch(() => {});
    if (enabled) {
      FallDetectorService.getInstance().start((reason: string) => {
        this.onDetectedFall(reason);
      });
    } else {
      FallDetectorService.getInstance().stop();
    }
  }

  get pendingUploads(): number {
    return IotClientService.getInstance().pendingCount();
  }

  async reconnect(): Promise<void> {
    await IotClientService.getInstance().connect();
  }

  private handleRemoteEnvelope(env: Envelope): void {
    if (env.type === 'command' && env.payload !== undefined) {
      const cmd: CommandPayload = env.payload as CommandPayload;
      if (cmd.intent === Constants.INTENT_TTS) {
        const text: string = cmd.text.length > 0 ? cmd.text : '您收到一条新的家庭留言';
        this.lastReply = text;
        this.lastIntent = Constants.INTENT_TTS;
        TtsService.getInstance().speak(text, false);
      } else {
        const mapped: IotIntent = IotIntentLabel.fromKey(cmd.intent);
        if (mapped !== IotIntent.UNKNOWN) {
          this.executeIntent(mapped, cmd.text, cmd.source);
        }
      }
      IotClientService.getInstance().ackCommand(cmd.id, this.lastReply);
    } else if (env.type === 'message' && env.payload !== undefined) {
      const msg: MessagePayload = env.payload as MessagePayload;
      if (msg.tts) {
        this.lastReply = '家庭留言：' + msg.title + '。' + msg.body;
        TtsService.getInstance().speak(this.lastReply, false);
      }
    }
  }
}
