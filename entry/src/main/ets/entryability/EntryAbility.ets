import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_ACCOUNT_ENABLED,
  STORAGE_CURRENT_TAB,
  STORAGE_HOME_TABS,
  STORAGE_CONTENT_BOTTOM_PAD_VP,
  STORAGE_NAV_INDICATOR_PX,
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY,
  STORAGE_STATUS_BAR_PX
} from '../services/AppPreferences';
import { DEFAULT_HOME_TABS, homeTabsToJson } from '../constants/HomeTabConfig';
import {
  AuthSession, STORAGE_AUTH_LOGGED_IN, STORAGE_AUTH_NICKNAME, STORAGE_AUTH_UID
} from '../services/AuthSession';
import { FeedPreload } from '../services/FeedPreload';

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
    AppStorage.setOrCreate(STORAGE_CURRENT_TAB, DEFAULT_HOME_TABS[0]);
    AppStorage.setOrCreate(STORAGE_STATUS_BAR_PX, 0);
    AppStorage.setOrCreate(STORAGE_NAV_INDICATOR_PX, 0);
    AppStorage.setOrCreate(STORAGE_CONTENT_BOTTOM_PAD_VP, 80);
    AppStorage.setOrCreate(STORAGE_ACCOUNT_ENABLED, false);
    AppStorage.setOrCreate(STORAGE_AUTH_LOGGED_IN, false);
    AppStorage.setOrCreate(STORAGE_AUTH_NICKNAME, '');
    AppStorage.setOrCreate(STORAGE_AUTH_UID, 0);
    AppPreferences.init(this.context).then(() => {
      if (AppPreferences.isAccountEnabled()) {
        AuthSession.init(this.context).catch(() => {
          hilog.warn(DOMAIN, 'JandanOH', '未能从本地恢复登录状态');
        });
      }
      hilog.info(DOMAIN, 'JandanOH', 'AppPreferences ready');
      FeedPreload.prefetchFromAppStorage().then(() => {
        hilog.info(DOMAIN, 'JandanOH', 'launch prefetch done');
      }).catch((e: Error) => {
        hilog.warn(DOMAIN, 'JandanOH', 'launch prefetch %{public}s', e.message ?? '');
      });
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
        // 沉浸式：发布状态栏 / 导航指示条高度（px），页面再换算 vp
        EntryAbility.publishAvoidAreasPx(win);
        try {
          win.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
            if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
              AppStorage.setOrCreate(STORAGE_STATUS_BAR_PX, data.area.topRect.height);
            } else if (data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
              AppStorage.setOrCreate(STORAGE_NAV_INDICATOR_PX, data.area.bottomRect.height);
            }
          });
        } catch (_e) {
          // older runtime may lack listener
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
    // 回前台：预取当前 Tab 约一屏（及邻页）
    FeedPreload.prefetchFromAppStorage().then(() => {
      hilog.info(DOMAIN, 'JandanOH', 'resume prefetch done');
    }).catch((e: Error) => {
      hilog.warn(DOMAIN, 'JandanOH', 'resume prefetch %{public}s', e.message ?? '');
    });
  }

  onBackground(): void {
  }

  /** 将避让区高度写入 AppStorage（单位 px，UI 侧 px2vp） */
  private static publishAvoidAreasPx(win: window.Window): void {
    try {
      const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      AppStorage.setOrCreate(STORAGE_STATUS_BAR_PX, sys.topRect.height);
    } catch (_e) {
      AppStorage.setOrCreate(STORAGE_STATUS_BAR_PX, 0);
    }
    try {
      const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      AppStorage.setOrCreate(STORAGE_NAV_INDICATOR_PX, nav.bottomRect.height);
    } catch (_e) {
      AppStorage.setOrCreate(STORAGE_NAV_INDICATOR_PX, 0);
    }
  }
}
