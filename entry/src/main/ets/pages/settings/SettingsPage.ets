import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_HOME_TABS,
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY,
  STORAGE_STATUS_BAR_PX
} from '../../services/AppPreferences';
import {
  allSelectableHomeTabs,
  HOME_TAB_MAX,
  HOME_TAB_MIN,
  HomeTabMeta,
  homeTabTitle,
  moveHomeTab,
  normalizeHomeTabs,
  parseHomeTabsJson
} from '../../constants/HomeTabConfig';
import { CategoryIds } from '../../services/CategoryIds';

/**
 * 设置：NSFW / 女装 / 首页底部标签（勾选 + ↑↓ 排序，Preferences 持久化）
 */
@Entry
@Component
struct SettingsPage {
  @StorageLink(STORAGE_SHOW_BEAUTY) showBeauty: boolean = false;
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;
  @StorageLink(STORAGE_HOME_TABS) homeTabsJson: string = '[]';
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;
  /** 拒绝超限切换时强制重建 Toggle */
  @State private tabToggleEpoch: number = 0;
  @State private topInsetVp: number = 0;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
    this.syncTopInset();
  }

  aboutToUpdate(): void {
    this.syncTopInset();
  }

  private syncTopInset(): void {
    try {
      const vp = this.getUIContext().px2vp(this.statusBarPx);
      this.topInsetVp = vp > 0 ? vp : 0;
    } catch (_e) {
      this.topInsetVp = 0;
    }
  }

  private enabledKeys(): string[] {
    return parseHomeTabsJson(this.homeTabsJson);
  }

  private isTabOn(key: string): boolean {
    const keys = this.enabledKeys();
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] === key) {
        return true;
      }
    }
    return false;
  }

  private async persistTabs(next: string[]): Promise<void> {
    const normalized = normalizeHomeTabs(next);
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AppPreferences.setHomeTabs(normalized);
    } catch (_e) {
      AppStorage.setOrCreate(STORAGE_HOME_TABS, this.homeTabsJson);
    }
  }

  private async onNsfwChange(isOn: boolean): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AppPreferences.setNsfwEnabled(isOn);
    } catch (_e) {
      this.nsfwEnabled = !isOn;
    }
  }

  private async onBeautyChange(isOn: boolean): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AppPreferences.setShowBeauty(isOn);
    } catch (_e) {
      this.showBeauty = !isOn;
    }
  }

  private async onHomeTabToggle(key: string, wantOn: boolean): Promise<void> {
    const current = this.enabledKeys();
    let next: string[] = [];
    if (wantOn) {
      if (current.length >= HOME_TAB_MAX) {
        try {
          promptAction.showToast({ message: `最多选 ${HOME_TAB_MAX} 个`, duration: 2000 });
        } catch (_e) {
          // ignore
        }
        this.tabToggleEpoch = this.tabToggleEpoch + 1;
        return;
      }
      next = current.slice();
      next.push(key);
    } else {
      if (current.length <= HOME_TAB_MIN) {
        try {
          promptAction.showToast({ message: `至少保留 ${HOME_TAB_MIN} 个标签`, duration: 2000 });
        } catch (_e) {
          // ignore
        }
        this.tabToggleEpoch = this.tabToggleEpoch + 1;
        return;
      }
      for (let i = 0; i < current.length; i++) {
        if (current[i] !== key) {
          next.push(current[i]);
        }
      }
    }
    await this.persistTabs(next);
  }

  private async onReorder(from: number, to: number): Promise<void> {
    const next = moveHomeTab(this.enabledKeys(), from, to);
    await this.persistTabs(next);
  }

  private openBeauty(): void {
    router.pushUrl({
      url: 'pages/feed/FeedSectionPage',
      params: {
        postId: CategoryIds.BEAUTY,
        title: '女装',
        maskNsfw: !this.nsfwEnabled,
      }
    });
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('设置')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        Text('  ')
          .fontSize(16)
      }
      .width('100%')
      .height(56 + this.topInsetVp)
      .padding({ left: 16, right: 16, top: this.topInsetVp })
      .backgroundColor($r('app.color.card_background'))

      Scroll() {
        Column({ space: 0 }) {
          Row() {
            Column() {
              Text('显示 NSFW 内容')
                .fontSize(15)
                .fontColor($r('app.color.primary_text'))
              Text('关闭时，女装等 NSFW 列表图片将模糊遮罩。默认关闭。')
                .fontSize(12)
                .fontColor($r('app.color.secondary_text'))
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.nsfwEnabled })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.onNsfwChange(isOn);
              })
          }
          .width('100%')
          .padding(16)

          Divider().color($r('app.color.divider'))

          Row() {
            Column() {
              Text('显示「女装」板块')
                .fontSize(15)
                .fontColor($r('app.color.primary_text'))
              Text('默认关闭。开启后可在下方进入（post_id=108629）。含大量成人向内容，请谨慎开启；未成年人请勿使用。女装不进底部导航。')
                .fontSize(12)
                .fontColor($r('app.color.secondary_text'))
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.showBeauty })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.onBeautyChange(isOn);
              })
          }
          .width('100%')
          .padding(16)

          if (this.showBeauty) {
            Divider().color($r('app.color.divider'))
            Row() {
              Text('打开女装板块')
                .fontSize(15)
                .fontColor($r('app.color.accent'))
              Blank()
              Text('›')
                .fontSize(18)
                .fontColor($r('app.color.secondary_text'))
            }
            .width('100%')
            .padding(16)
            .onClick(() => {
              this.openBeauty();
            })
          }

          Divider().color($r('app.color.divider'))

          Column() {
            Text('首页底部标签')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.primary_text'))
            Text(`勾选显示在底部毛玻璃导航上的板块（${HOME_TAB_MIN}–${HOME_TAB_MAX} 个）。下方「底栏顺序」可用 ↑↓ 调整。恰好 1 个时隐藏底栏。默认：热榜、无聊图、新鲜事、段子。`)
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 8 })
          .alignItems(HorizontalAlign.Start)

          ForEach(allSelectableHomeTabs(), (meta: HomeTabMeta) => {
            Column() {
              Divider().color($r('app.color.divider'))
              Row() {
                Text(meta.title)
                  .fontSize(15)
                  .fontColor($r('app.color.primary_text'))
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.isTabOn(meta.key) })
                  .selectedColor($r('app.color.accent'))
                  .onChange((isOn: boolean) => {
                    this.onHomeTabToggle(meta.key, isOn);
                  })
              }
              .width('100%')
              .padding(16)
            }
          }, (meta: HomeTabMeta) => `home-tab-${meta.key}-${this.tabToggleEpoch}-${this.homeTabsJson}`)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('底栏顺序')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.primary_text'))
            Text('用 ↑↓ 调整底部导航从左到右的顺序。')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 8 })
          .alignItems(HorizontalAlign.Start)

          ForEach(this.enabledKeys(), (key: string, index: number) => {
            Column() {
              Divider().color($r('app.color.divider'))
              Row({ space: 8 }) {
                Text(homeTabTitle(key))
                  .fontSize(15)
                  .fontColor($r('app.color.primary_text'))
                  .layoutWeight(1)
                Text('↑')
                  .fontSize(16)
                  .fontColor(index === 0 ? $r('app.color.divider') : $r('app.color.accent'))
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .onClick(() => {
                    if (index > 0) {
                      this.onReorder(index, index - 1);
                    }
                  })
                Text('↓')
                  .fontSize(16)
                  .fontColor(index >= this.enabledKeys().length - 1 ? $r('app.color.divider') : $r('app.color.accent'))
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .onClick(() => {
                    if (index < this.enabledKeys().length - 1) {
                      this.onReorder(index, index + 1);
                    }
                  })
              }
              .width('100%')
              .padding(16)
            }
          }, (key: string, index: number) => `order-${key}-${index}-${this.homeTabsJson}`)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('CDN 线路')
              .fontSize(15)
              .fontColor($r('app.color.primary_text'))
            Text('使用接口返回的绝对图床 URL（img.wangmoyu.com），无需切换')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('关于')
              .fontSize(15)
              .fontColor($r('app.color.primary_text'))
            Text('煎蛋 HarmonyOS NEXT 客户端\n顶栏设置 · 毛玻璃底栏 · 左右滑动切 Tab · 热榜筛选粘性条 · OO/XX 投票 · NSFW\n数据来自 api.jandan.net / i.jandan.net / WP REST\n请勿使用已失效的 oxwlxoj 接口')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
              .lineHeight(18)
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .margin({ top: 12, bottom: 24 })
        .backgroundColor($r('app.color.card_background'))
        .borderRadius(8)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
