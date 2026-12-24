import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:keep_health_iot/models/iot.dart';
import 'package:keep_health_iot/screens/iot/iot_shell.dart';
import 'package:keep_health_iot/services/iot_client.dart';
import 'package:keep_health_iot/services/iot_command_parser.dart';
import 'package:keep_health_iot/services/iot_terminal_controller.dart';

void main() {
  group('指令解析器', () {
    test('剥离唤醒词并识别意图', () {
      expect(IotCommandParser.stripWakeWord('小康小康，帮我量一下血压'), '帮我量一下血压');
      expect(IotCommandParser.parse('小康小康，帮我量一下血压'), IotIntent.measureBp);
      expect(IotCommandParser.parse('你好康伴，报平安'), IotIntent.checkIn);
    });

    test('紧急呼救优先级最高且不误伤跌倒守护开关', () {
      expect(IotCommandParser.parse('我头晕难受，救命啊'), IotIntent.sos);
      expect(IotCommandParser.parse('我不小心摔倒了起不来'), IotIntent.sos);
      expect(IotCommandParser.parse('打开跌倒监测'), IotIntent.fallOn);
      expect(IotCommandParser.parse('关闭跌倒守护'), IotIntent.fallOff);
    });

    test('意图 key 与 Go 后端协议一致', () {
      expect(IotIntent.sos.key, 'sos');
      expect(IotIntent.cancelSos.key, 'cancelSos');
      expect(IotIntent.measureBp.key, 'measureBp');
      expect(IotIntentX.fromKey('tts'), IotIntent.tts);
    });
  });

  group('终端控制器', () {
    test('一键呼救触发回调、日志与撤回', () async {
      final IotTerminalController ctrl = IotTerminalController();
      ctrl.voiceReplies = false;
      int sos = 0;
      int cancel = 0;
      ctrl.onSos = () => sos++;
      ctrl.onCancelSos = () => cancel++;

      final IotCommandResult r = await ctrl.executeText('小康小康，救命我摔倒了', source: 'voice');
      expect(r.intent, IotIntent.sos);
      expect(sos, 1);
      expect(ctrl.sosActive, isTrue);
      expect(ctrl.events.first.source, 'voice');

      final IotCommandResult c = await ctrl.executeText('误触，取消呼救');
      expect(c.intent, IotIntent.cancelSos);
      expect(cancel, 1);
      expect(ctrl.sosActive, isFalse);
      ctrl.dispose();
    });

    test('免打扰下普通指令不播报，紧急呼救仍播报', () async {
      final IotTerminalController ctrl = IotTerminalController();
      ctrl.dnd = true;
      ctrl.voiceReplies = true;
      expect((await ctrl.executeIntent(IotIntent.checkIn)).speak, isFalse);
      expect((await ctrl.executeIntent(IotIntent.sos)).speak, isTrue);
      ctrl.dispose();
    });

    test('测量与报平安产生可上报的遥测数据', () async {
      final IotTerminalController ctrl = IotTerminalController();
      ctrl.voiceReplies = false;
      final IotCommandResult bp = await ctrl.executeText('量一下血压');
      expect(bp.record?['metric'], 'bp');
      expect(bp.record?['value2'], 78);
      final IotCommandResult check = await ctrl.executeIntent(IotIntent.checkIn);
      expect(check.replyText, contains('已为您报平安'));
      ctrl.dispose();
    });
  });

  group('远端客户端（keepHealth-server 协议）', () {
    test('注册设备、拉取待执行指令并上报遥测', () async {
      final List<String> calls = <String>[];
      final MockClient mock = MockClient((http.BaseRequest req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.url.path == '/api/v1/auth/device') {
          return http.Response(
              jsonEncode(<String, dynamic>{'token': 'dev-token-123'}), 201);
        }
        if (req.url.path == '/api/v1/commands') {
          return http.Response(
              jsonEncode(<String, dynamic>{
                'commands': <dynamic>[
                  <String, dynamic>{'id': 'cmd-1', 'intent': 'checkIn'}
                ]
              }), 200);
        }
        return http.Response('{}', 201);
      });
      final IotRemoteClient client = IotRemoteClient(
        baseUrl: 'http://127.0.0.1:8081',
        apiToken: 'test-token',
        httpClient: mock,
      );
      await client.registerDevice();
      expect(client.deviceToken, 'dev-token-123');
      final List<dynamic> pending = await client.pendingCommands();
      expect(pending.length, 1);
      await client.reportEvent(<String, dynamic>{'kind': 'sos', 'note': '一键呼救'});
      expect(calls, contains('POST /api/v1/telemetry'));
      await client.dispose();
    });
  });

  group('终端界面', () {
    testWidgets('文字模拟语音与大按钮一键触达', (WidgetTester tester) async {
      final IotTerminalController ctrl = IotTerminalController();
      ctrl.voiceReplies = false;
      await tester.pumpWidget(MaterialApp(home: IotShell(controller: ctrl)));
      await tester.pump(const Duration(seconds: 1));

      await tester.enterText(find.byType(TextField), '小康小康，帮我量一下血压');
      await Scrollable.ensureVisible(tester.element(find.text('执行')), alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('执行'));
      await tester.pump(const Duration(seconds: 2));
      expect(ctrl.lastResult?.replyText, contains('血压测量完成'));
      await tester.drag(find.byType(ListView).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(find.textContaining('血压测量完成'), findsWidgets);

      await tester.drag(find.byType(ListView).first, const Offset(0, 900));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(find.text('一键报平安')), alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('一键报平安'));
      await tester.pump(const Duration(seconds: 1));
      expect(ctrl.events.first.intent, IotIntent.checkIn);
      ctrl.dispose();
    });
  });
}
