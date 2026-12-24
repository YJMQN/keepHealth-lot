/// 非 Web 平台默认不支持 Web Speech API。
/// 原生 App 可在此桥接 iOS/Android 原生 Speech SDK，UI 会自动降级为模拟语音面板。
class SpeechInputPlatform {
  static bool get isSupported => false;

  static void start({
    required void Function(String transcript, bool isFinal) onResult,
    required void Function(String message) onStatus,
    required void Function(String error) onError,
    required void Function() onEnd,
  }) {
    onError('当前平台暂不支持直接麦克风识别，请使用文字模拟语音输入');
  }

  static void stop() {}

  static void abort() {}
}
