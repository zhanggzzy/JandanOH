import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import {
  AppPreferences,
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY
} from '../../services/AppPreferences';

/**
 * 设置：NSFW / 女装开关（Preferences 持久化，默认关）
 */
@Entry
@Component
struct SettingsPage {
  @StorageLink(STORAGE_SHOW_BEAUTY) showBeauty: boolean = false;
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;
  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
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
          Text('煎蛋 HarmonyOS NEXT 客户端\nOO/XX 投票 · 热榜/随手拍/问答 · NSFW 设置\n数据来自 api.jandan.net / i.jandan.net / WP REST\n请勿使用已失效的 oxwlxoj 接口')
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
      .margin({ top: 12 })
      .backgroundColor($r('app.color.card_background'))

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
