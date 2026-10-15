import { CategoryIds } from '../../services/CategoryIds';
import {
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY
} from '../../services/AppPreferences';
import router from '@ohos.router';

/**
 * 「更多」已从底栏移除；本页仅保留女装入口（兼容旧路由 / 深链）。
 * 日常请在设置「首页底部标签」勾选女装进入主栏。
 */
@Component
export struct MorePage {
  @StorageLink(STORAGE_SHOW_BEAUTY) showBeauty: boolean = false;
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;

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
      Text('更多入口已收纳到「设置」')
        .fontSize(13)
        .fontColor($r('app.color.secondary_text'))
        .margin({ left: 16, top: 16, bottom: 8 })
        .alignSelf(ItemAlign.Start)

      Text('热榜 / 随手拍 / 问答 / 女装等可在设置「首页底部标签」中勾选加入底部导航。')
        .fontSize(12)
        .fontColor($r('app.color.secondary_text'))
        .margin({ left: 16, right: 16, bottom: 16 })
        .alignSelf(ItemAlign.Start)

      if (this.showBeauty) {
        Row() {
          Column() {
            Row({ space: 8 }) {
              Text('女装')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.primary_text'))
              Text('NSFW')
                .fontSize(10)
                .fontColor(Color.White)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .backgroundColor($r('app.color.accent'))
                .borderRadius(4)
            }
            Text(`post_id ${CategoryIds.BEAUTY} · 亦可加入底栏`)
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          if (!this.nsfwEnabled) {
            Text('已遮罩')
              .fontSize(11)
              .fontColor($r('app.color.secondary_text'))
              .margin({ right: 8 })
          }
          Text('›')
            .fontSize(20)
            .fontColor($r('app.color.secondary_text'))
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card_background'))
        .opacity(!this.nsfwEnabled ? 0.85 : 1)
        .onClick(() => {
          this.openBeauty();
        })
      }

      Blank()
      Text('请从首页右上角齿轮进入设置，勾选并用 ↑↓ 排序底栏标签。')
        .fontSize(11)
        .fontColor($r('app.color.secondary_text'))
        .margin({ left: 16, right: 16, bottom: 16 })
        .alignSelf(ItemAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
