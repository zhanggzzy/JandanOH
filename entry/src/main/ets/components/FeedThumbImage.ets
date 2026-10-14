import { ImageLayoutUtil } from '../utils/ImageLayoutUtil';
import router from '@ohos.router';

/**
 * 列表 / 瀑布流 / 详情缩略图：
 * maxHeight 裁切长图 +「长图」/「查看长图」角标 + NSFW
 */
@Component
export struct FeedThumbImage {
  @Prop url: string = '';
  @Prop fullUrls: string[] = [];
  @Prop imageIndex: number = 0;
  @Prop maskNsfw: boolean = false;
  /** list | masonry | detail */
  @Prop layoutMode: string = 'list';
  @Prop maxHeight: number = ImageLayoutUtil.LIST_MAX_HEIGHT;
  /** masonry 预设宽高比（宽/高） */
  @Prop preferAspect: number = 1.0;
  @Prop showCountBadge: number = 0;
  onOpenImage?: (urls: string[], index: number) => void;

  @State private isLong: boolean = false;

  private open(): void {
    if (this.onOpenImage) {
      this.onOpenImage(this.fullUrls, this.imageIndex);
    } else if (this.fullUrls.length > 0) {
      router.pushUrl({
        url: 'pages/feed/ImageViewerPage',
        params: { urls: this.fullUrls, index: this.imageIndex }
      });
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.layoutMode === 'masonry') {
        Image(this.url)
          .width('100%')
          .height(this.isLong ? this.maxHeight : undefined)
          .aspectRatio(this.isLong ? undefined : this.preferAspect)
          .constraintSize({ maxHeight: this.maxHeight })
          .objectFit(ImageFit.Cover)
          .backgroundColor('#F0F0F0')
          .blur(this.maskNsfw ? 24 : 0)
          .onComplete((e) => {
            if (e && e.width > 0 && e.height > 0) {
              this.isLong = ImageLayoutUtil.isLongAspect(e.width, e.height);
            }
          })
      } else if (this.layoutMode === 'detail') {
        Image(this.url)
          .width('100%')
          .height(this.isLong ? this.maxHeight : undefined)
          .constraintSize({ maxHeight: this.maxHeight })
          .objectFit(this.isLong ? ImageFit.Cover : ImageFit.Contain)
          .backgroundColor('#F0F0F0')
          .onComplete((e) => {
            if (e && e.width > 0 && e.height > 0) {
              this.isLong = ImageLayoutUtil.isLongAspect(e.width, e.height);
            }
          })
      } else {
        // list
        Image(this.url)
          .width('100%')
          .height(this.isLong ? this.maxHeight : undefined)
          .constraintSize({ maxHeight: this.maxHeight })
          .objectFit(this.isLong ? ImageFit.Cover : ImageFit.Contain)
          .borderRadius(6)
          .backgroundColor('#F0F0F0')
          .blur(this.maskNsfw ? 24 : 0)
          .onComplete((e) => {
            if (e && e.width > 0 && e.height > 0) {
              this.isLong = ImageLayoutUtil.isLongAspect(e.width, e.height);
            }
          })
      }

      if (this.maskNsfw) {
        Text('NSFW · 点击查看')
          .fontSize(12)
          .fontColor(Color.White)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .backgroundColor('#99000000')
          .borderRadius(4)
      }

      if (this.isLong && this.layoutMode === 'detail') {
        Text('查看长图')
          .fontSize(12)
          .fontColor(Color.White)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#99000000')
          .borderRadius(14)
          .position({ right: 10, bottom: 10 })
      } else if (this.isLong) {
        Text('长图')
          .fontSize(11)
          .fontColor(Color.White)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#99000000')
          .borderRadius(4)
          .position({ left: 6, bottom: 6 })
      }

      if (this.showCountBadge > 1) {
        Text(`${this.showCountBadge}`)
          .fontSize(11)
          .fontColor(Color.White)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#99000000')
          .borderRadius(4)
          .position({ right: 6, bottom: 6 })
      }
    }
    .width('100%')
    .clip(true)
    .borderRadius(this.layoutMode === 'list' || this.layoutMode === 'detail' ? 6 : 0)
    .onClick(() => {
      this.open();
    })
  }
}
