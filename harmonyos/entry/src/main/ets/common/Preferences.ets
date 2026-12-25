import dataPreferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { Constants } from './Constants';
import { Logger } from './Logger';

export interface DeviceSettings {
  serverUrl: string;
  apiToken: string;
  familyId: string;
  deviceToken: string;
  deviceName: string;
  voiceReplies: boolean;
  dnd: boolean;
  fallEnabled: boolean;
  fallSensitivity: string;
  emergencyPhone: string;
  largeText: boolean;
  highContrast: boolean;
}

export interface DeviceSettingsPatch {
  serverUrl?: string;
  apiToken?: string;
  familyId?: string;
  deviceToken?: string;
  deviceName?: string;
  voiceReplies?: boolean;
  dnd?: boolean;
  fallEnabled?: boolean;
  fallSensitivity?: string;
  emergencyPhone?: string;
  largeText?: boolean;
  highContrast?: boolean;
}

/**
 * 使用首选项持久化终端绑定信息与适老化设置。
 */
export class Preferences {
  private static readonly STORE_NAME: string = 'kangban_lot_settings';
  private static holder: dataPreferences.Preferences | undefined = undefined;
  private static cache: DeviceSettings = {
    serverUrl: Constants.DEFAULT_SERVER_URL,
    apiToken: Constants.DEFAULT_API_TOKEN,
    familyId: Constants.DEFAULT_FAMILY_ID,
    deviceToken: '',
    deviceName: Constants.DEFAULT_DEVICE_NAME,
    voiceReplies: true,
    dnd: false,
    fallEnabled: true,
    fallSensitivity: Constants.SENSITIVITY_MEDIUM,
    emergencyPhone: '13800002210',
    largeText: false,
    highContrast: false
  };

  static async init(context: common.UIAbilityContext): Promise<void> {
    try {
      this.holder = await dataPreferences.getPreferences(context, this.STORE_NAME);
      const stored: string = await this.holder.get('settings', '{}') as string;
      const parsed: Object = JSON.parse(stored) as Object;
      const obj: Record<string, Object> = parsed as Record<string, Object>;
      if (typeof obj['serverUrl'] === 'string') { this.cache.serverUrl = obj['serverUrl'] as string; }
      if (typeof obj['apiToken'] === 'string') { this.cache.apiToken = obj['apiToken'] as string; }
      if (typeof obj['familyId'] === 'string') { this.cache.familyId = obj['familyId'] as string; }
      if (typeof obj['deviceToken'] === 'string') { this.cache.deviceToken = obj['deviceToken'] as string; }
      if (typeof obj['deviceName'] === 'string') { this.cache.deviceName = obj['deviceName'] as string; }
      if (typeof obj['voiceReplies'] === 'boolean') { this.cache.voiceReplies = obj['voiceReplies'] as boolean; }
      if (typeof obj['dnd'] === 'boolean') { this.cache.dnd = obj['dnd'] as boolean; }
      if (typeof obj['fallEnabled'] === 'boolean') { this.cache.fallEnabled = obj['fallEnabled'] as boolean; }
      if (typeof obj['fallSensitivity'] === 'string') { this.cache.fallSensitivity = obj['fallSensitivity'] as string; }
      if (typeof obj['emergencyPhone'] === 'string') { this.cache.emergencyPhone = obj['emergencyPhone'] as string; }
      if (typeof obj['largeText'] === 'boolean') { this.cache.largeText = obj['largeText'] as boolean; }
      if (typeof obj['highContrast'] === 'boolean') { this.cache.highContrast = obj['highContrast'] as boolean; }
    } catch (err) {
      Logger.error('Preferences init failed', JSON.stringify(err));
    }
  }

  static get(): DeviceSettings {
    return this.cache;
  }

  static async update(patch: DeviceSettingsPatch): Promise<DeviceSettings> {
    this.cache = Object.assign({}, this.cache, patch) as DeviceSettings;
    try {
      if (this.holder !== undefined) {
        await this.holder.put('settings', JSON.stringify(this.cache));
        await this.holder.flush();
      }
    } catch (err) {
      Logger.error('Preferences update failed', JSON.stringify(err));
    }
    return this.cache;
  }
}
