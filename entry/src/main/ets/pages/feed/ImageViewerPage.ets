import router from '@ohos.router';
import { ImageLayoutUtil } from '../../utils/ImageLayoutUtil';

interface ImageViewerParams {
  urls?: string[];
  index?: number;
}

/**
 * 单张可缩放图片：捏合 / 双击 / 长图纵向平移 / 顶部下滑关闭
 */
@Component
struct ZoomableImage {
  @Prop url: string = '';
  @Prop isActive: boolean = true;
  onToggleChrome?: () => void;
  onDismiss?: () => void;
  onZoomChange?: (zoomed: boolean) => void;

  @State private scaleValue: number = 1;
  @State private offsetX: number = 0;
  @State private offsetY: number = 0;
  @State private dismissY: number = 0;
  @State private opacityValue: number = 1;
  @State private imgW: number = 0;
  @State private imgH: number = 0;
  @State private viewW: number = 0;
  @State private viewH: number = 0;
  /** 长图：宽度铺满，高度可超出视口，纵向平移浏览 */
  @State private fitWidth: boolean = false;

  private pinchStartScale: number = 1;
  private panStartX: number = 0;
  private panStartY: number = 0;
  private offsetAtPanStartX: number = 0;
  private offsetAtPanStartY: number = 0;
  private dismissDragging: boolean = false;
  private readonly MIN_SCALE: number = 1;
  private readonly MAX_SCALE: number = 5;
  private readonly DOUBLE_SCALE: number = 2.5;
  private readonly DISMISS_THRESHOLD: number = 120;

  aboutToUpdate(): void {
    if (!this.isActive && (this.scaleValue !== 1 || this.dismissY !== 0)) {
      this.resetTransform();
    }
  }

  private resetTransform(): void {
    this.scaleValue = 1;
    this.offsetX = 0;
    this.offsetY = this.fitWidth ? this.topOffset() : 0;
    this.dismissY = 0;
    this.opacityValue = 1;
    this.dismissDragging = false;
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

  /** scale=1 时内容宽度 */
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

  /** scale=1 时内容高度 */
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

  private topOffset(): number {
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

  private notifyZoom(): void {
    if (this.onZoomChange) {
      this.onZoomChange(this.scaleValue > 1.01);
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
      this.offsetY = this.topOffset();
    }
  }

  private toggleDoubleTap(): void {
    if (this.scaleValue > 1.05) {
      this.scaleValue = 1;
      this.offsetX = 0;
      this.offsetY = this.fitWidth ? this.topOffset() : 0;
    } else {
      this.scaleValue = this.DOUBLE_SCALE;
      this.clampOffset();
    }
    this.notifyZoom();
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.fitWidth && this.imgW > 0) {
        Image(this.url)
          .width('100%')
          .aspectRatio(this.imageAspect())
          .objectFit(ImageFit.Fill)
          .alt('图片加载中')
          .opacity(this.opacityValue)
          .scale({ x: this.scaleValue, y: this.scaleValue, centerX: '50%', centerY: '50%' })
          .translate({ x: this.offsetX, y: this.offsetY + this.dismissY })
          .onComplete((e) => {
            if (e && e.width > 0 && e.height > 0) {
              this.imgW = e.width;
              this.imgH = e.height;
              this.applyImageMetrics();
            }
          })
      } else {
        Image(this.url)
          .objectFit(ImageFit.Contain)
          .width('100%')
          .height('100%')
          .alt('图片加载中')
          .opacity(this.opacityValue)
          .scale({ x: this.scaleValue, y: this.scaleValue, centerX: '50%', centerY: '50%' })
          .translate({ x: this.offsetX, y: this.offsetY + this.dismissY })
          .onComplete((e) => {
            if (e && e.width > 0 && e.height > 0) {
              this.imgW = e.width;
              this.imgH = e.height;
              this.applyImageMetrics();
            }
          })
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
              this.offsetY = this.fitWidth ? this.topOffset() : 0;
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
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: 4 })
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
            const canPanContent = this.scaleValue > 1.01 || this.fitWidth;
            const atTop = this.atTopEdge();
            const mostlyDown = dy > 8 && Math.abs(dy) > Math.abs(dx) * 1.2;

            if (!this.dismissDragging && this.scaleValue <= 1.01 && mostlyDown && atTop) {
              this.dismissDragging = true;
            }

            if (this.dismissDragging) {
              const pull = Math.max(0, dy);
              this.dismissY = pull;
              this.opacityValue = Math.max(0.35, 1 - pull / 400);
              return;
            }

            if (canPanContent) {
              this.offsetX = this.offsetAtPanStartX + dx;
              this.offsetY = this.offsetAtPanStartY + dy;
              this.clampOffset();
            }
          })
          .onActionEnd(() => {
            if (this.dismissDragging) {
              if (this.dismissY >= this.DISMISS_THRESHOLD) {
                if (this.onDismiss) {
                  this.onDismiss();
                } else {
                  router.back();
                }
              } else {
                this.dismissY = 0;
                this.opacityValue = 1;
              }
              this.dismissDragging = false;
              return;
            }
            this.clampOffset();
          })
      )
    )
  }
}

@Entry
@Component
struct ImageViewerPage {
  @State urls: string[] = [];
  @State index: number = 0;
  @State showChrome: boolean = true;
  @State swiperLocked: boolean = false;
  private chromeTimerId: number = -1;

  aboutToAppear(): void {
    const params = router.getParams() as ImageViewerParams;
    if (params) {
      this.urls = params.urls ?? [];
      this.index = params.index ?? 0;
      if (this.index < 0) {
        this.index = 0;
      }
      if (this.index >= this.urls.length) {
        this.index = Math.max(0, this.urls.length - 1);
      }
    }
    this.bumpChromeTimer();
  }

  aboutToDisappear(): void {
    this.clearChromeTimer();
  }

  private clearChromeTimer(): void {
    if (this.chromeTimerId >= 0) {
      clearTimeout(this.chromeTimerId);
      this.chromeTimerId = -1;
    }
  }

  private bumpChromeTimer(): void {
    this.clearChromeTimer();
    if (!this.showChrome) {
      return;
    }
    this.chromeTimerId = setTimeout(() => {
      this.showChrome = false;
      this.chromeTimerId = -1;
    }, 2000);
  }

  private toggleChrome(): void {
    this.showChrome = !this.showChrome;
    if (this.showChrome) {
      this.bumpChromeTimer();
    } else {
      this.clearChromeTimer();
    }
  }

  private close(): void {
    router.back();
  }

  build() {
    Stack() {
      if (this.urls.length === 0) {
        Text('无图片')
          .fontColor(Color.White)
      } else {
        Swiper() {
          ForEach(this.urls, (url: string, i: number) => {
            ZoomableImage({
              url: url,
              isActive: i === this.index,
              onToggleChrome: () => {
                this.toggleChrome();
              },
              onDismiss: () => {
                this.close();
              },
              onZoomChange: (zoomed: boolean) => {
                this.swiperLocked = zoomed;
              }
            })
          }, (url: string, i: number) => `img-${i}-${url}`)
        }
        .index(this.index)
        .loop(false)
        .indicator(false)
        .disableSwipe(this.swiperLocked)
        .onChange((i: number) => {
          this.index = i;
          this.swiperLocked = false;
          this.showChrome = true;
          this.bumpChromeTimer();
        })
        .width('100%')
        .height('100%')
      }

      Row() {
        Text('关闭')
          .fontSize(16)
          .fontColor(Color.White)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor('#66000000')
          .borderRadius(20)
          .onClick(() => this.close())
        Blank()
        if (this.urls.length > 0) {
          Text(`${this.index + 1} / ${this.urls.length}`)
            .fontSize(14)
            .fontColor(Color.White)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor('#66000000')
            .borderRadius(16)
        }
      }
      .width('100%')
      .padding({ top: 12, left: 12, right: 12 })
      .opacity(this.showChrome ? 1 : 0)
      .animation({ duration: 220, curve: Curve.EaseInOut })
      .hitTestBehavior(this.showChrome ? HitTestMode.Default : HitTestMode.None)
      .align(Alignment.TopStart)

      if (this.urls.length > 1) {
        Row({ space: 6 }) {
          ForEach(this.urls, (_u: string, i: number) => {
            Column()
              .width(this.index === i ? 8 : 6)
              .height(this.index === i ? 8 : 6)
              .borderRadius(4)
              .backgroundColor(this.index === i ? Color.White : '#66FFFFFF')
          }, (_u: string, i: number) => `dot-${i}`)
        }
        .padding({ bottom: 28 })
        .opacity(this.showChrome ? 0.95 : 0)
        .animation({ duration: 220, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.None)
        .align(Alignment.Bottom)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
