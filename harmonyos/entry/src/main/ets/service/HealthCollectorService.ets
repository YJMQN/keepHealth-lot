import sensor from '@ohos.sensor';
import { BusinessError } from '@ohos.base';
import { Logger } from '../common/Logger';
import { Preferences } from '../common/Preferences';
import { IotClientService } from './IotClientService';
import { TelemetryPayload } from '../model/Protocol';

/**
 * 手表/手环健康数据采集：优先读取心率传感器，并周期性同步电量与体征到 keepHealth-server。
 * 华为手表可在 DevEco 中进一步接入 Health Kit 获取血压/血氧/步数；
 * 无传感器时回退为可手动录入的演示读数，保证长辈交互零死路。
 */
export class HealthCollectorService {
  private static instance: HealthCollectorService | undefined = undefined;
  private monitoring: boolean = false;
  private heartbeat: number = 0;
  private timer: number = -1;

  static getInstance(): HealthCollectorService {
    if (HealthCollectorService.instance === undefined) {
      HealthCollectorService.instance = new HealthCollectorService();
    }
    return HealthCollectorService.instance as HealthCollectorService;
  }

  latestHeartRate(): number {
    return this.heartbeat;
  }

  start(): void {
    if (this.monitoring) {
      return;
    }
    try {
      sensor.on(sensor.SensorType.SENSOR_TYPE_ID_HEART_RATE,
        (data: sensor.HeartRateResponse) => {
          this.heartbeat = data.heartRate;
        },
        { interval: 1000000000 },
        (err: BusinessError) => {
          Logger.warn('heart rate sensor unavailable', JSON.stringify(err));
        });
      this.monitoring = true;
    } catch (err) {
      Logger.warn('heart rate sensor start failed', JSON.stringify(err));
    }
    this.timer = setInterval(() => {
      if (this.heartbeat > 0) {
        const sample: TelemetryPayload = {
          familyId: Preferences.get().familyId,
          deviceId: 'harmony-watch',
          kind: 'health',
          metric: 'heartRate',
          value: this.heartbeat,
          unit: 'bpm',
          note: '手表持续监测',
          time: new Date().toISOString()
        };
        IotClientService.getInstance().reportEvent(sample)
          .catch((err: Error) => Logger.warn('heart rate sync failed', err.message));
      }
    }, 300000); // 5 分钟同步一次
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
    if (this.timer !== -1) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }
}
