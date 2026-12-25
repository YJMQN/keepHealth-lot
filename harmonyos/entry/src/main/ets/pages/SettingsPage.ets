import { Accessibility } from '../common/Accessibility';
import { Constants } from '../common/Constants';
import { Preferences } from '../common/Preferences';
import { FallDetectorService } from '../service/FallDetectorService';
import { IotController } from '../service/IotController';
import { TtsService } from '../service/TtsService';

/**
 * 终端设置页：远端服务连接、免打扰、语音播报、跌倒灵敏度与模拟跌倒演示。
 */
@Component
struct SettingsPage {
  @StorageLink('iotController') ctrl: IotController = IotController.getInstance();
  @State serverUrl: string = Preferences.get().serverUrl;
  @State sensitivity: string = Preferences.get().fallSensitivity;
  @State largeText: boolean = Preferences.get().largeText;
  @State highContrast: boolean = Preferences.get().highContrast;

  build() {
    Column() {
      Text('终端设置')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .margin({ top: 10, bottom: 12 })

      Scroll() {
        Column({ space: 10 }) {
          Row() {
            Text('语音播报回复')
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
            Toggle({ type: ToggleType.Switch, isOn: this.ctrl.voiceReplies })
              .onChange((isOn: boolean) => {
                this.ctrl.setVoiceReplies(isOn);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)

          Row() {
            Text('免打扰（SOS 除外）')
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
            Toggle({ type: ToggleType.Switch, isOn: this.ctrl.dnd })
              .onChange((isOn: boolean) => {
                this.ctrl.setDnd(isOn);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)

          Row() {
            Text('适老化大字体')
              .fontSize(Accessibility.bodySize(this.ctrl.accessibility()))
              .fontColor($r('app.color.text_primary'))
            Toggle({ type: ToggleType.Switch, isOn: this.largeText })
              .onChange((isOn: boolean) => {
                this.largeText = isOn;
                this.ctrl.setLargeText(isOn);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)

          Row() {
            Text('高对比度模式')
              .fontSize(Accessibility.bodySize(this.ctrl.accessibility()))
              .fontColor($r('app.color.text_primary'))
            Toggle({ type: ToggleType.Switch, isOn: this.highContrast })
              .onChange((isOn: boolean) => {
                this.highContrast = isOn;
                this.ctrl.setHighContrast(isOn);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)

          Row() {
            Text('低功耗模式（息屏自动开启）')
              .fontSize(Accessibility.bodySize(this.ctrl.accessibility()))
              .fontColor($r('app.color.text_primary'))
            Toggle({ type: ToggleType.Switch, isOn: this.ctrl.lowPower })
              .onChange((isOn: boolean) => {
                this.ctrl.setLowPower(isOn);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)

          Row() {
            Text('跌倒守护')
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
            Toggle({ type: ToggleType.Switch, isOn: this.ctrl.fallEnabled })
              .onChange((isOn: boolean) => {
                this.ctrl.setFallEnabled(isOn);
              })
          }
          .width('100%')
          .padding(12)
          .backgroundColor($r('app.color.surface'))
          .borderRadius(12)

          Text('跌倒灵敏度：' + this.sensitivity)
            .fontSize(13)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(12)
            .onClick(() => {
              const next: string = this.sensitivity === Constants.SENSITIVITY_HIGH
                ? Constants.SENSITIVITY_MEDIUM
                : this.sensitivity === Constants.SENSITIVITY_MEDIUM
                  ? Constants.SENSITIVITY_LOW : Constants.SENSITIVITY_HIGH;
              this.sensitivity = next;
              Preferences.update({ fallSensitivity: next }).catch(() => {});
            })

          Text('服务端：' + this.serverUrl)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(12)
            .onClick(() => {
              this.serverUrl = this.serverUrl === Constants.DEFAULT_SERVER_URL
                ? 'https://api.kangban.example.com' : Constants.DEFAULT_SERVER_URL;
              Preferences.update({ serverUrl: this.serverUrl }).catch(() => {});
            })

          Text('电量 ' + this.ctrl.batteryLevel.toString() + '% · 心率缓存 ' +
            this.ctrl.bufferedSamples.toString() + ' 条 · 离线待补发：' + this.ctrl.pendingUploads.toString() + ' 条 · 远端：' +
            (this.ctrl.remoteConnected ? '在线' : '离线可用'))
            .fontSize(Accessibility.captionSize(this.ctrl.accessibility()))
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(12)

          Button('连接远端服务', { type: ButtonType.Capsule })
            .height(Accessibility.buttonHeight(this.ctrl.accessibility()))
            .width('100%')
            .fontSize(14)
            .onClick(() => this.ctrl.reconnect())

          Button('测试扬声器', { type: ButtonType.Capsule })
            .width('100%')
            .fontSize(14)
            .backgroundColor($r('app.color.primary'))
            .onClick(() => TtsService.getInstance().testSpeaker())

          Button('模拟跌倒（演示）', { type: ButtonType.Capsule })
            .width('100%')
            .fontSize(14)
            .backgroundColor($r('app.color.danger'))
            .onClick(() => {
              FallDetectorService.getInstance().simulate();
            })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, bottom: 16 })
    .backgroundColor($r('app.color.primary_dark'))
  }
}
