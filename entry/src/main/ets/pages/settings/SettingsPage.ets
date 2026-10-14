import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_HOME_TABS,
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY
} from '../../services/AppPreferences';
import {
  allSelectableHomeTabs,
  HOME_TAB_MAX,
  HOME_TAB_MORE,
  HomeTabMeta,
  normalizeHomeTabs,
  parseHomeTabsJson
} from '../../constants/HomeTabConfig';

/**
 * 设置：NSFW / 女装 / 首页底部标签（Preferences 持久化）
 */
@Entry
@Component
struct SettingsPage {
  @StorageLink(STORAGE_SHOW_BEAUTY) showBeauty: boolean = false;
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;
  @StorageLink(STORAGE_HOME_TABS) homeTabsJson: string = '[]';
  /** 拒绝超限切换时强制重建 Toggle */
  @State private tabToggleEpoch: number = 0;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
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
        // Toggle 会先变 UI，强制靠 Storage 回写刷新
        this.tabToggleEpoch = this.tabToggleEpoch + 1;
        return;
      }
      next = current.slice();
      next.push(key);
    } else {
      // 至少保留 1 个
      if (current.length <= 1) {
        try {
          promptAction.showToast({ message: '至少保留 1 个标签', duration: 2000 });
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
      // 关掉「更多」时仍允许（入口还可从齿轮进设置）；若只剩空已拦
    }
    next = normalizeHomeTabs(next);
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AppPreferences.setHomeTabs(next);
    } catch (_e) {
      AppStorage.setOrCreate(STORAGE_HOME_TABS, this.homeTabsJson);
    }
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
      .height(56)
      .padding({ left: 16, right: 16 })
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
              Text('默认关闭。开启后出现在「更多」中（post_id=108629）。含大量成人向内容，请谨慎开启；未成年人请勿使用。')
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

          Divider().color($r('app.color.divider'))

          Column() {
            Text('首页底部标签')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.primary_text'))
            Text(`选择显示在底部毛玻璃导航上的板块。最多选 ${HOME_TAB_MAX} 个。默认：无聊图、新鲜事、更多。女装不进主栏。`)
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
                Column() {
                  Text(meta.title)
                    .fontSize(15)
                    .fontColor($r('app.color.primary_text'))
                  if (meta.key === HOME_TAB_MORE) {
                    Text('收纳热榜 / 随手拍 / 问答等；建议保留')
                      .fontSize(12)
                      .fontColor($r('app.color.secondary_text'))
                      .margin({ top: 4 })
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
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
            Text('煎蛋 HarmonyOS NEXT 客户端\n毛玻璃底部导航 · OO/XX 投票 · 热榜/随手拍/问答 · NSFW 设置\n数据来自 api.jandan.net / i.jandan.net / WP REST\n请勿使用已失效的 oxwlxoj 接口')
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
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
