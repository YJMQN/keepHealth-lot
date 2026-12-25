# keepHealth-lot · 康伴养老助手物联网端与华为穿戴端

承载 [keepHealth](https://github.com/YJMQN/keepHealth) v2.1 迁移出来的**物联网终端代码**，并新增基于 **HarmonyOS ArkTS** 的**华为手表 / 手环应用**，与 [keepHealth-server](https://github.com/YJMQN/keepHealth-server)（Go 远端服务）共同构成三仓协同架构。

## 仓库内容

| 目录 | 说明 |
|---|---|
| `iot-dart/` | 从 keepHealth 迁移并解耦的独立 Flutter/Dart 物联网模块（`keep_health_iot`）：`IotIntent` 模型、14+2 类本地意图解析器、Web Speech API 语音输入、TTS 播报、一键触达终端界面、远端 HTTP/WS 客户端与 11 项测试 |
| `harmonyos/` | HarmonyOS ArkTS 手表/手环应用工程（DevEco Studio 可直接导入）：语音输入、大按钮一键触达、SOS 20 秒撤回、三阶段跌倒检测、心率采集、远端指令与亲情留言播报 |
| `docs/PRD_IOT.md` | 物联网端产品需求详规（迁移自 keepHealth） |
| `docs/screenshots/` | 物联网端界面截图（迁移自 keepHealth，共 9 张） |
| `docs/PROTOCOL.md` | 三仓统一意图与通信协议 |
| `tools/check_arkts.mjs` | ArkTS / JSON5 静态校验、跨仓协议一致性与适老化规则检查 |
| `scripts/verify_all.sh` | 三仓一键验证脚本（含 `iot-dart` 与 ArkTS 静态校验） |

## 关键能力

- **语音输入**：端侧/Web Speech API 中文识别 + 唤醒词「小康小康 / 你好康伴」剥离 + 离线文字/快捷短语降级。
- **按钮一键触达**：SOS、报平安、量血压、用药播报、呼叫子女、跌倒守护，以及机身实体侧键模拟；三种输入统一走 `executeIntent`。
- **安全联动**：SOS 最高优先级；跌倒检测采用「失重→撞击→静止」三阶段状态机；20 秒误触取消窗口；免打扰模式下 SOS 仍强制播报与震动。
- **远端协同**：设备注册、令牌管理、WebSocket 实时指令、遥测上报、亲情留言 TTS 播报，全部对接 `keepHealth-server`。
- **离线可靠（第 9、15 轮）**：ArkTS 与 `iot-dart` 均实现持久化离线队列（最多 50 条、紧急事件优先）、指数退避重连、心跳与幂等键 `flushQueue()` 补发；重连后自动按序同步。
- **适老化与低功耗（第 10–11、19 轮）**：大字体（1.25×）、高对比度、触控高度不低于 48vp；端侧语音识别不可用时降级为快捷短语；息屏/后台自动进入低功耗并降低采集频率，SOS 仍即时响应，周期性上报电量。
- **跌倒与安全（第 12–13 轮）**：跌倒命中后 20 秒二次确认与「我没事」误触取消；超时上报 `fall` + `sos`，`cancelSos` 可解除云端告警；心率缓存批量同步，`<50` 或 `>120 bpm` 触发异常告警。

## 快速验证

```bash
# Dart 物联网模块（需 Flutter 3.0 / Dart 2.17）
cd iot-dart && flutter pub get && flutter analyze && flutter test

# ArkTS 工程静态校验（无需 HarmonyOS SDK）
node tools/check_arkts.mjs

# 三仓一键验证（与另外两个仓库同目录时可用）
bash scripts/verify_all.sh
```

`tools/check_arkts.mjs` 校验 JSON5 配置、ArkTS 括号配平与显式类型、相对导入、页面路由完整性、三仓意图集合一致性、协议字段与认证头，以及大字体/高对比度/48vp 触控等适老化规则。

HarmonyOS 真机编译与调试见 [harmonyos/README.md](harmonyos/README.md)。

## 与 keepHealth 的关系

keepHealth v2.1 中仍保留嵌入式本地演示终端，方便手机端直接体验；本仓的 `iot-dart` 为其**独立抽取与远端化版本**，后续手机端可直接依赖本模块或连接 `keepHealth-server` 统一接入家庭设备。
