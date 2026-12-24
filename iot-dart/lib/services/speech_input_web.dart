// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:js' as js;
import 'dart:js_util' as js_util;

/// Web Speech API（SpeechRecognition / webkitSpeechRecognition）封装。
class SpeechInputPlatform {
  static dynamic _recognizer;

  static dynamic get _ctor {
    final dynamic w = html.window;
    final dynamic c1 = js_util.getProperty(w, 'SpeechRecognition');
    if (c1 != null) return c1;
    return js_util.getProperty(w, 'webkitSpeechRecognition');
  }

  static bool get isSupported {
    try {
      return _ctor != null;
    } catch (_) {
      return false;
    }
  }

  static void start({
    required void Function(String transcript, bool isFinal) onResult,
    required void Function(String message) onStatus,
    required void Function(String error) onError,
    required void Function() onEnd,
  }) {
    try {
      if (!isSupported) {
        onError('当前浏览器不支持语音识别，建议使用 Chrome 或直接输入指令文字');
        return;
      }
      abort();
      final dynamic rec = js_util.callConstructor(_ctor as Object, <dynamic>[]);
      _recognizer = rec;
      js_util.setProperty(rec, 'lang', 'zh-CN');
      js_util.setProperty(rec, 'continuous', false);
      js_util.setProperty(rec, 'interimResults', true);
      js_util.setProperty(rec, 'maxAlternatives', 1);

      String finalText = '';
      js_util.setProperty(rec, 'onstart', js.allowInterop((dynamic _) {
        onStatus('listening');
      }));
      js_util.setProperty(rec, 'onspeechstart', js.allowInterop((dynamic _) {
        onStatus('speech');
      }));
      js_util.setProperty(rec, 'onresult', js.allowInterop((dynamic event) {
        try {
          final dynamic results = js_util.getProperty(event, 'results');
          final int startIdx =
              (js_util.getProperty(event, 'resultIndex') as num?)?.toInt() ?? 0;
          final int len = (js_util.getProperty(results, 'length') as num).toInt();
          String interim = '';
          for (int i = startIdx; i < len; i++) {
            final dynamic res = js_util.getProperty(results, i);
            final dynamic alt = js_util.getProperty(res, 0);
            final String transcript =
                (js_util.getProperty(alt, 'transcript') as String?) ?? '';
            final bool isFinal =
                js_util.getProperty(res, 'isFinal') as bool? ?? false;
            if (isFinal) {
              finalText += transcript;
            } else {
              interim += transcript;
            }
          }
          final String combined = '$finalText$interim'.trim();
          if (combined.isNotEmpty) {
            onResult(combined, finalText.trim().isNotEmpty && interim.trim().isEmpty);
          }
        } catch (_) {
          // 单帧解析异常忽略，继续聆听
        }
      }));
      js_util.setProperty(rec, 'onerror', js.allowInterop((dynamic event) {
        final String code =
            (js_util.getProperty(event, 'error') as String?) ?? 'unknown';
        if (code == 'aborted') return;
        String msg = '语音识别暂时不可用（$code）';
        if (code == 'not-allowed' || code == 'service-not-allowed') {
          msg = '麦克风权限被拒绝，请在浏览器允许麦克风权限，或直接输入指令';
        } else if (code == 'no-speech') {
          msg = '没有听到声音，请靠近麦克风再试一次，或点击快捷短语';
        } else if (code == 'network') {
          msg = '语音识别网络服务连接失败，可改用下方快捷短语或输入文字';
        }
        onError(msg);
      }));
      js_util.setProperty(rec, 'onend', js.allowInterop((dynamic _) {
        onEnd();
      }));
      js_util.callMethod(rec, 'start', <dynamic>[]);
    } catch (e) {
      onError('启动语音识别失败：$e');
    }
  }

  static void stop() {
    try {
      if (_recognizer != null) {
        js_util.callMethod(_recognizer, 'stop', <dynamic>[]);
      }
    } catch (_) {}
  }

  static void abort() {
    try {
      if (_recognizer != null) {
        js_util.callMethod(_recognizer, 'abort', <dynamic>[]);
      }
      _recognizer = null;
    } catch (_) {}
  }
}
