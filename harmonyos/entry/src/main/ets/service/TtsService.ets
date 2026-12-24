import tts from '@ohos.tts';
import { BusinessError } from '@ohos.base';
import { Logger } from '../common/Logger';
import { Preferences } from '../common/Preferences';

/**
 * 华为端侧语音播报（@ohos.tts）。免打扰时普通播报跳过，SOS 紧急播报始终执行。
 */
export class TtsService {
  private static instance: TtsService | undefined = undefined;
  private engine: tts.TextToSpeechEngine | undefined = undefined;

  static getInstance(): TtsService {
    if (TtsService.instance === undefined) {
      TtsService.instance = new TtsService();
    }
    return TtsService.instance as TtsService;
  }

  private ensureEngine(): tts.TextToSpeechEngine | undefined {
    if (this.engine !== undefined) {
      return this.engine as tts.TextToSpeechEngine;
    }
    try {
      const info: tts.TTSInfo = {
        language: 'zh-CN',
        person: 0,
        online: 1
      };
      this.engine = tts.createEngine(info, (err: BusinessError) => {
        if (err) {
          Logger.warn('tts create failed', JSON.stringify(err));
        }
      });
      return this.engine as tts.TextToSpeechEngine;
    } catch (err) {
      Logger.warn('tts unavailable', JSON.stringify(err));
      return undefined;
    }
  }

  speak(text: string, urgent: boolean = false): void {
    if (text.trim().length === 0) {
      return;
    }
    if (!Preferences.get().voiceReplies) {
      return;
    }
    if (Preferences.get().dnd && !urgent) {
      return;
    }
    const engine: tts.TextToSpeechEngine | undefined = this.ensureEngine();
    if (engine === undefined) {
      return;
    }
    try {
      engine.speak(text, (err: BusinessError, value: number) => {
        if (err) {
          Logger.warn('tts speak failed', JSON.stringify(err));
        }
      });
    } catch (err) {
      Logger.warn('tts speak exception', JSON.stringify(err));
    }
  }

  stop(): void {
    if (this.engine !== undefined) {
      try {
        (this.engine as tts.TextToSpeechEngine).stop();
      } catch (err) {
        Logger.warn('tts stop failed', JSON.stringify(err));
      }
    }
  }

  testSpeaker(): void {
    this.speak('您好，我是康伴小康，语音播报正常。', true);
  }
}
