import router from '@ohos.router';
import { FeedListPage } from './FeedListPage';
import { CategoryIds } from '../../services/CategoryIds';

interface FeedSectionParams {
  postId?: number;
  title?: string;
  maskNsfw?: boolean;
}

/**
 * 任意板块列表页（随手拍 / 问答 / 女装等），复用 FeedListPage
 */
@Entry
@Component
struct FeedSectionPage {
  @State postId: number = CategoryIds.OOXX;
  @State title: string = '板块';
  @State maskNsfw: boolean = false;

  aboutToAppear(): void {
    const params = router.getParams() as FeedSectionParams;
    if (params) {
      this.postId = params.postId ?? CategoryIds.OOXX;
      this.title = params.title ?? CategoryIds.displayName(this.postId);
      this.maskNsfw = params.maskNsfw === true;
    } else {
      this.title = CategoryIds.displayName(this.postId);
    }
  }

  /** 打开 ImageViewer 时禁止源页默认侧滑/淡出，配合查看器黑底 scrim */
  pageTransition() {
    PageTransitionEnter({ type: RouteType.None, duration: 0 })
    PageTransitionExit({ type: RouteType.None, duration: 0 })
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Row({ space: 6 }) {
          Text(this.title)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
          if (this.maskNsfw) {
            Text('NSFW')
              .fontSize(10)
              .fontColor(Color.White)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor($r('app.color.accent'))
              .borderRadius(4)
          }
        }
        Blank()
        Text('  ')
          .fontSize(16)
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.card_background'))

      if (this.maskNsfw) {
        Text('内容可能不适；可在设置中开启「显示 NSFW」取消列表遮罩。')
          .fontSize(11)
          .fontColor($r('app.color.secondary_text'))
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 4 })
      }

      FeedListPage({ postId: this.postId, maskNsfw: this.maskNsfw })
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
