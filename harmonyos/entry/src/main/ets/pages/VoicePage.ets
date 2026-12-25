import { Accessibility } from '../common/Accessibility';
import { Constants } from '../common/Constants';
import { IotCommandParser } from '../service/IotCommandParser';
import { IotController } from '../service/IotController';
import { IotEvent } from '../model/Protocol';

/**
 * 语音指令页：真实端侧语音识别 + 快捷短语一键执行 + 触达历史。
 * 手环无麦克风时，快捷短语同样可完成全部常用意图。
 */
@Component
struct VoicePage {
  @StorageLink('iotController') ctrl: IotController = IotController.getInstance();
  private phrases: string[] = IotCommandParser.quickPhrases();

  build() {
    Column() {
      Text('语音指令 · 小康小康')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .margin({ top: 10, bottom: 12 })

      if (!this.ctrl.voiceAvailable) {
        Text('当前设备不支持端侧语音识别，请直接使用下方快捷短语一键执行。')
          .fontSize(Accessibility.captionSize(this.ctrl.accessibility()))
          .fontColor(Color.White)
          .backgroundColor($r('app.color.danger'))
          .padding(8)
          .borderRadius(10)
          .margin({ bottom: 10 })
      }

      Button(this.ctrl.listening ? '点击停止聆听' : '按住说话 / 点击唤醒')
        .width('100%')
        .height(Accessibility.buttonHeight(this.ctrl.accessibility()))
        .fontSize(Accessibility.bodySize(this.ctrl.accessibility()) + 2)
        .backgroundColor(this.ctrl.listening ? $r('app.color.danger') : $r('app.color.primary'))
        .onClick(() => this.ctrl.toggleVoice())

      if (this.ctrl.voiceStatus.length > 0) {
        Text(this.ctrl.voiceStatus)
          .fontSize(13)
          .fontColor(Color.White)
          .opacity(0.9)
          .margin({ top: 8 })
      }

      Text('快捷短语（免语音一键执行）')
        .fontSize(13)
        .fontColor(Color.White)
        .opacity(0.85)
        .margin({ top: 14, bottom: 8 })

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.phrases, (phrase: string) => {
            Button(phrase, { type: ButtonType.Capsule })
              .width('100%')
              .fontSize(Accessibility.captionSize(this.ctrl.accessibility()) + 1)
              .height(Accessibility.MIN_TOUCH_HEIGHT)
              .backgroundColor('#FFFFFFFF')
              .fontColor($r('app.color.primary_dark'))
              .onClick(() => this.ctrl.executeText(phrase, Constants.SOURCE_VOICE))
          }, (phrase: string) => phrase)

          Text('最近触达')
            .fontSize(Accessibility.captionSize(this.ctrl.accessibility()) + 1)
            .fontColor(Color.White)
            .opacity(0.85)
            .margin({ top: 10 })

          ForEach(this.ctrl.events.slice(0, 8), (item: IotEvent) => {
            Row() {
              Column() {
                Text(item.label)
                  .fontSize(Accessibility.captionSize(this.ctrl.accessibility()) + 1)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_primary'))
                Text(item.inputText)
                  .fontSize(11)
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding(10)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(12)
          }, (item: IotEvent) => item.id)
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
