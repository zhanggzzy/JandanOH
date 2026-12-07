import { BottomNavItem } from '../components/BottomNavItem';
import { TabPageHost } from '../components/TabPageHost';
import { AccountWebBridgeHost } from '../components/AccountWebBridgeHost';
import {
  AppPreferences,
  STORAGE_ACCOUNT_ENABLED,
  STORAGE_CONTENT_BOTTOM_PAD_VP,
  STORAGE_CURRENT_TAB,
  STORAGE_HOME_TABS,
  STORAGE_NAV_INDICATOR_PX,
  STORAGE_STATUS_BAR_PX
} from '../services/AppPreferences';
import {
  DEFAULT_HOME_TABS,
  HOME_TAB_PIC,
  homeTabSymbol,
  homeTabTitle,
  parseHomeTabsJson
} from '../constants/HomeTabConfig';
import { FeedPreload } from '../services/FeedPreload';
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
/** 胶囊最大宽度（vp）；项数增多时不无限拉宽 */
const FLOAT_MAX_WIDTH_VP: number = 340;
/** 单项理想宽度 */
const ITEM_IDEAL_VP: number = 68;
/** 顶栏内容行高度（不含状态栏 inset） */
const TOP_BAR_CONTENT_VP: number = 48;

/**
 * 主页：顶栏标题 + 右上角设置；毛玻璃悬浮底栏（仅已选板块）
 * 默认：热榜 → 无聊图 → 新鲜事 → 段子；1 个 Tab 时隐藏底栏
 * 相邻 Tab 左右滑动（Swiper）；启动/切入时预取当前与邻页
 * 沉浸式：顶栏 pad 状态栏；底栏半透明毛玻璃悬浮，列表延伸至底边可透视
 */
@Entry
@Component
struct Index {
  @StorageLink(STORAGE_HOME_TABS) homeTabsJson: string = JSON.stringify(DEFAULT_HOME_TABS);
  @StorageProp(STORAGE_ACCOUNT_ENABLED) accountEnabled: boolean = false;
  /** EntryAbility 写入的避让区高度（px） */
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;
  @StorageLink(STORAGE_NAV_INDICATOR_PX) navIndicatorPx: number = 0;
  @State currentKey: string = HOME_TAB_PIC;
  @State currentIndex: number = 0;
  @State topInsetVp: number = 0;
  @State bottomInsetVp: number = 0;
  @State screenWidthVp: number = 390;
  private tabSwiper: SwiperController = new SwiperController();

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).then(() => {
      this.syncCurrentKey();
      this.prefetchAroundCurrent();
    }).catch(() => {
      this.syncCurrentKey();
    });
    this.applyInsetsFromStorage();
    this.refreshSafeInsets(ctx);
  }

  aboutToUpdate(): void {
    this.syncCurrentKey();
    this.applyInsetsFromStorage();
    this.publishContentBottomPad();
  }

  private enabledTabs(): string[] {
    return parseHomeTabsJson(this.homeTabsJson);
  }

  private showBottomBar(): boolean {
    return this.enabledTabs().length >= 2;
  }

  private syncCurrentKey(): void {
    const tabs = this.enabledTabs();
    let found = false;
    let idx = 0;
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i] === this.currentKey) {
        found = true;
        idx = i;
        break;
      }
    }
    if (!found && tabs.length > 0) {
      this.currentKey = tabs[0];
      idx = 0;
    }
    this.currentIndex = idx;
    AppStorage.setOrCreate(STORAGE_CURRENT_TAB, this.currentKey);
  }

  /** 将 AppStorage 中的 px 避让高度换算为 vp */
  private applyInsetsFromStorage(): void {
    try {
      const ui = this.getUIContext();
      const top = ui.px2vp(this.statusBarPx);
      const bottom = ui.px2vp(this.navIndicatorPx);
      this.topInsetVp = top > 0 ? top : 0;
      this.bottomInsetVp = bottom > 0 ? bottom : 0;
    } catch (_e) {
      // keep previous
    }
    this.publishContentBottomPad();
  }

  private refreshSafeInsets(ctx: common.UIAbilityContext): void {
    try {
      window.getLastWindow(ctx).then((win: window.Window) => {
        try {
          const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
          AppStorage.setOrCreate(STORAGE_STATUS_BAR_PX, sys.topRect.height);
        } catch (_e) {
          // keep
        }
        try {
          const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          AppStorage.setOrCreate(STORAGE_NAV_INDICATOR_PX, nav.bottomRect.height);
        } catch (_e) {
          // keep
        }
        this.applyInsetsFromStorage();
      }).catch(() => {
        this.applyInsetsFromStorage();
      });
    } catch (_e) {
      this.applyInsetsFromStorage();
    }
  }

  /** 列表滚动末留白高度：供末尾透明 ListItem 占位，不在根 Column / List.padding 画实心托盘 */
  private contentBottomPad(): number {
    if (!this.showBottomBar()) {
      return this.bottomInsetVp + CONTENT_GAP_VP;
    }
    return BOTTOM_BAR_CONTENT_VP + FLOAT_BOTTOM_MARGIN_VP + this.bottomInsetVp + CONTENT_GAP_VP;
  }

  private publishContentBottomPad(): void {
    AppStorage.setOrCreate(STORAGE_CONTENT_BOTTOM_PAD_VP, this.contentBottomPad());
  }

  private capsuleWidth(): number {
    const n = this.enabledTabs().length;
    if (n < 2) {
      return 0;
    }
    const avail = this.screenWidthVp - 2 * FLOAT_SIDE_MARGIN_VP;
    const ideal = n * ITEM_IDEAL_VP + 8;
    let w = ideal;
    if (w > FLOAT_MAX_WIDTH_VP) {
      w = FLOAT_MAX_WIDTH_VP;
    }
    if (w > avail) {
      w = avail;
    }
    const minW = n * 52 + 8;
    if (w < minW && minW <= avail) {
      w = minW;
    }
    return w;
  }

  private openSettings(): void {
    router.pushUrl({ url: 'pages/settings/SettingsPage' });
  }

  private selectTab(key: string): void {
    const tabs = this.enabledTabs();
    let idx = 0;
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i] === key) {
        idx = i;
        break;
      }
    }
    this.currentKey = key;
    this.currentIndex = idx;
    AppStorage.setOrCreate(STORAGE_CURRENT_TAB, key);
    try {
      this.tabSwiper.changeIndex(idx, true);
    } catch (_e) {
      // ignore
    }
    this.prefetchAroundCurrent();
  }

  private onSwiperChange(index: number): void {
    const tabs = this.enabledTabs();
    if (index < 0 || index >= tabs.length) {
      return;
    }
    this.currentIndex = index;
    this.currentKey = tabs[index];
    AppStorage.setOrCreate(STORAGE_CURRENT_TAB, this.currentKey);
    this.prefetchAroundCurrent();
  }

  private prefetchAroundCurrent(): void {
    const tabs = this.enabledTabs();
    FeedPreload.prefetchAround(this.currentKey, tabs).catch(() => {});
  }

  @Builder
  TopBar() {
    Row() {
      Text(homeTabTitle(this.currentKey))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.primary_text'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      SymbolGlyph($r('sys.symbol.gearshape'))
        .fontSize(22)
        .fontColor([$r('app.color.secondary_text')])
        .padding(8)
        .onClick(() => {
          this.openSettings();
        })
    }
    .width('100%')
    .height(TOP_BAR_CONTENT_VP + this.topInsetVp)
    .padding({
      left: 16,
      right: 8,
      top: this.topInsetVp
    })
    .backgroundColor($r('app.color.card_background'))
  }

  @Builder
  TabSwiperBody() {
    Swiper(this.tabSwiper) {
      ForEach(this.enabledTabs(), (key: string) => {
        TabPageHost({ tabKey: key })
      }, (key: string) => `swiper-${key}-${this.homeTabsJson}`)
    }
    .index(this.currentIndex)
    .loop(false)
    .indicator(false)
    .cachedCount(1)
    .duration(280)
    .curve(Curve.EaseInOut)
    .onChange((index: number) => {
      this.onSwiperChange(index);
    })
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  FrostedBottomBar() {
    // 全宽透明行：只居中放置胶囊，左右/底下不铺实色托盘
    Row() {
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
      }
      .width(this.capsuleWidth())
      .height(BOTTOM_BAR_CONTENT_VP)
      .padding({ left: 4, right: 4 })
      .borderRadius(FLOAT_RADIUS_VP)
      .clip(true)
      .backgroundColor('#66FFFFFF')
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
      .shadow({
        radius: 16,
        color: '#1A000000',
        offsetX: 0,
        offsetY: 4
      })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({
      left: FLOAT_SIDE_MARGIN_VP,
      right: FLOAT_SIDE_MARGIN_VP,
      bottom: this.bottomInsetVp + FLOAT_BOTTOM_MARGIN_VP
    })
    .backgroundColor(Color.Transparent)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  /**
   * ImageViewer 自管黑底 scrim + 矩形缩放；源页禁止默认侧滑/淡入淡出，
   * 否则 push/back 时列表会残留抽屉式位移，盖不住「原页上淡入黑底」。
   */
  pageTransition() {
    PageTransitionEnter({ type: RouteType.None, duration: 0 })
    PageTransitionExit({ type: RouteType.None, duration: 0 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 内容铺满屏高（含底栏下方），列表自带 bottom pad 滚动让位；无实心 dock
      Column() {
        this.TopBar()
        this.TabSwiperBody()
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.page_background'))
      // 内容列延伸进底安全区，列表可滚到胶囊下方；勿再 Column.padding(bottom) 画托盘
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])

      if (this.showBottomBar()) {
        this.FrostedBottomBar()
      }

      if (this.accountEnabled) {
        AccountWebBridgeHost()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width);
      if (!Number.isNaN(w) && w > 0) {
        this.screenWidthVp = w;
      }
      this.applyInsetsFromStorage();
    })
  }
}
