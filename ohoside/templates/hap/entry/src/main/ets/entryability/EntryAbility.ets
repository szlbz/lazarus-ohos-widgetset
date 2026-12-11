import UIAbility from '@ohos.app.ability.UIAbility';
import { Want } from '@kit.AbilityKit';
import { AbilityConstant } from '@kit.AbilityKit';
import hilog from '@ohos.hilog';
import window from '@ohos.window';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x3200, 'LclBridge', 'EntryAbility onCreate');
  }

  onDestroy(): void {
    hilog.info(0x3200, 'LclBridge', 'EntryAbility onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x3200, 'LclBridge', 'loadContent failed: %{public}d', err.code);
      }
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(0x3200, 'LclBridge', 'EntryAbility onWindowStageDestroy');
  }

  onForeground(): void {}
  onBackground(): void {}
}
