import { ImageLayoutUtil } from '../utils/ImageLayoutUtil';
import { ImageViewerNav, ThumbRectVp } from '../services/ImageViewerNav';

/**
 * 列表 / 瀑布流 / 详情缩略图：
 * maxHeight 裁切长图 +「长图」/「查看长图」角标 + NSFW
 * 点击 → ImageViewer（起点=屏幕 thumb bounds；终点宽高比=onComplete natW/natH；hero 可用全图 URL）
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
  private uid: number = ImageViewerNav.allocUid();
  private thumbX: number = 0;
  private thumbY: number = 0;
  private thumbW: number = 0;
  private thumbH: number = 0;
  /** onComplete 自然像素尺寸 */
  private natW: number = 0;
  private natH: number = 0;

  private currentRect(): ThumbRectVp | undefined {
    if (this.thumbW > 1 && this.thumbH > 1) {
      const r: ThumbRectVp = {
        x: this.thumbX,
        y: this.thumbY,
        w: this.thumbW,
        h: this.thumbH
      };
      return r;
    }
    return undefined;
  }

  private open(): void {
    if (this.fullUrls.length === 0) {
      return;
    }
    // hero 优先全图 URL（与终点自然宽高比一致）；无全图时回退列表 thumb URL
    let hero = this.fullUrls[this.imageIndex] ?? '';
    if (hero.length === 0) {
      hero = this.url;
    }
    ImageViewerNav.open(
      this.fullUrls,
      this.imageIndex,
      this.uid,
      this.currentRect(),
      hero,
      this.natW,
      this.natH
    );
  }

  private onThumbComplete(width: number, height: number): void {
    if (width > 0 && height > 0) {
      this.natW = width;
      this.natH = height;
      this.isLong = ImageLayoutUtil.isLongAspect(width, height);
    }
  }

  @Builder
  private thumbImage() {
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
          if (e) {
            this.onThumbComplete(e.width, e.height);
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
          if (e) {
            this.onThumbComplete(e.width, e.height);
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
          if (e) {
            this.onThumbComplete(e.width, e.height);
          }
        })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.thumbImage()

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
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width);
      const h = Number(n.height);
      const gx = Number(n.globalPosition.x);
      const gy = Number(n.globalPosition.y);
      if (!Number.isNaN(w) && !Number.isNaN(h) && w > 0 && h > 0) {
        this.thumbW = w;
        this.thumbH = h;
      }
      if (!Number.isNaN(gx) && !Number.isNaN(gy)) {
        this.thumbX = gx;
        this.thumbY = gy;
      }
    })
    .onClick(() => {
      this.open();
    })
  }
}
