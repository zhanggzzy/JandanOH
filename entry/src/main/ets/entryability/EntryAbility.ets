import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_HOME_TABS,
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY
} from '../services/AppPreferences';
import { DEFAULT_HOME_TABS, homeTabsToJson } from '../constants/HomeTabConfig';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (_e) {
      // older SDK may not support; ignore
    }
    // 默认值先占位，Preferences 异步加载后覆盖
    AppStorage.setOrCreate(STORAGE_SHOW_BEAUTY, false);
    AppStorage.setOrCreate(STORAGE_NSFW_ENABLED, false);
    AppStorage.setOrCreate(STORAGE_HOME_TABS, homeTabsToJson(DEFAULT_HOME_TABS));
    AppPreferences.init(this.context).then(() => {
      hilog.info(DOMAIN, 'JandanOH', 'AppPreferences ready');
    }).catch((e: Error) => {
      hilog.error(DOMAIN, 'JandanOH', 'AppPreferences init failed %{public}s', e.message ?? '');
    });
    hilog.info(DOMAIN, 'JandanOH', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'JandanOH', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'JandanOH', 'onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'JandanOH', 'loadContent failed %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'JandanOH', 'loadContent ok');
      // 边到边：内容/毛玻璃底栏可延伸到系统导航指示条区域，消除底部白条
      windowStage.getMainWindow().then((win: window.Window) => {
        win.setWindowLayoutFullScreen(true).then(() => {
          hilog.info(DOMAIN, 'JandanOH', 'setWindowLayoutFullScreen ok');
        }).catch((e: Error) => {
          hilog.warn(DOMAIN, 'JandanOH', 'setWindowLayoutFullScreen failed %{public}s', e.message ?? '');
        });
        try {
          win.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            navigationBarColor: '#00000000',
            statusBarContentColor: '#222222',
            navigationBarContentColor: '#222222'
          });
        } catch (_e) {
          // optional styling
        }
      }).catch((e: Error) => {
        hilog.warn(DOMAIN, 'JandanOH', 'getMainWindow failed %{public}s', e.message ?? '');
      });
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'JandanOH', 'onWindowStageDestroy');
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
