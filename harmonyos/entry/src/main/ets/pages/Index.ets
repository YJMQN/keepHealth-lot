import router from '@ohos.router';
import { Accessibility } from '../common/Accessibility';
import { Constants } from '../common/Constants';
import { IotController } from '../service/IotController';
import { IotIntent } from '../model/IotIntent';

/**
 * 手表主表盘：一屏完成「一键呼救 / 报平安 / 语音指令」三大适老化触达。
 * 适配圆形表盘（466×466 及同类分辨率），大按钮、高对比、少层级。
 */
@Entry
@Component
struct Index {
  @StorageLink('iotController') ctrl: IotController = IotController.getInstance();

  private goto(page: string): void {
    router.pushUrl({ url: page }).catch(() => {
      // 页面栈满时忽略
    });
  }

  @Builder
  statusBar() {
    Row() {
      Text('康伴守护')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
      Blank()
      Text(this.ctrl.remoteConnected ? '在线' : '离线可用')
        .fontSize(12)
        .fontColor(Color.White)
        .opacity(0.88)
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 10 })
  }

  @Builder
  actionButton(title: string, icon: string, bg: ResourceColor, size: number,
    onTap: () => void) {
    Column() {
      Text(icon)
        .fontSize(size > 100 ? 30 : 24)
        .fontColor(Color.White)
      Text(title)
        .fontSize(Accessibility.scale(this.ctrl.accessibility(), size > 100 ? 17 : 14))
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .margin({ top: 6 })
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .backgroundColor(bg)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick(onTap)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        this.statusBar()

        Scroll() {
          Column() {
            // 紧急呼救主按钮（侧键同样可一键触发）
            this.actionButton('一键呼救', 'SOS', $r('app.color.danger'), 118, () => {
              this.ctrl.executeIntent(IotIntent.SOS, '', Constants.SOURCE_BUTTON);
            })

            Row({ space: 16 }) {
              this.actionButton('报平安', '✓', $r('app.color.success'), 92, () => {
                this.ctrl.executeIntent(IotIntent.CHECK_IN, '', Constants.SOURCE_BUTTON);
              })
              this.actionButton('语音指令', '🎙', $r('app.color.primary'), 92, () => {
                this.ctrl.toggleVoice();
              })
            }
            .margin({ top: 14 })

            if (this.ctrl.fallPending) {
              Column() {
                Text('检测到疑似跌倒 · ' + this.ctrl.fallCountdown + 's 后自动呼救')
                  .fontSize(Accessibility.bodySize(this.ctrl.accessibility()))
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.danger'))
                Button('误触取消（我没事）', { type: ButtonType.Capsule })
                  .width('100%')
                  .height(Accessibility.MIN_TOUCH_HEIGHT)
                  .fontSize(Accessibility.captionSize(this.ctrl.accessibility()) + 1)
                  .backgroundColor($r('app.color.success'))
                  .margin({ top: 8 })
                  .onClick(() => {
                    this.ctrl.executeIntent(IotIntent.CANCEL_SOS, '', Constants.SOURCE_BUTTON);
                  })
              }
              .width('100%')
              .padding(10)
              .backgroundColor('#FFFFF1F1')
              .borderRadius(14)
              .margin({ top: 12 })
            } else if (this.ctrl.sosActive) {
              Column() {
                Text('呼救已发出 · 已通知家人')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.danger'))
                if (this.ctrl.sosCountdown > 0) {
                  Button('误触取消（' + this.ctrl.sosCountdown + 's）', { type: ButtonType.Capsule })
                    .width('100%')
                    .height(Accessibility.MIN_TOUCH_HEIGHT)
                    .fontSize(Accessibility.captionSize(this.ctrl.accessibility()) + 1)
                    .backgroundColor($r('app.color.success'))
                    .margin({ top: 6 })
                    .onClick(() => {
                      this.ctrl.executeIntent(IotIntent.CANCEL_SOS, '', Constants.SOURCE_BUTTON);
                    })
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor('#FFFFF1F1')
              .borderRadius(14)
              .margin({ top: 12 })
            } else {
              Text(this.ctrl.lastReply)
                .fontSize(Accessibility.bodySize(this.ctrl.accessibility()) - 1)
                .fontColor(this.ctrl.accessibility().highContrast ? Color.White : $r('app.color.text_primary'))
                .maxLines(3)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .padding(12)
                .backgroundColor(this.ctrl.accessibility().highContrast ? '#FF000000' : $r('app.color.surface'))
                .borderRadius(14)
                .margin({ top: 12 })
            }

            if (this.ctrl.listening) {
              Text(this.ctrl.voiceStatus)
                .fontSize(12)
                .fontColor($r('app.color.primary'))
                .margin({ top: 8 })
            }

            Row({ space: 10 }) {
              Button('健康', { type: ButtonType.Capsule })
                .fontSize(13)
                .layoutWeight(1)
                .backgroundColor($r('app.color.primary_dark'))
                .onClick(() => this.goto('pages/HealthPage'))
              Button('语音', { type: ButtonType.Capsule })
                .fontSize(13)
                .layoutWeight(1)
                .backgroundColor($r('app.color.primary_dark'))
                .onClick(() => this.goto('pages/VoicePage'))
              Button('设置', { type: ButtonType.Capsule })
                .fontSize(13)
                .layoutWeight(1)
                .backgroundColor($r('app.color.primary_dark'))
                .onClick(() => this.goto('pages/SettingsPage'))
            }
            .width('100%')
            .margin({ top: 14, bottom: 14 })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.primary_dark'))
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.primary_dark'))
  }
}
