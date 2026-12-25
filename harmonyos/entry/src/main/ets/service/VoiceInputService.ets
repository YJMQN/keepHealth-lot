import recognizer from '@ohos.speech.recognizer';
import { BusinessError } from '@ohos.base';
import { Logger } from '../common/Logger';

export type VoiceResultCallback = (text: string, isFinal: boolean) => void;
export type VoiceStateCallback = (listening: boolean, message: string) => void;

/**
 * 华为端侧语音识别（@ohos.speech.recognizer，zh-CN）。
 * 若设备不支持或权限被拒，回调给出明确提示，UI 自动降级为按钮/文字快捷短语。
 */
export class VoiceInputService {
  private static instance: VoiceInputService | undefined = undefined;
  private engine: recognizer.RecognizerEngine | undefined = undefined;
  private listening: boolean = false;

  static getInstance(): VoiceInputService {
    if (VoiceInputService.instance === undefined) {
      VoiceInputService.instance = new VoiceInputService();
    }
    return VoiceInputService.instance as VoiceInputService;
  }

  isListening(): boolean {
    return this.listening;
  }

  /** 检测系统端侧语音识别能力，不可用则 UI 直接展示快捷短语降级入口。 */
  isAvailable(): boolean {
    try {
      return canIUse('SystemCapability.AI.SpeechRecognizer');
    } catch (err) {
      Logger.warn('speech capability probe failed', JSON.stringify(err));
      return false;
    }
  }

  start(onResult: VoiceResultCallback, onState: VoiceStateCallback): void {
    try {
      if (this.engine === undefined) {
        const params: recognizer.RecognizerParams = {
          language: 'zh-CN',
          loc: 'CN',
          audioPath: '',
          offlineMode: false
        };
        recognizer.createEngine(params, (err: BusinessError, engine: recognizer.RecognizerEngine) => {
          if (err) {
            onState(false, '语音引擎不可用，请使用大按钮一键触达');
            return;
          }
          this.engine = engine;
          this.bindEvents(engine, onResult, onState);
          this.beginListening(onState);
        });
        return;
      }
      this.bindEvents(this.engine as recognizer.RecognizerEngine, onResult, onState);
      this.beginListening(onState);
    } catch (err) {
      Logger.error('voice start failed', JSON.stringify(err));
      onState(false, '语音识别暂不可用，请使用大按钮一键触达');
    }
  }

  private bindEvents(engine: recognizer.RecognizerEngine, onResult: VoiceResultCallback,
    onState: VoiceStateCallback): void {
    engine.on('result', (result: recognizer.RecognizerResult) => {
      const text: string = result.result === undefined ? '' : result.result[0];
      if (text.length > 0) {
        onResult(text, true);
      }
    });
    engine.on('complete', (result: recognizer.RecognizerResult) => {
      const text: string = result.result === undefined ? '' : result.result[0];
      if (text.length > 0) {
        onResult(text, true);
      }
      this.listening = false;
      onState(false, '识别完成');
    });
    engine.on('error', (err: BusinessError) => {
      this.listening = false;
      Logger.warn('voice error', JSON.stringify(err));
      onState(false, '未听清，请再说一次或点击大按钮');
    });
  }

  private beginListening(onState: VoiceStateCallback): void {
    if (this.engine === undefined) {
      return;
    }
    const info: recognizer.StartListeningInfo = {
      langue: 'zh-CN',
      loc: 'CN',
      scene: 'main',
      mode: 0
    };
    try {
      (this.engine as recognizer.RecognizerEngine).startListening(info);
      this.listening = true;
      onState(true, '正在聆听，请说话…');
    } catch (err) {
      this.listening = false;
      Logger.error('startListening failed', JSON.stringify(err));
      onState(false, '麦克风未授权或不可用，请使用大按钮');
    }
  }

  stop(): void {
    if (this.engine !== undefined && this.listening) {
      try {
        (this.engine as recognizer.RecognizerEngine).stopListening();
      } catch (err) {
        Logger.warn('stopListening failed', JSON.stringify(err));
      }
    }
    this.listening = false;
  }

  release(): void {
    this.stop();
    if (this.engine !== undefined) {
      try {
        (this.engine as recognizer.RecognizerEngine).release();
      } catch (err) {
        Logger.warn('release voice engine failed', JSON.stringify(err));
      }
      this.engine = undefined;
    }
  }
}
