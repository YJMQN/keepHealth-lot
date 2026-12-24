# 三仓统一协议（keepHealth / keepHealth-lot / keepHealth-server）

| 仓库 | 角色 | 技术栈 |
|---|---|---|
| [keepHealth](https://github.com/YJMQN/keepHealth) | 手机端（长辈 / 子女 / 医生 / 本地终端演示） | Flutter / Dart |
| **keepHealth-lot**（本仓） | 物联网端（家庭智慧终端 Dart 模块 + 华为手表/手环 ArkTS 应用） | Dart + ArkTS |
| [keepHealth-server](https://github.com/YJMQN/keepHealth-server) | 远端后端（设备、指令、遥测、告警、推送网桥） | Go 1.21 + PostgreSQL 16 |

## 意图枚举（三端一致）

`sos`、`cancelSos`、`checkIn`、`medSummary`、`medTaken`、`measureBp`、`measureSugar`、`measureWeight`、`callChild`、`healthQuery`、`doctorAdvice`、`fallOn`、`fallOff`、`aiQuestion`、`tts`、`sync`、`unknown`

- Dart：`iot-dart/lib/models/iot.dart` → `IotIntent`
- ArkTS：`harmonyos/entry/src/main/ets/model/IotIntent.ets` → `IotIntent`
- Go：`keepHealth-server/internal/model/model.go` → `Intent*`

`tools/check_arkts.mjs` 会校验 ArkTS 与 Go 的意图集合对齐。

## 主要链路

1. **设备绑定**：手表/终端 `POST /api/v1/auth/device` → 获得 `deviceToken` → `GET /api/v1/ws?token=<deviceToken>` 建立长连接。
2. **语音/按钮一键触达**：端侧 `IotCommandParser` 本地解析 → 立即执行并语音播报（离线可用）→ `POST /api/v1/telemetry` 与 WS `telemetry` 上报结果。
3. **远端下发指令**：手机端/医生端 `POST /api/v1/commands` → WS `command` 推送 → 终端执行并 `ack`。
4. **SOS / 跌倒**：终端上报 `kind=sos` 或 `kind=fall` → Go 服务生成 `Alert` → 广播到家庭所有连接 + 调用 `PUSH_WEBHOOK_URL`（可对接华为 Push Kit / FCM / APNs）；20 秒内可发送 `cancelSos` 撤回。
5. **子女远程喊话**：`POST /api/v1/messages`（`tts=true`）→ 同时生成 `tts` 指令 → 终端 TTS 播报。

完整 REST 与 WS 信封定义见 [keepHealth-server/docs/API.md](https://github.com/YJMQN/keepHealth-server/blob/main/docs/API.md)。
