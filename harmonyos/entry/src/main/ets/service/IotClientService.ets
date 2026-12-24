import http from '@ohos.net.http';
import webSocket from '@ohos.net.webSocket';
import { BusinessError } from '@ohos.base';
import { Constants } from '../common/Constants';
import { Logger } from '../common/Logger';
import { Preferences } from '../common/Preferences';
import { Envelope, TelemetryPayload } from '../model/Protocol';

type MessageListener = (env: Envelope) => void;
type StatusListener = (connected: boolean) => void;

/**
 * 与 keepHealth-server 通信：HTTP 注册/补发 + WebSocket 实时指令与遥测。
 * 断网时所有方法静默失败，上层立即降级为本地语音/按钮执行，不影响长辈一键触达。
 */
export class IotClientService {
  private static instance: IotClientService | undefined = undefined;
  private socket: webSocket.WebSocket | undefined = undefined;
  private messageListeners: MessageListener[] = [];
  private statusListeners: StatusListener[] = [];
  private connected: boolean = false;
  private heartbeatTimer: number = -1;

  static getInstance(): IotClientService {
    if (IotClientService.instance === undefined) {
      IotClientService.instance = new IotClientService();
    }
    return IotClientService.instance as IotClientService;
  }

  isConnected(): boolean {
    return this.connected;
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

  private deviceHeaders(): Record<string, string> {
    const headers: Record<string, string> = this.apiHeaders();
    const token: string = Preferences.get().deviceToken;
    if (token.length > 0) {
      headers['X-Device-Token'] = token;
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
        throw new Error('HTTP ' + resp.responseCode);
      }
      return typeof resp.result === 'string' ? resp.result : '';
    } finally {
      req.destroy();
    }
  }

  /** 绑定或重新注册手表设备，返回服务端签发的 deviceToken。 */
  async registerDevice(): Promise<string> {
    const settings = Preferences.get();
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
    Logger.info('device registered, token length=' + token.length);
    return token;
  }

  async connect(): Promise<void> {
    try {
      if (Preferences.get().deviceToken.length === 0) {
        await this.registerDevice();
      }
      await this.disconnect();
      const wsUrl: string = this.baseUrl().replace(/^http/, 'ws') +
        '/api/v1/ws?token=' + encodeURIComponent(Preferences.get().deviceToken);
      const ws: webSocket.WebSocket = webSocket.createWebSocket();
      this.socket = ws;

      ws.on('open', (err: BusinessError, value: Object) => {
        if (err) {
          Logger.error('ws open error', JSON.stringify(err));
          this.notifyStatus(false);
          return;
        }
        Logger.info('ws connected');
        this.notifyStatus(true);
        this.startHeartbeat();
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
      });

      ws.on('error', (err: BusinessError) => {
        Logger.error('ws error', JSON.stringify(err));
        this.stopHeartbeat();
        this.notifyStatus(false);
      });

      ws.connect(wsUrl, (err: BusinessError, value: boolean) => {
        if (err) {
          Logger.error('ws connect failed', JSON.stringify(err));
          this.notifyStatus(false);
        }
      });
    } catch (err) {
      Logger.warn('connect remote failed, local mode', JSON.stringify(err));
      this.notifyStatus(false);
    }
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

  async reportEvent(event: TelemetryPayload): Promise<void> {
    const payload: TelemetryPayload = Object.assign({
      familyId: Preferences.get().familyId,
      deviceId: 'harmony-watch'
    }, event) as TelemetryPayload;
    this.sendEnvelope({ type: 'telemetry', payload: payload as Object });
    try {
      await this.request(http.RequestMethod.POST, '/api/v1/telemetry', payload, this.deviceHeaders());
    } catch (err) {
      Logger.warn('telemetry http failed', JSON.stringify(err));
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

  async disconnect(): Promise<void> {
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
}
