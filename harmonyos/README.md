# 康伴 · 华为手表 / 手环端（HarmonyOS ArkTS）

基于 **ArkTS + ArkUI（Stage 模型）** 的智慧养老穿戴端，适配华为 WATCH GT / WATCH 3 / WATCH 4 / 手环等 `wearable` 设备，支持 **语音输入** 与 **按钮一键触达** 双通道，并通过 WebSocket / HTTP 与 [keepHealth-server](https://github.com/YJMQN/keepHealth-server) 实时联动。

## 导入与运行

1. 使用 **DevEco Studio 4.1+**（HarmonyOS SDK API 10/11）打开 `harmonyos/` 目录。
2. 连接华为手表或手环（开启开发者模式与 USB/无线调试），选择 `entry` 模块与 `wearable` 设备。
3. 在 `entry/src/main/ets/common/Constants.ets` 或「设置 → 服务端」中配置 `keepHealth-server` 地址与 `API_TOKEN`（默认 `http://127.0.0.1:8081` / `kangban-demo-token`）。
4. 首次启动自动向服务端注册设备并保存 `deviceToken` 到首选项；点击主表盘「连接远端服务」可手动重连。

> 本地无 HarmonyOS SDK 的环境可执行 `node tools/check_arkts.mjs` 做静态校验（JSON5 配置、ArkTS 括号、`any` 禁用、相对导入、页面路由、与 Go 服务端意图对齐）。

## 一键触达设计

| 入口 | 行为 |
|---|---|
| 红色 SOS 主按钮 | 立即发起紧急呼救，震动反馈 + 语音播报 + 上报 `kind=sos`，20 秒窗口内可「误触取消」 |
| 报平安按钮 | 上报 `kind=checkin`，同步通知子女端 |
| 语音按钮 | `@ohos.speech.recognizer` 中文识别（zh-CN），唤醒词「小康小康」自动剥离；无麦克风/权限拒绝时降级为快捷短语 |
| 语音页快捷短语 | 7 条高频话术一键执行（量血压、今日用药、报平安、呼叫子女、跌倒开关、SOS） |
| 健康页 | 心率传感器读数 + 一键测血压/血糖，写入 `health` 遥测 |
| 设置页 | 播报开关、免打扰（SOS 仍强制播报）、跌倒守护灵敏度、服务端地址、扬声器测试、模拟跌倒 |

## 核心目录

```
entry/src/main/ets/
├── entryability/EntryAbility.ets   # 生命周期：初始化控制器、加载表盘页
├── common/                         # 常量、日志、首选项持久化
├── model/                          # IotIntent 与协议结构（与 Go 后端一致）
├── service/
│   ├── IotCommandParser.ets        # 自然语言意图解析（SOS 最高优先级）
│   ├── IotController.ets           # @Observed 状态与统一执行内核
│   ├── IotClientService.ets        # HTTP + WebSocket 远端客户端
│   ├── VoiceInputService.ets       # 端侧语音识别
│   ├── TtsService.ets              # 端侧语音播报
│   ├── FallDetectorService.ets     # 三阶段跌倒检测（失重→撞击→静止）
│   └── HealthCollectorService.ets  # 心率采集与周期同步
└── pages/                          # Index / VoicePage / HealthPage / SettingsPage
```

## 权限说明

`module.json5` 声明：`INTERNET`、`GET_NETWORK_INFO`、`MICROPHONE`、`VIBRATE`、`KEEP_BACKGROUND_RUNNING`、`APPROXIMATELY_LOCATION`。涉及麦克风与后台跌倒守护的权限需在真机首次启动时授权；如设备不支持某能力，应用自动降级到按钮路径，不会阻塞长辈操作。

## 能力边界

- 血压/血糖传感器并非所有手表型号都具备，当前提供「测量 + 记录 + 远端同步」流程与可配置读数；接入华为 Health Kit 后可替换为真实传感器数据。
- 跌倒算法为三阶段启发式识别，仅作辅助预警，不能替代医疗诊断；误报可通过「误触取消」在 20 秒内撤回。
- 端侧语音识别依赖设备系统能力与网络，手环形态建议以快捷短语与实体键为主。
