import { NewsListPage } from './news/NewsListPage';
import { FeedListPage } from './feed/FeedListPage';
import { MorePage } from './more/MorePage';
import { BottomNavItem } from '../components/BottomNavItem';
import { CategoryIds } from '../services/CategoryIds';
import {
  AppPreferences,
  STORAGE_HOME_TABS
} from '../services/AppPreferences';
import {
  DEFAULT_HOME_TABS,
  HOME_TAB_DUAN,
  HOME_TAB_NEWS,
  HOME_TAB_OOXX,
  HOME_TAB_PIC,
  HOME_TAB_QA,
  HOME_TAB_TREEHOLE,
  homeTabSymbol,
  homeTabTitle,
  parseHomeTabsJson
} from '../constants/HomeTabConfig';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import router from '@ohos.router';

/** 底部标签内容区高度（不含系统导航指示条） */
const BOTTOM_BAR_CONTENT_VP: number = 56;

/**
 * 主页：毛玻璃底部导航（替代顶栏「煎蛋/设置」+ 顶部 Tabs）
 * 默认启用：无聊图 → 新鲜事 → 更多（图流优先）
 * 仅挂载当前 Tab 内容（lazy）
 *
 * 模糊 API：.backgroundBlurStyle(BlurStyle.COMPONENT_THICK) + 半透明底
 * （评估过 @kit.UIDesignKit HdsTabs 底栏+blur；动态标签/懒加载/右侧齿轮用自定义底栏更清晰）
 *
 * 底部白条：EntryAbility setWindowLayoutFullScreen + 根/底栏 expandSafeArea(BOTTOM)
 */
@Entry
@Component
struct Index {
  @StorageLink(STORAGE_HOME_TABS) homeTabsJson: string = JSON.stringify(DEFAULT_HOME_TABS);
  @State currentKey: string = HOME_TAB_PIC;
  @State bottomInsetVp: number = 0;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
    this.syncCurrentKey();
    this.refreshBottomInset(ctx);
  }

  aboutToUpdate(): void {
    this.syncCurrentKey();
  }

  private enabledTabs(): string[] {
    return parseHomeTabsJson(this.homeTabsJson);
  }

  private syncCurrentKey(): void {
    const tabs = this.enabledTabs();
    let found = false;
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i] === this.currentKey) {
        found = true;
        break;
      }
    }
    if (!found && tabs.length > 0) {
      this.currentKey = tabs[0];
    }
  }

  private refreshBottomInset(ctx: common.UIAbilityContext): void {
    try {
      window.getLastWindow(ctx).then((win: window.Window) => {
        try {
          const area = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          const px = area.bottomRect.height;
          const vp = this.getUIContext().px2vp(px);
          this.bottomInsetVp = vp > 0 ? vp : 0;
        } catch (_e) {
          this.bottomInsetVp = 0;
        }
      }).catch(() => {
        this.bottomInsetVp = 0;
      });
    } catch (_e) {
      this.bottomInsetVp = 0;
    }
  }

  private contentBottomPad(): number {
    return BOTTOM_BAR_CONTENT_VP + this.bottomInsetVp;
  }

  private openSettings(): void {
    router.pushUrl({ url: 'pages/settings/SettingsPage' });
  }

  private selectTab(key: string): void {
    this.currentKey = key;
  }

  @Builder
  TabBody() {
    if (this.currentKey === HOME_TAB_NEWS) {
      NewsListPage()
    } else if (this.currentKey === HOME_TAB_PIC) {
      FeedListPage({ postId: CategoryIds.PIC })
    } else if (this.currentKey === HOME_TAB_DUAN) {
      FeedListPage({ postId: CategoryIds.DUAN })
    } else if (this.currentKey === HOME_TAB_TREEHOLE) {
      FeedListPage({ postId: CategoryIds.TREEHOLE })
    } else if (this.currentKey === HOME_TAB_OOXX) {
      FeedListPage({ postId: CategoryIds.OOXX })
    } else if (this.currentKey === HOME_TAB_QA) {
      FeedListPage({ postId: CategoryIds.QA })
    } else {
      MorePage()
    }
  }

  @Builder
  FrostedBottomBar() {
    Column() {
      Row() {
        ForEach(this.enabledTabs(), (key: string) => {
          BottomNavItem({
            tabKey: key,
            title: homeTabTitle(key),
            symbol: homeTabSymbol(key),
            selected: this.currentKey === key,
            onSelect: (k: string) => {
              this.selectTab(k);
            }
          })
        }, (key: string) => `tab-${key}`)

        Column({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.gearshape'))
            .fontSize(20)
            .fontColor([$r('app.color.secondary_text')])
          Text('设置')
            .fontSize(10)
            .fontColor($r('app.color.secondary_text'))
        }
        .width(52)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.openSettings();
        })
      }
      .width('100%')
      .height(BOTTOM_BAR_CONTENT_VP)
      .padding({ left: 4, right: 4 })

      Row()
        .width('100%')
        .height(this.bottomInsetVp)
    }
    .width('100%')
    .backgroundColor('#99FFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.TabBody()
      }
      .width('100%')
      .height('100%')
      .padding({ bottom: this.contentBottomPad() })
      .backgroundColor($r('app.color.page_background'))

      this.FrostedBottomBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
