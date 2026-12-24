import 'package:flutter_tts/flutter_tts.dart';

/// 语音播报服务：封装 flutter_tts，自动适配 Android / iOS / Web。
/// 任何平台异常都静默降级，由调用方给出"暂不支持"的提示。
class SpeechService {
  SpeechService._();

  static final SpeechService instance = SpeechService._();

  FlutterTts? _tts;
  bool _initFailed = false;

  Future<FlutterTts?> _ensure() async {
    if (_initFailed) return null;
    if (_tts != null) return _tts;
    try {
      final FlutterTts tts = FlutterTts();
      await tts.setLanguage('zh-CN');
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
      _tts = tts;
      return tts;
    } catch (_) {
      _initFailed = true;
      return null;
    }
  }

  /// 朗读一段文字。成功提交返回 true。
  Future<bool> speak(String text, {double rate = 0.5}) async {
    if (text.trim().isEmpty) return false;
    try {
      final FlutterTts? tts = await _ensure();
      if (tts == null) return false;
      await tts.stop();
      await tts.setSpeechRate(rate.clamp(0.3, 0.8).toDouble());
      await tts.speak(text);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {
      // 忽略停止失败
    }
  }
}
