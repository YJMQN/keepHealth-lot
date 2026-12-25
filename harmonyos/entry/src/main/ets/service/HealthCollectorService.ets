import sensor from '@ohos.sensor';
import batteryInfo from '@ohos.batteryInfo';
import { BusinessError } from '@ohos.base';
import { Logger } from '../common/Logger';
import { Preferences } from '../common/Preferences';
import { IotClientService } from './IotClientService';
import { TelemetryPayload } from '../model/Protocol';

/**
 * 手表/手环健康数据采集：心率传感器缓冲批量同步、异常心率告警、电量周期上报。
 * 后台/息屏启用低功耗策略降低上报频率，但 SOS 一键触达始终即时响应；
 * 无传感器时允许手动录入演示读数，保证长辈交互零死路。
 */
export class HealthCollectorService {
  private static instance: HealthCollectorService | undefined = undefined;
  private static readonly HR_HIGH: number = 120;
  private static readonly HR_LOW: number = 50;
  private static readonly MAX_BUFFER: number = 60;

  private monitoring: boolean = false;
  private heartbeat: number = 0;
  private healthTimer: number = -1;
  private batteryTimer: number = -1;
  private lowPower: boolean = false;
  private hrBuffer: number[] = [];
  private abnormalCount: number = 0;
  private lastAbnormalAt: number = 0;
  private batteryLevel: number = 0;

  static getInstance(): HealthCollectorService {
    if (HealthCollectorService.instance === undefined) {
      HealthCollectorService.instance = new HealthCollectorService();
    }
    return HealthCollectorService.instance as HealthCollectorService;
  }

  latestHeartRate(): number {
    return this.heartbeat;
  }

  bufferedCount(): number {
    return this.hrBuffer.length;
  }

  abnormalAlerts(): number {
    return this.abnormalCount;
  }

  currentBattery(): number {
    return this.batteryLevel;
  }

  isLowPower(): boolean {
    return this.lowPower;
  }

  start(): void {
    if (this.monitoring) {
      return;
    }
    try {
      sensor.on(sensor.SensorType.SENSOR_TYPE_ID_HEART_RATE,
        (data: sensor.HeartRateResponse) => {
          this.heartbeat = data.heartRate;
          this.hrBuffer.push(this.heartbeat);
          if (this.hrBuffer.length > HealthCollectorService.MAX_BUFFER) {
            this.hrBuffer = this.hrBuffer.slice(-HealthCollectorService.MAX_BUFFER);
          }
          this.checkAbnormalHeartRate(this.heartbeat);
        },
        { interval: 1000000000 },
        (err: BusinessError) => {
          Logger.warn('heart rate sensor unavailable', JSON.stringify(err));
        });
      this.monitoring = true;
    } catch (err) {
      Logger.warn('heart rate sensor start failed', JSON.stringify(err));
    }
    this.restartTimers();
    this.reportBattery();
  }

  private restartTimers(): void {
    if (this.healthTimer !== -1) {
      clearInterval(this.healthTimer);
    }
    if (this.batteryTimer !== -1) {
      clearInterval(this.batteryTimer);
    }
    const healthInterval: number = this.lowPower ? 900000 : 300000;
    const batteryInterval: number = this.lowPower ? 1800000 : 900000;
    this.healthTimer = setInterval(() => {
      this.flushHeartRateBatch();
    }, healthInterval);
    this.batteryTimer = setInterval(() => {
      this.reportBattery();
    }, batteryInterval);
  }

  setLowPower(enabled: boolean): void {
    if (this.lowPower === enabled) {
      return;
    }
    this.lowPower = enabled;
    Logger.info('low power mode=' + enabled.toString());
    if (this.monitoring) {
      this.restartTimers();
      if (enabled) {
        this.flushHeartRateBatch();
        this.reportBattery();
      }
    }
  }

  /** 批量同步心率样本，降低网络与后端写入压力。 */
  async flushHeartRateBatch(): Promise<void> {
    if (this.hrBuffer.length === 0) {
      return;
    }
    const samples: number[] = this.hrBuffer.slice();
    this.hrBuffer = [];
    const sum: number = samples.reduce((acc: number, v: number) => acc + v, 0);
    const avg: number = Math.round(sum / samples.length);
    const min: number = Math.min(...samples);
    const max: number = Math.max(...samples);
    const payload: TelemetryPayload = {
      familyId: Preferences.get().familyId,
      deviceId: 'harmony-watch',
      kind: 'health',
      metric: 'heartRate',
      value: avg,
      unit: 'bpm',
      note: '批量同步 ' + samples.length.toString() + ' 条（最低 ' + min.toString() +
        '，最高 ' + max.toString() + '）',
      source: 'sensor',
      time: new Date().toISOString()
    };
    try {
      await IotClientService.getInstance().reportEvent(payload);
    } catch (err) {
      Logger.warn('heart rate batch sync failed', JSON.stringify(err));
    }
  }

  private checkAbnormalHeartRate(hr: number): void {
    if (hr <= HealthCollectorService.HR_LOW || hr >= HealthCollectorService.HR_HIGH) {
      const now: number = Date.now();
      if (now - this.lastAbnormalAt < 60000) {
        return;
      }
      this.lastAbnormalAt = now;
      this.abnormalCount++;
      const payload: TelemetryPayload = {
        familyId: Preferences.get().familyId,
        deviceId: 'harmony-watch',
        kind: 'abnormal',
        metric: 'heartRate',
        value: hr,
        unit: 'bpm',
        note: hr >= HealthCollectorService.HR_HIGH ? '心率偏高，请安静休息后复测' : '心率偏低，请注意身体状态',
        source: 'sensor',
        time: new Date().toISOString()
      };
      IotClientService.getInstance().reportEvent(payload)
        .catch((err: Error) => Logger.warn('abnormal hr report failed', err.message));
    }
  }

  /** 上报手表电量，便于子女端监护终端续航。 */
  async reportBattery(): Promise<void> {
    try {
      const level: number = batteryInfo.batteryLevelSoc > 0
        ? batteryInfo.batteryLevelSoc : batteryInfo.batteryLevel;
      this.batteryLevel = level;
      if (level <= 0) {
        return;
      }
      const payload: TelemetryPayload = {
        familyId: Preferences.get().familyId,
        deviceId: 'harmony-watch',
        kind: 'battery',
        metric: 'battery',
        value: level,
        unit: '%',
        note: this.lowPower ? '低功耗模式' : '常规模式',
        source: 'sensor',
        time: new Date().toISOString()
      };
      await IotClientService.getInstance().reportEvent(payload);
    } catch (err) {
      Logger.warn('battery report failed', JSON.stringify(err));
    }
  }

  stop(): void {
    if (this.monitoring) {
      try {
        sensor.off(sensor.SensorType.SENSOR_TYPE_ID_HEART_RATE);
      } catch (err) {
        Logger.warn('heart rate unsubscribe failed', JSON.stringify(err));
      }
      this.monitoring = false;
    }
    if (this.healthTimer !== -1) {
      clearInterval(this.healthTimer);
      this.healthTimer = -1;
    }
    if (this.batteryTimer !== -1) {
      clearInterval(this.batteryTimer);
      this.batteryTimer = -1;
    }
  }
}
