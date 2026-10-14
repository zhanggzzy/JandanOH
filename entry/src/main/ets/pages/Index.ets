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
/** 悬浮底栏相对屏幕左右边距 */
const FLOAT_SIDE_MARGIN_VP: number = 18;
/** 悬浮底栏相对安全区上沿的底部外边距 */
const FLOAT_BOTTOM_MARGIN_VP: number = 14;
/** 列表内容与悬浮底栏之间的额外空隙 */
const CONTENT_GAP_VP: number = 8;
/** 悬浮胶囊圆角 */
const FLOAT_RADIUS_VP: number = 30;

/**
 * 主页：毛玻璃悬浮底部导航（HarmonyOS 风格胶囊，非贴边）
 * 默认启用：无聊图 → 新鲜事 → 更多（图流优先）
 * 仅挂载当前 Tab 内容（lazy）
 *
 * 模糊 API：.backgroundBlurStyle(BlurStyle.COMPONENT_THICK) + 半透明底
 * （评估过 @kit.UIDesignKit HdsTabs 底栏+blur；动态标签/懒加载/右侧齿轮用自定义底栏更清晰）
 *
 * 悬浮：左右 margin + 底部 bottomInsetVp + FLOAT_BOTTOM_MARGIN；圆角胶囊，不 expandSafeArea BOTTOM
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

  /** 列表需让出：胶囊高度 + 底边距 + 安全区 + 少许空隙 */
  private contentBottomPad(): number {
    return BOTTOM_BAR_CONTENT_VP + FLOAT_BOTTOM_MARGIN_VP + this.bottomInsetVp + CONTENT_GAP_VP;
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
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.openSettings();
      })
    }
    .width('100%')
    .height(BOTTOM_BAR_CONTENT_VP)
    .padding({ left: 4, right: 4 })
    .margin({
      left: FLOAT_SIDE_MARGIN_VP,
      right: FLOAT_SIDE_MARGIN_VP,
      bottom: this.bottomInsetVp + FLOAT_BOTTOM_MARGIN_VP
    })
    .borderRadius(FLOAT_RADIUS_VP)
    .backgroundColor('#99FFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
    .shadow({
      radius: 16,
      color: '#1A000000',
      offsetX: 0,
      offsetY: 4
    })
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
