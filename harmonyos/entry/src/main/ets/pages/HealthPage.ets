import { HealthCollectorService } from '../service/HealthCollectorService';
import { IotController } from '../service/IotController';
import { HealthSample } from '../model/Protocol';

/**
 * 健康数据页：实时心率、一键测量血压/血糖，并自动同步到 keepHealth-server。
 */
@Component
struct HealthPage {
  @StorageLink('iotController') ctrl: IotController = IotController.getInstance();

  build() {
    Column() {
      Text('健康监测')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .margin({ top: 10, bottom: 12 })

      Row({ space: 10 }) {
        Column() {
          Text('当前心率')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
          Text((HealthCollectorService.getInstance().latestHeartRate() > 0
            ? HealthCollectorService.getInstance().latestHeartRate().toString() : '--') + ' bpm')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.primary_dark'))
        }
        .layoutWeight(1)
        .padding(12)
        .backgroundColor($r('app.color.surface'))
        .borderRadius(14)

        Column() {
          Text('跌倒守护')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
          Text(this.ctrl.fallEnabled ? '已开启' : '已关闭')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.ctrl.fallEnabled ? $r('app.color.success') : $r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .padding(12)
        .backgroundColor($r('app.color.surface'))
        .borderRadius(14)
      }
      .width('100%')

      Row({ space: 10 }) {
        Button('测血压', { type: ButtonType.Capsule })
          .fontSize(14)
          .layoutWeight(1)
          .onClick(() => this.ctrl.measureBp())
        Button('测血糖', { type: ButtonType.Capsule })
          .fontSize(14)
          .layoutWeight(1)
          .onClick(() => this.ctrl.measureSugar())
        Button('测心率', { type: ButtonType.Capsule })
          .fontSize(14)
          .layoutWeight(1)
          .onClick(() => this.ctrl.measureHeartRate())
      }
      .width('100%')
      .margin({ top: 12 })

      Row({ space: 10 }) {
        Text('电量 ' + this.ctrl.batteryLevel.toString() + '%')
          .fontSize(12)
          .fontColor(Color.White)
          .opacity(0.9)
        Text('心率缓存 ' + this.ctrl.bufferedSamples.toString() + ' 条')
          .fontSize(12)
          .fontColor(Color.White)
          .opacity(0.9)
        if (this.ctrl.abnormalCount > 0) {
          Text('异常提醒 ' + this.ctrl.abnormalCount.toString() + ' 次')
            .fontSize(12)
            .fontColor($r('app.color.danger'))
        }
      }
      .margin({ top: 8 })

      Text('最近测量')
        .fontSize(13)
        .fontColor(Color.White)
        .opacity(0.85)
        .margin({ top: 14, bottom: 8 })

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.ctrl.samples, (item: HealthSample) => {
            Row() {
              Text(item.note)
                .fontSize(14)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Text(item.value2 > 0
                ? item.value.toString() + '/' + item.value2.toString() + ' ' + item.unit
                : item.value.toString() + ' ' + item.unit)
                .fontSize(14)
                .fontColor($r('app.color.primary_dark'))
            }
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.surface'))
            .borderRadius(12)
          }, (item: HealthSample) => item.time + item.metric)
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
