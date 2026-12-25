import UIAbility from '@ohos.app.ability.UIAbility';
import window from '@ohos.window';
import { BusinessError } from '@ohos.base';
import { Logger } from '../common/Logger';
import { IotController } from '../service/IotController';

export default class EntryAbility extends UIAbility {
  onCreate(want: Object, launchParam: Object): void {
    Logger.info('EntryAbility onCreate');
    AppStorage.setOrCreate<IotController>('iotController', IotController.getInstance());
    IotController.getInstance().init(this.context)
      .catch((err: Error) => Logger.error('controller init failed', err.message));
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        Logger.error('loadContent failed', JSON.stringify(err));
        return;
      }
      Logger.info('loadContent success');
    });
  }

  onForeground(): void {
    IotController.getInstance().onAbilityForeground();
  }

  onBackground(): void {
    IotController.getInstance().onAbilityBackground();
  }

  onDestroy(): void {
    Logger.info('EntryAbility onDestroy');
    IotController.getInstance().onAbilityDestroy();
  }
}
