import sensor from '@ohos.sensor';
import { BusinessError } from '@ohos.base';
import { Constants } from '../common/Constants';
import { Logger } from '../common/Logger';
import { Preferences } from '../common/Preferences';

export type FallCallback = (reason: string) => void;

/**
 * 三阶段跌倒检测（与 keepHealth lib/services/fall_detector.dart 算法一致）：
 * 失重（加速度 < freefall）→ 撞击（加速度 > impact）→ 静止（持续 lowMotion）
 * 只有三阶段在规定时间窗口内依次出现才判定为疑似跌倒，显著降低挥手/走路误报。
 */
export class FallDetectorService {
  private static instance: FallDetectorService | undefined = undefined;
  private monitoring: boolean = false;
  private stage: number = 0; // 0=空闲 1=失重 2=撞击
  private lastFreefallAt: number = 0;
  private lastImpactAt: number = 0;
  private stillStartAt: number = 0;
  private onFall: FallCallback | undefined = undefined;
  private lastMagnitudeG: number = 1.0;

  static getInstance(): FallDetectorService {
    if (FallDetectorService.instance === undefined) {
      FallDetectorService.instance = new FallDetectorService();
    }
    return FallDetectorService.instance as FallDetectorService;
  }

  isMonitoring(): boolean {
    return this.monitoring;
  }

  lastG(): number {
    return this.lastMagnitudeG;
  }

  start(onFall: FallCallback): void {
    this.onFall = onFall;
    if (this.monitoring) {
      return;
    }
    try {
      sensor.on(sensor.SensorType.SENSOR_TYPE_ID_ACCELEROMETER,
        (data: sensor.AccelerometerResponse) => {
          this.feed(data.x, data.y, data.z);
        },
        { interval: 20000000 }, // 50ms
        (err: BusinessError) => {
          Logger.error('accelerometer subscribe failed', JSON.stringify(err));
        });
      this.monitoring = true;
      this.stage = 0;
      Logger.info('fall detector started');
    } catch (err) {
      Logger.error('fall detector start failed', JSON.stringify(err));
      this.monitoring = false;
    }
  }

  stop(): void {
    if (!this.monitoring) {
      return;
    }
    try {
      sensor.off(sensor.SensorType.SENSOR_TYPE_ID_ACCELEROMETER);
    } catch (err) {
      Logger.warn('accelerometer unsubscribe failed', JSON.stringify(err));
    }
    this.monitoring = false;
    this.stage = 0;
  }

  /** 纯逻辑入口：便于单元测试与“模拟跌倒”按钮注入三阶段样本。 */
  feed(ax: number, ay: number, az: number, at: number = Date.now()): void {
    const magnitude: number = Math.sqrt(ax * ax + ay * ay + az * az) / 9.80665;
    this.lastMagnitudeG = magnitude;
    const now: number = at;
    const sensitivity: string = Preferences.get().fallSensitivity;
    const freefall: number = sensitivity === Constants.SENSITIVITY_HIGH ? 0.45 :
      sensitivity === Constants.SENSITIVITY_LOW ? 0.25 : 0.35;
    const impact: number = sensitivity === Constants.SENSITIVITY_HIGH ? 2.1 :
      sensitivity === Constants.SENSITIVITY_LOW ? 2.8 : 2.4;

    if (this.stage === 0) {
      if (magnitude < freefall) {
        this.stage = 1;
        this.lastFreefallAt = now;
      }
      return;
    }

    if (this.stage === 1) {
      if (magnitude > impact && now - this.lastFreefallAt < 1500) {
        this.stage = 2;
        this.lastImpactAt = now;
        this.stillStartAt = 0;
      } else if (now - this.lastFreefallAt > 1500) {
        this.stage = 0;
      }
      return;
    }

    if (this.stage === 2) {
      if (magnitude > 0.4 && magnitude < 1.5) {
        if (this.stillStartAt === 0) {
          this.stillStartAt = now;
        } else if (now - this.stillStartAt >= 1200 && now - this.lastImpactAt <= 6000) {
          this.stage = 0;
          if (this.onFall !== undefined) {
            (this.onFall as FallCallback)('三阶段加速度跌倒识别（失重→撞击→静止）');
          }
        }
      } else if (magnitude >= 1.5) {
        // 跌倒后自行起身，判定为虚惊一场
        this.stage = 0;
        this.stillStartAt = 0;
      } else if (now - this.lastImpactAt > 6000) {
        this.stage = 0;
        this.stillStartAt = 0;
      }
    }
  }

  /** 注入一次标准三阶段样本（用于手表上的“模拟跌倒”演示按钮）。 */
  simulate(): void {
    const t0: number = Date.now();
    this.feed(0, 0, 0, t0);
    this.feed(0, 0, -29.4, t0 + 100);
    this.feed(0, 0, 29.4, t0 + 300);
    this.feed(0, 0, 9.8, t0 + 500);
    this.feed(0, 0, 9.8, t0 + 1900);
  }
}
