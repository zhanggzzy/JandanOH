import { image } from '@kit.ImageKit';
import { ImageLayoutUtil } from '../utils/ImageLayoutUtil';
import { ImageViewerCache } from '../services/ImageViewerCache';
import { ImageViewerNav } from '../services/ImageViewerNav';

/** loading | ready | error */
type ZoomLoadState = 'loading' | 'ready' | 'error';

/**
 * 自定义可缩放大图（无 @ohos/photoview）：
 * 捏合 1–5×（绕中心）；双击 1↔2.5×（长图：宽铺满 ↔ 顶对齐细节）；
 * 放大/长图可平移（边缘阻尼）；scale≈1 下滑关闭（阈值 120vp，跟随+淡出）；
 * 单击回调（父页可忽略）；放大时先平移，过边缘后请求翻页。
 * scale≈1 时 Pan 仅纵向，横向交给外层 Swiper；可选 sharedTransition hero。
 */
@Component
export struct ZoomableImage {
  @Prop url: string = '';
  @Prop isActive: boolean = true;
  /** 父页切换 index 时递增，强制复位变换 */
  @Prop resetEpoch: number = 0;
  /** 当前页作为 sharedTransition 目标（与缩略图 Exchange） */
  @Prop shareHero: boolean = false;
  onToggleChrome?: () => void;
  onDismiss?: () => void;
  onZoomChange?: (zoomed: boolean) => void;
  /** -1 上一张 / +1 下一张（放大过边缘） */
  onRequestAdjacent?: (dir: number) => void;

  @State private scaleValue: number = 1;
  @State private offsetX: number = 0;
  @State private offsetY: number = 0;
  @State private dismissY: number = 0;
  @State private opacityValue: number = 1;
  @State private imgW: number = 0;
  @State private imgH: number = 0;
  @State private viewW: number = 0;
  @State private viewH: number = 0;
  /** 长图：宽度铺满，顶对齐，纵向平移 */
  @State private fitWidth: boolean = false;
  @State private loadState: ZoomLoadState = 'loading';
  @State private reloadKey: number = 0;
  @State private showImage: boolean = true;
  @State private cachedPm: image.PixelMap | undefined = undefined;
  /** scale≈1 仅纵向，放大后全向 —— 避免抢走 Swiper 横向 */
  @State private panDir: PanDirection = PanDirection.Vertical;

  private pinchStartScale: number = 1;
  private panStartX: number = 0;
  private panStartY: number = 0;
  private offsetAtPanStartX: number = 0;
  private offsetAtPanStartY: number = 0;
  private dismissDragging: boolean = false;
  private lastResetEpoch: number = -1;
  private readonly MIN_SCALE: number = 1;
  private readonly MAX_SCALE: number = 5;
  private readonly DOUBLE_SCALE: number = 2.5;
  private readonly DISMISS_THRESHOLD: number = 120;
  private readonly EDGE_PAGE_THRESHOLD: number = 56;
  private readonly DAMP_FACTOR: number = 80;

  aboutToAppear(): void {
    this.bindCache();
    this.lastResetEpoch = this.resetEpoch;
  }

  aboutToUpdate(): void {
    if (this.resetEpoch !== this.lastResetEpoch) {
      this.lastResetEpoch = this.resetEpoch;
      this.resetTransform();
    }
    if (!this.isActive && (this.scaleValue !== 1 || this.dismissY !== 0)) {
      this.resetTransform();
    }
    this.bindCache();
  }

  private bindCache(): void {
    const pm = ImageViewerCache.peek(this.url);
    if (pm !== null) {
      if (this.cachedPm !== pm) {
        this.cachedPm = pm;
      }
      if (this.loadState === 'loading') {
        this.loadState = 'ready';
      }
    }
  }

  private resetTransform(): void {
    this.scaleValue = 1;
    this.offsetX = 0;
    this.offsetY = this.fitWidth ? this.topAlignedOffset() : 0;
    this.dismissY = 0;
    this.opacityValue = 1;
    this.dismissDragging = false;
    this.panDir = PanDirection.Vertical;
    if (this.onZoomChange) {
      this.onZoomChange(false);
    }
  }

  private imageAspect(): number {
    if (this.imgW <= 0 || this.imgH <= 0) {
      return 1;
    }
    return this.imgW / this.imgH;
  }

  private baseW(): number {
    if (this.imgW <= 0 || this.imgH <= 0 || this.viewW <= 0 || this.viewH <= 0) {
      return this.viewW;
    }
    if (this.fitWidth) {
      return this.viewW;
    }
    const s = Math.min(this.viewW / this.imgW, this.viewH / this.imgH);
    return this.imgW * s;
  }

  private baseH(): number {
    if (this.imgW <= 0 || this.imgH <= 0 || this.viewW <= 0 || this.viewH <= 0) {
      return this.viewH;
    }
    if (this.fitWidth) {
      return this.viewW * (this.imgH / this.imgW);
    }
    const s = Math.min(this.viewW / this.imgW, this.viewH / this.imgH);
    return this.imgH * s;
  }

  /** 顶对齐时的 offsetY（内容顶部贴视口顶） */
  private topAlignedOffset(): number {
    const dispH = this.baseH() * this.scaleValue;
    if (dispH <= this.viewH) {
      return 0;
    }
    return (dispH - this.viewH) / 2;
  }

  private maxPanX(): number {
    const dispW = this.baseW() * this.scaleValue;
    return Math.max(0, (dispW - this.viewW) / 2);
  }

  private maxPanY(): number {
    const dispH = this.baseH() * this.scaleValue;
    return Math.max(0, (dispH - this.viewH) / 2);
  }

  private dampAxis(value: number, max: number): number {
    if (max <= 0) {
      const over = Math.abs(value);
      const damped = over / (1 + over / this.DAMP_FACTOR);
      return value >= 0 ? damped : -damped;
    }
    if (value >= -max && value <= max) {
      return value;
    }
    const sign = value > 0 ? 1 : -1;
    const over = Math.abs(value) - max;
    const damped = over / (1 + over / this.DAMP_FACTOR);
    return sign * (max + damped);
  }

  private clampOffset(): void {
    const mx = this.maxPanX();
    const my = this.maxPanY();
    this.offsetX = Math.min(mx, Math.max(-mx, this.offsetX));
    this.offsetY = Math.min(my, Math.max(-my, this.offsetY));
  }

  private atTopEdge(): boolean {
    const my = this.maxPanY();
    if (my <= 0) {
      return true;
    }
    return this.offsetY >= my - 2;
  }

  private atLeftEdge(): boolean {
    const mx = this.maxPanX();
    if (mx <= 0) {
      return true;
    }
    return this.offsetX >= mx - 2;
  }

  private atRightEdge(): boolean {
    const mx = this.maxPanX();
    if (mx <= 0) {
      return true;
    }
    return this.offsetX <= -mx + 2;
  }

  private notifyZoom(): void {
    const zoomed = this.scaleValue > 1.01;
    this.panDir = zoomed ? PanDirection.All : PanDirection.Vertical;
    if (this.onZoomChange) {
      this.onZoomChange(zoomed);
    }
  }

  private applyImageMetrics(): void {
    if (this.imgW <= 0 || this.imgH <= 0 || this.viewW <= 0 || this.viewH <= 0) {
      return;
    }
    const long = ImageLayoutUtil.isLongAspect(this.imgW, this.imgH)
      || ImageLayoutUtil.needsFitWidthPan(this.imgW, this.imgH, this.viewW, this.viewH);
    this.fitWidth = long;
    if (this.fitWidth && this.scaleValue <= 1.01) {
      this.offsetX = 0;
      this.offsetY = this.topAlignedOffset();
    } else if (!this.fitWidth && this.scaleValue <= 1.01) {
      this.offsetX = 0;
      this.offsetY = 0;
    }
  }

  private onImageComplete(width: number, height: number): void {
    if (width > 0 && height > 0) {
      this.imgW = width;
      this.imgH = height;
      this.loadState = 'ready';
      this.applyImageMetrics();
    }
  }

  private onImageError(): void {
    if (this.cachedPm !== undefined) {
      this.loadState = 'ready';
      return;
    }
    this.loadState = 'error';
  }

  private retryLoad(): void {
    this.loadState = 'loading';
    this.reloadKey = this.reloadKey + 1;
    this.cachedPm = undefined;
    this.showImage = false;
    setTimeout(() => {
      this.showImage = true;
    }, 16);
    ImageViewerCache.prefetch(this.url).then((pm: image.PixelMap | null) => {
      if (pm !== null) {
        this.cachedPm = pm;
        this.loadState = 'ready';
      }
    }).catch(() => {});
  }

  /** 双击：普通图 1↔2.5；长图 宽铺满(1) ↔ 顶对齐细节(2.5) */
  private toggleDoubleTap(): void {
    if (this.scaleValue > 1.05) {
      this.scaleValue = 1;
      this.offsetX = 0;
      this.offsetY = this.fitWidth ? this.topAlignedOffset() : 0;
    } else {
      this.scaleValue = this.DOUBLE_SCALE;
      this.offsetX = 0;
      if (this.fitWidth) {
        this.offsetY = this.topAlignedOffset();
      } else {
        this.clampOffset();
      }
    }
    this.notifyZoom();
  }

  private handlePanUpdate(dx: number, dy: number): void {
    const zoomed = this.scaleValue > 1.01;
    const mostlyDown = dy > 8 && Math.abs(dy) > Math.abs(dx) * 1.2;

    if (!this.dismissDragging && !zoomed && mostlyDown && this.atTopEdge()) {
      this.dismissDragging = true;
    }

    if (this.dismissDragging) {
      const pull = Math.max(0, dy);
      this.dismissY = pull;
      this.opacityValue = Math.max(0.35, 1 - pull / 400);
      return;
    }

    if (zoomed) {
      this.offsetX = this.dampAxis(this.offsetAtPanStartX + dx, this.maxPanX());
      this.offsetY = this.dampAxis(this.offsetAtPanStartY + dy, this.maxPanY());
      return;
    }

    // scale≈1 长图：仅纵向平移
    if (this.fitWidth) {
      this.offsetX = 0;
      this.offsetY = this.dampAxis(this.offsetAtPanStartY + dy, this.maxPanY());
    }
  }

  private handlePanEnd(dx: number): void {
    if (this.dismissDragging) {
      if (this.dismissY >= this.DISMISS_THRESHOLD) {
        if (this.onDismiss) {
          this.onDismiss();
        }
      } else {
        this.dismissY = 0;
        this.opacityValue = 1;
      }
      this.dismissDragging = false;
      return;
    }

    if (this.scaleValue > 1.01 && this.onRequestAdjacent) {
      if (this.atLeftEdge() && dx > this.EDGE_PAGE_THRESHOLD) {
        this.onRequestAdjacent(-1);
        return;
      }
      if (this.atRightEdge() && dx < -this.EDGE_PAGE_THRESHOLD) {
        this.onRequestAdjacent(1);
        return;
      }
    }
    this.clampOffset();
  }


  private shareOpts(): sharedTransitionOptions {
    return {
      duration: ImageViewerNav.TRANSITION_MS,
      curve: Curve.EaseInOut,
      type: SharedTransitionEffectType.Exchange
    };
  }

  private shareId(): string {
    return this.shareHero ? ImageViewerNav.SHARE_ID : '';
  }

  @Builder
  private imageLayer() {
    if (!this.showImage) {
      // remount placeholder after retry
    } else if (this.cachedPm !== undefined) {
      if (this.fitWidth && this.imgW > 0) {
        Image(this.cachedPm)
          .width('100%')
          .aspectRatio(this.imageAspect())
          .objectFit(ImageFit.Fill)
          .opacity(this.opacityValue)
          .scale({ x: this.scaleValue, y: this.scaleValue, centerX: '50%', centerY: '50%' })
          .translate({ x: this.offsetX, y: this.offsetY + this.dismissY })
        .sharedTransition(this.shareId(), this.shareOpts())
          .onComplete((e) => {
            if (e) {
              this.onImageComplete(e.width, e.height);
            }
          })
      } else {
        Image(this.cachedPm)
          .objectFit(ImageFit.Contain)
          .width('100%')
          .height('100%')
          .opacity(this.opacityValue)
          .scale({ x: this.scaleValue, y: this.scaleValue, centerX: '50%', centerY: '50%' })
          .translate({ x: this.offsetX, y: this.offsetY + this.dismissY })
        .sharedTransition(this.shareId(), this.shareOpts())
          .onComplete((e) => {
            if (e) {
              this.onImageComplete(e.width, e.height);
            }
          })
      }
    } else if (this.fitWidth && this.imgW > 0) {
      Image(this.url)
        .width('100%')
        .aspectRatio(this.imageAspect())
        .objectFit(ImageFit.Fill)
        .opacity(this.opacityValue)
        .scale({ x: this.scaleValue, y: this.scaleValue, centerX: '50%', centerY: '50%' })
        .translate({ x: this.offsetX, y: this.offsetY + this.dismissY })
        .sharedTransition(this.shareId(), this.shareOpts())
        .onComplete((e) => {
          if (e) {
            this.onImageComplete(e.width, e.height);
          }
        })
        .onError(() => {
          this.onImageError();
        })
    } else {
      Image(this.url)
        .objectFit(ImageFit.Contain)
        .width('100%')
        .height('100%')
        .opacity(this.opacityValue)
        .scale({ x: this.scaleValue, y: this.scaleValue, centerX: '50%', centerY: '50%' })
        .translate({ x: this.offsetX, y: this.offsetY + this.dismissY })
        .sharedTransition(this.shareId(), this.shareOpts())
        .onComplete((e) => {
          if (e) {
            this.onImageComplete(e.width, e.height);
          }
        })
        .onError(() => {
          this.onImageError();
        })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.imageLayer()

      if (this.loadState === 'loading') {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(Color.White)
          Text('加载中…')
            .fontSize(13)
            .fontColor('#CCFFFFFF')
            .margin({ top: 10 })
        }
        .hitTestBehavior(HitTestMode.None)
      }

      if (this.loadState === 'error') {
        Column({ space: 14 }) {
          Text('图片加载失败')
            .fontSize(15)
            .fontColor(Color.White)
          Button('重试')
            .backgroundColor('#99FFFFFF')
            .fontColor('#222222')
            .height(36)
            .padding({ left: 22, right: 22 })
            .onClick(() => {
              this.retryLoad();
            })
        }
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width);
      const h = Number(n.height);
      if (!Number.isNaN(w) && !Number.isNaN(h) && w > 0 && h > 0) {
        this.viewW = w;
        this.viewH = h;
        this.applyImageMetrics();
      }
    })
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        PinchGesture({ fingers: 2 })
          .onActionStart(() => {
            this.pinchStartScale = this.scaleValue;
            this.dismissDragging = false;
          })
          .onActionUpdate((event: GestureEvent) => {
            let next = this.pinchStartScale * event.scale;
            if (next < this.MIN_SCALE) {
              next = this.MIN_SCALE;
            }
            if (next > this.MAX_SCALE) {
              next = this.MAX_SCALE;
            }
            this.scaleValue = next;
            this.clampOffset();
            this.notifyZoom();
          })
          .onActionEnd(() => {
            if (this.scaleValue < 1.02) {
              this.scaleValue = 1;
              this.offsetX = 0;
              this.offsetY = this.fitWidth ? this.topAlignedOffset() : 0;
            }
            this.clampOffset();
            this.notifyZoom();
          }),
        TapGesture({ count: 2 })
          .onAction(() => {
            this.toggleDoubleTap();
          }),
        TapGesture({ count: 1 })
          .onAction(() => {
            if (this.onToggleChrome) {
              this.onToggleChrome();
            }
          }),
        PanGesture({ fingers: 1, direction: this.panDir, distance: 4 })
          .onActionStart((event: GestureEvent) => {
            this.panStartX = event.offsetX;
            this.panStartY = event.offsetY;
            this.offsetAtPanStartX = this.offsetX;
            this.offsetAtPanStartY = this.offsetY;
            this.dismissDragging = false;
          })
          .onActionUpdate((event: GestureEvent) => {
            const dx = event.offsetX - this.panStartX;
            const dy = event.offsetY - this.panStartY;
            this.handlePanUpdate(dx, dy);
          })
          .onActionEnd((event: GestureEvent) => {
            const dx = event.offsetX - this.panStartX;
            this.handlePanEnd(dx);
          })
      )
    )
  }
}
