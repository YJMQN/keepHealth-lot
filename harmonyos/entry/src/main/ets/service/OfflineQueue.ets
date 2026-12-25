import dataPreferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { Logger } from '../common/Logger';
import { TelemetryPayload } from '../model/Protocol';

/**
 * 手表离线遥测队列：断网时持久化待上报事件（携带幂等键），
 * 网络恢复后由 IotClientService 逐条补发，避免重复上报与重复告警。
 */
export class OfflineQueue {
  private static instance: OfflineQueue | undefined = undefined;
  private static readonly STORE_NAME: string = 'kangban_lot_offline';
  private static readonly QUEUE_KEY: string = 'pending_events';
  private static readonly MAX_SIZE: number = 50;

  private holder: dataPreferences.Preferences | undefined = undefined;
  private items: TelemetryPayload[] = [];

  static getInstance(): OfflineQueue {
    if (OfflineQueue.instance === undefined) {
      OfflineQueue.instance = new OfflineQueue();
    }
    return OfflineQueue.instance as OfflineQueue;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    try {
      this.holder = await dataPreferences.getPreferences(context, OfflineQueue.STORE_NAME);
      const raw: string = await this.holder.get(OfflineQueue.QUEUE_KEY, '[]') as string;
      const parsed: Object = JSON.parse(raw) as Object;
      if (Array.isArray(parsed)) {
        this.items = parsed as TelemetryPayload[];
      }
    } catch (err) {
      Logger.error('OfflineQueue init failed', JSON.stringify(err));
    }
  }

  size(): number {
    return this.items.length;
  }

  private async persist(): Promise<void> {
    try {
      if (this.holder !== undefined) {
        await this.holder.put(OfflineQueue.QUEUE_KEY, JSON.stringify(this.items));
        await this.holder.flush();
      }
    } catch (err) {
      Logger.error('OfflineQueue persist failed', JSON.stringify(err));
    }
  }

  /** 入队并生成幂等键；同键事件去重，超出容量丢弃最旧的非紧急事件。 */
  async enqueue(event: TelemetryPayload): Promise<void> {
    const copy: TelemetryPayload = Object.assign({}, event) as TelemetryPayload;
    if (copy.idempotencyKey === undefined || copy.idempotencyKey.length === 0) {
      copy.idempotencyKey = 'watch-' + Date.now().toString() + '-' +
        Math.floor(Math.random() * 1000000).toString();
    }
    this.items = this.items.filter((item: TelemetryPayload) => item.idempotencyKey !== copy.idempotencyKey);
    this.items.push(copy);
    if (this.items.length > OfflineQueue.MAX_SIZE) {
      const urgent: TelemetryPayload[] = this.items.filter((item: TelemetryPayload) =>
        item.kind === 'sos' || item.kind === 'fall');
      const normal: TelemetryPayload[] = this.items.filter((item: TelemetryPayload) =>
        item.kind !== 'sos' && item.kind !== 'fall');
      this.items = [...urgent.slice(-10), ...normal.slice(-(OfflineQueue.MAX_SIZE - 10))];
    }
    await this.persist();
  }

  /** 取出并锁定当前队列快照，上报成功后由 confirm 删除对应幂等键。 */
  snapshot(): TelemetryPayload[] {
    return this.items.slice();
  }

  async confirm(idempotencyKey: string): Promise<void> {
    this.items = this.items.filter((item: TelemetryPayload) => item.idempotencyKey !== idempotencyKey);
    await this.persist();
  }

  async clear(): Promise<void> {
    this.items = [];
    await this.persist();
  }
}
