import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/iot.dart';
import '../../services/iot_terminal_controller.dart';
import '../../services/speech_input_service.dart';

/// 家庭智慧养老终端界面（从 keepHealth v2.1 抽取并解耦）。
///
/// 三种触达方式：语音输入 / 屏幕大按钮 / 机身实体键；
/// 可执行本地演示逻辑，也可通过 [IotRemoteClient] 与 keepHealth-server 实时联动。
class IotShell extends StatefulWidget {
  const IotShell({Key? key, this.controller, this.title = '康伴智慧终端'})
      : super(key: key);

  final IotTerminalController? controller;
  final String title;

  @override
  State<IotShell> createState() => _IotShellState();
}

class _IotShellState extends State<IotShell> {
  IotTerminalController? _owned;
  final TextEditingController _textCtrl = TextEditingController();
  bool _listening = false;
  String _transcript = '';
  Timer? _clockTimer;

  IotTerminalController get _ctrl =>
      widget.controller ?? (_owned ??= IotTerminalController());

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    SpeechInputPlatform.abort();
    _clockTimer?.cancel();
    _textCtrl.dispose();
    _owned?.dispose();
    super.dispose();
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      SpeechInputPlatform.stop();
      setState(() => _listening = false);
      return;
    }
    setState(() {
      _listening = true;
      _transcript = '正在聆听，请说话…';
    });
    SpeechInputPlatform.start(
      onResult: (String text, bool finalResult) {
        if (!mounted) return;
        setState(() => _transcript = text);
        if (finalResult && text.trim().isNotEmpty) {
          unawaited(_submit(text));
        }
      },
      onStatus: (String status) {},
      onError: (String error) {
        if (!mounted) return;
        setState(() {
          _listening = false;
          _transcript = '语音识别暂不可用，请使用下方文字输入或大按钮。';
        });
      },
      onEnd: () {
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  Future<void> _submit(String text) async {
    setState(() {
      _listening = false;
      _transcript = '';
    });
    _textCtrl.clear();
    await _ctrl.executeText(text, source: 'voice');
  }

  Future<void> _run(IotIntent intent, {String source = 'button'}) async {
    final IotCommandResult r = await _ctrl.executeIntent(intent, source: source);
    if (r.actionPhone != null) {
      final Uri uri = Uri.parse('tel:${r.actionPhone}');
      if (await canLaunchUrl(uri)) await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final IotTerminalController ctrl = _ctrl;
    return ChangeNotifierProvider<IotTerminalController>.value(
      value: ctrl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: <Widget>[
            IconButton(
              icon: const Icon(Icons.settings_rounded),
              onPressed: () => _showSettings(context, ctrl),
              tooltip: '终端设置',
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: <Widget>[
              _buildHeader(ctrl),
              const SizedBox(height: 16),
              _buildVoiceCard(ctrl),
              const SizedBox(height: 16),
              _buildQuickButtons(ctrl),
              const SizedBox(height: 16),
              _buildReplyCard(ctrl),
              const SizedBox(height: 16),
              _buildHardwareKeys(ctrl),
              const SizedBox(height: 16),
              _buildHistory(ctrl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(IotTerminalController ctrl) {
    final DateTime now = DateTime.now();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF0F3D3E), Color(0xFF16616A)],
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.16),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.speaker_phone_rounded,
                color: Colors.white, size: 32),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('康伴小康 · 随时为您服务',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text('${now.month}月${now.day}日 · ${ctrl.remoteConnected ? '已连接远端服务' : '本地演示模式'}',
                    maxLines: 2,
                    style: TextStyle(
                        color: Colors.white.withOpacity(0.85), fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceCard(IotTerminalController ctrl) {
    final String wake = ctrl.wakeWordEnabled ? '「小康小康」' : '免唤醒';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.mic_rounded, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('语音输入 · $wake直接说',
                      style: TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 72,
              child: ElevatedButton.icon(
                onPressed: _toggleListen,
                icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded,
                    size: 30),
                label: Text(_listening ? '点击停止' : '点击麦克风说话',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  primary: _listening ? Colors.redAccent : const Color(0xFF0F766E),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                ),
              ),
            ),
            if (_transcript.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(_transcript,
                  style: TextStyle(fontSize: 14, color: Colors.teal.shade800)),
            ],
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _textCtrl,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: '文字模拟语音，如：小康小康，帮我量血压',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onSubmitted: _submit,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => _submit(_textCtrl.text),
                    child: const Text('执行'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final String phrase in <String>[
                  '小康小康，帮我量一下血压',
                  '今天该吃什么药？',
                  '帮我报平安',
                  '给女儿打个电话',
                ])
                  ActionChip(
                    label: Text(phrase, style: TextStyle(fontSize: 13)),
                    onPressed: () => _submit(phrase),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickButtons(IotTerminalController ctrl) {
    final List<List<_Btn>> rows = <List<_Btn>>[
      <_Btn>[
        _Btn('一键呼救', Icons.emergency_rounded, Colors.red, IotIntent.sos, 'hardware'),
        _Btn('一键报平安', Icons.check_circle_rounded, Colors.green, IotIntent.checkIn, 'button'),
      ],
      <_Btn>[
        _Btn('量血压', Icons.monitor_heart_rounded, Color(0xFF0EA5E9), IotIntent.measureBp, 'button'),
        _Btn('今日用药', Icons.medication_rounded, Color(0xFF8B5CF6), IotIntent.medSummary, 'button'),
      ],
      <_Btn>[
        _Btn('呼叫子女', Icons.phone_rounded, Color(0xFFF59E0B), IotIntent.callChild, 'button'),
        _Btn('跌倒守护', Icons.shield_rounded, Color(0xFF14B8A6), IotIntent.fallOn, 'button'),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('按钮一键触达',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final List<_Btn> row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: _bigBtn(row[0])),
                  const SizedBox(width: 12),
                  Expanded(child: _bigBtn(row[1])),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _bigBtn(_Btn b) {
    return Material(
      color: b.color,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _run(b.intent, source: b.source),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(b.icon, color: Colors.white, size: 34),
              const SizedBox(height: 8),
              Text(b.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReplyCard(IotTerminalController ctrl) {
    final IotCommandResult? r = ctrl.lastResult;
    final bool sos = ctrl.sosActive;
    return Card(
      color: sos ? Colors.red.shade50 : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(sos ? Icons.warning_amber_rounded : Icons.record_voice_over_rounded,
                    color: sos ? Colors.red : Colors.teal),
                const SizedBox(width: 8),
                Text(sos ? '紧急呼救已发出 · 已通知家人' : '终端回复',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              r?.replyText ?? '您好，我是康伴智能终端小康。您可以直接说“量血压”“报平安”“给女儿打电话”，也可以点击下方大按钮一键触达。',
              style: TextStyle(fontSize: 16, height: 1.5),
            ),
            if (sos)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _run(IotIntent.cancelSos, source: 'button'),
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('误触取消'),
                  ),
                ),
              ),
            if (r?.actionPhone != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final Uri uri = Uri.parse('tel:${r!.actionPhone}');
                      if (await canLaunchUrl(uri)) await launchUrl(uri);
                    },
                    icon: const Icon(Icons.call_rounded),
                    label: Text('立即拨打电话 ${r!.actionPhone}'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHardwareKeys(IotTerminalController ctrl) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F3D3E),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: const <Widget>[
              Icon(Icons.router_rounded, color: Colors.white70, size: 22),
              SizedBox(width: 8),
              Text('机身实体按键（模拟）',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ],
          ),
          const SizedBox(height: 4),
          Text('对应手表侧键 / 手环实体键的一键触达',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                  child: _hwKey('SOS 键', Icons.emergency_rounded, Colors.red,
                      () => _run(IotIntent.sos, source: 'hardware'))),
              const SizedBox(width: 10),
              Expanded(
                  child: _hwKey('语音键', Icons.mic_rounded, const Color(0xFF0EA5E9),
                      _toggleListen)),
              const SizedBox(width: 10),
              Expanded(
                  child: _hwKey('亲情键', Icons.favorite_rounded, const Color(0xFF10B981),
                      () => _run(IotIntent.callChild, source: 'hardware'))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hwKey(String label, IconData icon, Color color, VoidCallback onTap) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: <Widget>[
              Icon(icon, color: Colors.white, size: 26),
              const SizedBox(height: 6),
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHistory(IotTerminalController ctrl) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('触达记录',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        if (ctrl.events.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text('暂无记录。说一句话或点击上方按钮，终端动作会记录在这里。',
                  style: TextStyle(fontSize: 14, color: Colors.grey.shade700)),
            ),
          )
        else
          for (final IotEvent e in ctrl.events.take(8))
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(e.intent == IotIntent.sos
                      ? Icons.warning_rounded
                      : Icons.check_rounded),
                ),
                title: Text('${e.intent.label} · ${e.sourceLabel}'),
                subtitle: Text(e.inputText,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(
                    '${e.time.hour.toString().padLeft(2, '0')}:${e.time.minute.toString().padLeft(2, '0')}'),
              ),
            ),
      ],
    );
  }

  void _showSettings(BuildContext context, IotTerminalController ctrl) {
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('终端设置',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              SwitchListTile(
                title: const Text('语音播报回复'),
                value: ctrl.voiceReplies,
                onChanged: (bool v) => ctrl.voiceReplies = v,
              ),
              SwitchListTile(
                title: const Text('唤醒词「小康小康」'),
                value: ctrl.wakeWordEnabled,
                onChanged: (bool v) => ctrl.wakeWordEnabled = v,
              ),
              SwitchListTile(
                title: const Text('夜间免打扰（紧急呼救除外）'),
                value: ctrl.dnd,
                onChanged: (bool v) => ctrl.dnd = v,
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => ctrl.connectRemote(),
                  icon: const Icon(Icons.cloud_sync_rounded),
                  label: Text(ctrl.remoteConnected
                      ? '远端服务已连接'
                      : '连接 keepHealth-server'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Btn {
  const _Btn(this.label, this.icon, this.color, this.intent, this.source);

  final String label;
  final IconData icon;
  final Color color;
  final IotIntent intent;
  final String source;
}
