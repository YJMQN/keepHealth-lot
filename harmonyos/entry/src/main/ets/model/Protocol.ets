/**
 * 与 keepHealth-server/docs/API.md 完全对齐的通信模型。
 */
export interface CommandPayload {
  id: string;
  familyId: string;
  deviceId: string;
  intent: string;
  source: string;
  text: string;
  status: string;
  replyText?: string;
  createdAt: string;
}

export interface TelemetryPayload {
  id?: string;
  familyId: string;
  deviceId: string;
  kind: string;      // health | fall | sos | checkin | battery | step | command_result
  metric?: string;   // bp | sugar | heartRate | weight | steps | spo2
  value?: number;
  value2?: number;
  unit?: string;
  note?: string;
  source?: string;
  time?: string;
  idempotencyKey?: string;
}

export interface MessagePayload {
  id: string;
  familyId: string;
  fromRole: string;
  title: string;
  body: string;
  tts: boolean;
  read: boolean;
  createdAt: string;
}

export interface AlertPayload {
  id: string;
  familyId: string;
  deviceId: string;
  type: string;
  status: string;
  severity: string;      // low | medium | high | critical
  message: string;
  createdAt: string;
  resolvedBy?: string;
}

export interface Envelope {
  type: string; // hello | command | ack | telemetry | message | alert | ping | pong | error
  payload?: Object;
  message?: string;
  ts?: string;
}

export interface IotEvent {
  id: string;
  time: string;
  source: string;
  inputText: string;
  intent: string;
  label: string;
  replyText: string;
  success: boolean;
}

export interface HealthSample {
  metric: string;
  value: number;
  value2: number;
  unit: string;
  time: string;
  note: string;
}
