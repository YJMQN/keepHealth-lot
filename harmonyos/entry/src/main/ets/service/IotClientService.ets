import http from '@ohos.net.http';
import webSocket from '@ohos.net.webSocket';
import { BusinessError } from '@ohos.base';
import { Constants } from '../common/Constants';
import { DeviceSettings } from '../common/Preferences';
import { Logger } from '../common/Logger';
import { Preferences } from '../common/Preferences';
import { Envelope, TelemetryPayload } from '../model/Protocol';
import { OfflineQueue } from './OfflineQueue';

type MessageListener = (env: Envelope) => void;
type StatusListener = (connected: boolean) => void;

/**
 * 与 keepHealth-server 通信：HTTP 注册/补发 + WebSocket 实时指令与遥测。
 * 断网时遥测进入持久化离线队列（携带幂等键），连接恢复后指数退避重连并自动补发；
 * 所有网络异常静默降级为本地语音/按钮执行，不影响长辈一键触达。
 */
export class IotClientService {
  private static instance: IotClientService | undefined = undefined;
  private socket: webSocket.WebSocket | undefined = undefined;
  private messageListeners: MessageListener[] = [];
  private statusListeners: StatusListener[] = [];
  private connected: boolean = false;
  private heartbeatTimer: number = -1;
  private reconnectTimer: number = -1;
  private reconnectAttempt: number = 0;
  private manualDisconnect: boolean = false;
  private flushing: boolean = false;

  static getInstance(): IotClientService {
    if (IotClientService.instance === undefined) {
      IotClientService.instance = new IotClientService();
    }
    return IotClientService.instance as IotClientService;
  }

  isConnected(): boolean {
    return this.connected;
  }

  pendingCount(): number {
    return OfflineQueue.getInstance().size();
  }

  onMessage(listener: MessageListener): void {
    this.messageListeners.push(listener);
  }

  onStatus(listener: StatusListener): void {
    this.statusListeners.push(listener);
  }

  private notifyStatus(online: boolean): void {
    this.connected = online;
    for (const listener of this.statusListeners) {
      listener(online);
    }
  }

  private baseUrl(): string {
    return Preferences.get().serverUrl.replace(/\/+$/, '');
  }

  private apiHeaders(): Record<string, string> {
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'X-API-Token': Preferences.get().apiToken
    };
    return headers;
  }

  private deviceHeaders(idempotencyKey?: string): Record<string, string> {
    const headers: Record<string, string> = this.apiHeaders();
    const token: string = Preferences.get().deviceToken;
    if (token.length > 0) {
      headers['X-Device-Token'] = token;
    }
    if (idempotencyKey !== undefined && idempotencyKey.length > 0) {
      headers['Idempotency-Key'] = idempotencyKey;
    }
    return headers;
  }

  private async request(method: http.RequestMethod, path: string, body?: Object,
    customHeaders?: Record<string, string>): Promise<string> {
    const req: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: method,
        header: customHeaders !== undefined ? customHeaders : this.apiHeaders(),
        extraData: body !== undefined ? JSON.stringify(body) : '',
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 5000,
        readTimeout: 8000
      };
      const resp: http.HttpResponse = await req.request(this.baseUrl() + path, options);
      if (resp.responseCode >= 300) {
        throw new Error('HTTP ' + resp.responseCode.toString());
      }
      return typeof resp.result === 'string' ? resp.result : '';
    } finally {
      req.destroy();
    }
  }

  /** 绑定或重新注册手表设备，返回服务端签发的 deviceToken。 */
  async registerDevice(): Promise<string> {
    const settings: DeviceSettings = Preferences.get();
    const body: Record<string, string> = {
      'name': settings.deviceName,
      'familyId': settings.familyId,
      'model': 'watch',
      'platform': 'harmonyos'
    };
    const raw: string = await this.request(http.RequestMethod.POST, '/api/v1/auth/device', body);
    const parsed: Object = JSON.parse(raw) as Object;
    const obj: Record<string, Object> = parsed as Record<string, Object>;
    const token: string = typeof obj['token'] === 'string' ? obj['token'] as string : '';
    if (token.length > 0) {
      await Preferences.update({ deviceToken: token });
    }
    Logger.info('device registered, token length=' + token.length.toString());
    return token;
  }

  async connect(): Promise<void> {
    this.manualDisconnect = false;
    this.reconnectAttempt = 0;
    await this.openSocket();
  }

  private async openSocket(): Promise<void> {
    try {
      if (Preferences.get().deviceToken.length === 0) {
        await this.registerDevice();
      }
      await this.disconnectSocketOnly();
      const wsUrl: string = this.baseUrl().replace(/^http/, 'ws') +
        '/api/v1/ws?token=' + encodeURIComponent(Preferences.get().deviceToken);
      const ws: webSocket.WebSocket = webSocket.createWebSocket();
      this.socket = ws;

      ws.on('open', (err: BusinessError, value: Object) => {
        if (err) {
          Logger.error('ws open error', JSON.stringify(err));
          this.notifyStatus(false);
          this.scheduleReconnect();
          return;
        }
        Logger.info('ws connected');
        this.reconnectAttempt = 0;
        this.notifyStatus(true);
        this.startHeartbeat();
        this.flushQueue().catch((flushErr: Error) =>
          Logger.warn('flush queue failed', flushErr.message));
      });

      ws.on('message', (err: BusinessError, value: string | ArrayBuffer) => {
        if (err) {
          return;
        }
        const text: string = typeof value === 'string' ? value : '';
        if (text.length === 0) {
          return;
        }
        try {
          const env: Envelope = JSON.parse(text) as Envelope;
          for (const listener of this.messageListeners) {
            listener(env);
          }
        } catch (parseErr) {
          Logger.warn('ws invalid json', JSON.stringify(parseErr));
        }
      });

      ws.on('close', (err: BusinessError, value: webSocket.CloseResult) => {
        Logger.info('ws closed', JSON.stringify(value));
        this.stopHeartbeat();
        this.notifyStatus(false);
        this.scheduleReconnect();
      });

      ws.on('error', (err: BusinessError) => {
        Logger.error('ws error', JSON.stringify(err));
        this.stopHeartbeat();
        this.notifyStatus(false);
        this.scheduleReconnect();
      });

      ws.connect(wsUrl, (err: BusinessError, value: boolean) => {
        if (err) {
          Logger.error('ws connect failed', JSON.stringify(err));
          this.notifyStatus(false);
          this.scheduleReconnect();
        }
      });
    } catch (err) {
      Logger.warn('connect remote failed, local mode', JSON.stringify(err));
      this.notifyStatus(false);
      this.scheduleReconnect();
    }
  }

  private scheduleReconnect(): void {
    if (this.manualDisconnect || this.reconnectTimer !== -1) {
      return;
    }
    const delay: number = Math.min(30000, 1000 * Math.pow(2, this.reconnectAttempt));
    this.reconnectAttempt++;
    Logger.info('ws reconnect scheduled in ' + delay.toString() + 'ms');
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      this.openSocket().catch((err: Error) => Logger.warn('reconnect failed', err.message));
    }, delay);
  }

  private startHeartbeat(): void {
    this.stopHeartbeat();
    this.heartbeatTimer = setInterval(() => {
      this.sendEnvelope({ type: 'ping' });
    }, 20000);
  }

  private stopHeartbeat(): void {
    if (this.heartbeatTimer !== -1) {
      clearInterval(this.heartbeatTimer);
      this.heartbeatTimer = -1;
    }
  }

  private sendEnvelope(env: Envelope): void {
    if (this.socket === undefined || !this.connected) {
      return;
    }
    try {
      this.socket.send(JSON.stringify(env), (err: BusinessError) => {
        if (err) {
          Logger.warn('ws send failed', JSON.stringify(err));
        }
      });
    } catch (err) {
      Logger.warn('ws send exception', JSON.stringify(err));
    }
  }

  /** 遥测先入离线队列，再尝试 WS + HTTP 双通道上报；成功后确认出队。 */
  async reportEvent(event: TelemetryPayload): Promise<void> {
    const queue: OfflineQueue = OfflineQueue.getInstance();
    const payload: TelemetryPayload = Object.assign({
      familyId: Preferences.get().familyId,
      deviceId: 'harmony-watch'
    }, event) as TelemetryPayload;
    if (payload.idempotencyKey === undefined || payload.idempotencyKey.length === 0) {
      payload.idempotencyKey = 'watch-' + Date.now().toString() + '-' +
        Math.floor(Math.random() * 1000000).toString();
    }
    await queue.enqueue(payload);
    if (this.connected) {
      this.sendEnvelope({ type: 'telemetry', payload: payload as Object });
    }
    try {
      await this.request(http.RequestMethod.POST, '/api/v1/telemetry', payload,
        this.deviceHeaders(payload.idempotencyKey));
      await queue.confirm(payload.idempotencyKey as string);
    } catch (err) {
      Logger.warn('telemetry http failed, queued for retry', JSON.stringify(err));
    }
  }

  /** 连接恢复后按序补发离线队列，全部走 Idempotency-Key 幂等去重。 */
  async flushQueue(): Promise<void> {
    if (this.flushing) {
      return;
    }
    this.flushing = true;
    try {
      const queue: OfflineQueue = OfflineQueue.getInstance();
      for (const item of queue.snapshot()) {
        const key: string = item.idempotencyKey !== undefined ? item.idempotencyKey : '';
        try {
          await this.request(http.RequestMethod.POST, '/api/v1/telemetry', item,
            this.deviceHeaders(key));
          await queue.confirm(key);
        } catch (err) {
          Logger.warn('offline telemetry flush failed, keep in queue', JSON.stringify(err));
          break;
        }
      }
    } finally {
      this.flushing = false;
    }
  }

  /** 向服务端下发意图指令（如误触撤回 cancelSos），用于解除云端告警。 */
  async sendCommand(intent: string, text: string, source: string = 'button'): Promise<void> {
    const body: Record<string, string> = {
      'familyId': Preferences.get().familyId,
      'intent': intent,
      'source': source,
      'text': text
    };
    const key: string = 'cmd-' + Date.now().toString() + '-' +
      Math.floor(Math.random() * 1000000).toString();
    const headers: Record<string, string> = this.deviceHeaders(key);
    headers['Idempotency-Key'] = key;
    try {
      await this.request(http.RequestMethod.POST, '/api/v1/commands', body, headers);
    } catch (err) {
      Logger.warn('send command failed', JSON.stringify(err));
    }
  }

  ackCommand(commandId: string, replyText: string): void {
    const ack: Record<string, string> = {
      'commandId': commandId,
      'status': 'acked',
      'replyText': replyText
    };
    this.sendEnvelope({ type: 'ack', payload: ack as Object });
    this.request(http.RequestMethod.POST, '/api/v1/commands/' + commandId + '/ack', ack, this.deviceHeaders())
      .catch((err: Error) => Logger.warn('ack http failed', err.message));
  }

  private async disconnectSocketOnly(): Promise<void> {
    this.stopHeartbeat();
    if (this.socket !== undefined) {
      try {
        this.socket.close();
      } catch (err) {
        Logger.warn('ws close error', JSON.stringify(err));
      }
      this.socket = undefined;
    }
    this.notifyStatus(false);
  }

  async disconnect(): Promise<void> {
    this.manualDisconnect = true;
    if (this.reconnectTimer !== -1) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
    await this.disconnectSocketOnly();
  }
}
