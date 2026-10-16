import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { ZoomableImage } from '../../components/ZoomableImage';
import { ImageViewerCache } from '../../services/ImageViewerCache';
import { ImageViewerNav } from '../../services/ImageViewerNav';
import { STORAGE_STATUS_BAR_PX } from '../../services/AppPreferences';
import { ImageLayoutUtil, ImageRectVp } from '../../utils/ImageLayoutUtil';

interface ImageViewerParams {
  urls?: string[];
  index?: number;
  thumbX?: number;
  thumbY?: number;
  thumbW?: number;
  thumbH?: number;
  hasThumb?: boolean;
  heroUrl?: string;
  imgNatW?: number;
  imgNatH?: number;
}

/**
 * 多图沉浸式查看器 0.4.4：
 * - 顶栏仅 index/total（多图右上、避让状态栏，常显）；无关闭钮
 * - 打开：不透明黑底 scrim 在原页上淡入 + hero 矩形缩放到最终构图；关闭反向淡出黑底露出原页
 * - 源页与本页 pageTransition duration 0（无侧滑抽屉）；转场仅 scrim + rect-zoom
 * - 秒开：打开动画终点锁定缩略图宽高比，不等待全图 decode；比例接近时才可选平滑校正
 */
@Entry
@Component
struct ImageViewerPage {
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;
  @State urls: string[] = [];
  @State index: number = 0;
  @State swiperLocked: boolean = false;
  @State topInsetVp: number = 0;
  @State resetEpoch: number = 0;
  @State private heroUrl: string = '';
  @State private hasThumb: boolean = false;
  @State private thumbX: number = 0;
  @State private thumbY: number = 0;
  @State private thumbW: number = 0;
  @State private thumbH: number = 0;
  @State private imgNatW: number = 0;
  @State private imgNatH: number = 0;
  /** 几何转场中的 hero 帧 */
  @State private heroX: number = 0;
  @State private heroY: number = 0;
  @State private heroW: number = 0;
  @State private heroH: number = 0;
  @State private heroRadius: number = 6;
  @State private bgOpacity: number = 0;
  @State private contentOpacity: number = 0;
  @State private showHeroOverlay: boolean = false;
  @State private dismissing: boolean = false;
  @State private screenW: number = 360;
  @State private screenH: number = 780;
  private swiperController: SwiperController = new SwiperController();
  private enterDone: boolean = false;
  private enterStarted: boolean = false;
  private areaReady: boolean = false;
  private finalX: number = 0;
  private finalY: number = 0;
  private finalW: number = 0;
  private finalH: number = 0;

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
      this.hasThumb = params.hasThumb === true;
      this.thumbX = params.thumbX ?? 0;
      this.thumbY = params.thumbY ?? 0;
      this.thumbW = params.thumbW ?? 0;
      this.thumbH = params.thumbH ?? 0;
      this.imgNatW = params.imgNatW ?? 0;
      this.imgNatH = params.imgNatH ?? 0;
      this.heroUrl = (params.heroUrl && params.heroUrl.length > 0)
        ? params.heroUrl
        : (this.urls[this.index] ?? '');
    }
    if (this.urls.length === 0) {
      setTimeout(() => {
        router.back();
      }, 0);
      return;
    }
    this.syncTopInset();
    this.applyImmersiveChrome(true);
    this.prefetchAround();
    this.beginEnterTransition();
  }

  aboutToUpdate(): void {
    this.syncTopInset();
  }

  aboutToDisappear(): void {
    this.applyImmersiveChrome(false);
    ImageViewerCache.clearAll();
    setTimeout(() => {
      ImageViewerNav.clearHero();
    }, ImageViewerNav.TRANSITION_MS + 80);
  }

  pageTransition() {
    // 禁用默认侧滑/淡入淡出；原页亦 duration 0，由不透明黑底 scrim + hero 矩形缩放负责
    PageTransitionEnter({ type: RouteType.None, duration: 0 })
    PageTransitionExit({ type: RouteType.None, duration: 0 })
  }

  private syncTopInset(): void {
    try {
      const vp = this.getUIContext().px2vp(this.statusBarPx);
      this.topInsetVp = vp > 0 ? vp : 0;
    } catch (_e) {
      this.topInsetVp = 0;
    }
  }

  /** 进入：状态栏浅色图标；离开：恢复深色 */
  private applyImmersiveChrome(entering: boolean): void {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      window.getLastWindow(ctx).then((win: window.Window) => {
        try {
          win.setWindowSystemBarProperties({
            statusBarColor: '#00000000',
            navigationBarColor: '#00000000',
            statusBarContentColor: entering ? '#FFFFFF' : '#222222',
            navigationBarContentColor: entering ? '#FFFFFF' : '#222222'
          });
        } catch (_e) {
          // optional
        }
      }).catch(() => {});
    } catch (_e) {
      // optional
    }
  }

  private prefetchAround(): void {
    ImageViewerCache.prefetchAround(this.urls, this.index);
  }

  /**
   * 秒开：打开/关闭动画终点用缩略图宽高比，不等待全图 decode。
   * 无 thumb 时才回退自然尺寸。
   */
  private aspectSource(): [number, number] {
    if (this.thumbW > 1 && this.thumbH > 1) {
      return [this.thumbW, this.thumbH];
    }
    if (this.imgNatW > 0 && this.imgNatH > 0) {
      return [this.imgNatW, this.imgNatH];
    }
    return [0, 0];
  }

  private recomputeFinal(): ImageRectVp {
    const src = this.aspectSource();
    const rect = ImageLayoutUtil.computeFinalRect(src[0], src[1], this.screenW, this.screenH);
    this.finalX = rect.x;
    this.finalY = rect.y;
    this.finalW = rect.w;
    this.finalH = rect.h;
    return rect;
  }

  private applyHeroRect(r: ImageRectVp): void {
    this.heroX = r.x;
    this.heroY = r.y;
    this.heroW = r.w;
    this.heroH = r.h;
  }

  private beginEnterTransition(): void {
    // 始终从透明页 + 黑底 0 起步，避免路由瞬间露出白底；原页在下方保持静止
    this.bgOpacity = 0;
    this.contentOpacity = 0;
    if (this.hasThumb && this.thumbW > 1 && this.thumbH > 1) {
      this.applyHeroRect({
        x: this.thumbX,
        y: this.thumbY,
        w: this.thumbW,
        h: this.thumbH
      });
      this.heroRadius = 6;
      this.showHeroOverlay = true;
      // 等首帧 onAreaChange 拿到真实视口再开动画
      setTimeout(() => {
        this.runEnterAnimation();
      }, 32);
    } else {
      this.showHeroOverlay = false;
      setTimeout(() => {
        this.runEnterFadeOnly();
      }, 16);
    }
  }

  private runEnterAnimation(): void {
    if (this.enterStarted || this.dismissing) {
      return;
    }
    this.enterStarted = true;
    const dest = this.recomputeFinal();
    // 不透明黑底与 hero 矩形缩放同步：原页上淡入黑幕同时放大
    this.getUIContext().animateTo({
      duration: ImageViewerNav.TRANSITION_MS,
      curve: Curve.EaseInOut
    }, () => {
      this.applyHeroRect(dest);
      this.heroRadius = 0;
      this.bgOpacity = 1;
    });
    setTimeout(() => {
      this.finishEnterHandoff();
    }, ImageViewerNav.TRANSITION_MS);
  }

  /** 无缩略图几何：仅不透明黑底淡入，再交出内容 */
  private runEnterFadeOnly(): void {
    if (this.enterStarted || this.dismissing) {
      return;
    }
    this.enterStarted = true;
    this.getUIContext().animateTo({
      duration: ImageViewerNav.TRANSITION_MS,
      curve: Curve.EaseInOut
    }, () => {
      this.bgOpacity = 1;
    });
    setTimeout(() => {
      if (!this.dismissing) {
        this.contentOpacity = 1;
        this.enterDone = true;
      }
    }, ImageViewerNav.TRANSITION_MS);
  }

  /**
   * 结束帧已是最终构图：先让 ZoomableImage 以同矩形叠上（contentOpacity=1），
   * 再撤 hero。同 URL / 同矩形时视觉无跳。
   */
  private finishEnterHandoff(): void {
    if (this.dismissing) {
      return;
    }
    // 确保 hero 钉在最终矩形（防止 onAreaChange 竞态）
    this.recomputeFinal();
    this.applyHeroRect({
      x: this.finalX,
      y: this.finalY,
      w: this.finalW,
      h: this.finalH
    });
    this.heroRadius = 0;
    this.contentOpacity = 1;
    this.enterDone = true;
    // 短延迟后撤 overlay：此时两层同矩形，瞬时切换无跳帧
    setTimeout(() => {
      if (!this.dismissing) {
        this.showHeroOverlay = false;
      }
    }, 48);
  }

  /**
   * 全图自然尺寸到达：动画路径不依赖此回调。
   * 仅在进入已完成、hero 仍在、且与 thumb 宽高比接近（相对差 ≤3%）时平滑校正，否则跳过以免跳变。
   */
  private onHeroImageSize(width: number, height: number): void {
    if (width <= 0 || height <= 0) {
      return;
    }
    const prevW = this.imgNatW;
    const prevH = this.imgNatH;
    this.imgNatW = width;
    this.imgNatH = height;
    if (prevW === width && prevH === height) {
      return;
    }
    // 秒开：进入动画途中不改终点
    if (!this.enterDone || this.dismissing || !this.showHeroOverlay) {
      return;
    }
    if (this.thumbW <= 1 || this.thumbH <= 1) {
      return;
    }
    const thumbAspect = this.thumbW / this.thumbH;
    const natAspect = width / height;
    const denom = Math.max(thumbAspect, natAspect);
    if (denom <= 0 || Math.abs(thumbAspect - natAspect) / denom > 0.03) {
      return;
    }
    const next = ImageLayoutUtil.computeFinalRect(width, height, this.screenW, this.screenH);
    this.finalX = next.x;
    this.finalY = next.y;
    this.finalW = next.w;
    this.finalH = next.h;
    this.getUIContext().animateTo({
      duration: 180,
      curve: Curve.EaseOut
    }, () => {
      this.applyHeroRect(next);
      this.heroRadius = 0;
    });
  }

  private close(): void {
    if (this.dismissing) {
      return;
    }
    this.dismissing = true;
    if (this.hasThumb && this.thumbW > 1 && this.thumbH > 1) {
      this.recomputeFinal();
      this.contentOpacity = 0;
      this.showHeroOverlay = true;
      this.applyHeroRect({
        x: this.finalX,
        y: this.finalY,
        w: this.finalW,
        h: this.finalH
      });
      this.heroRadius = 0;
      setTimeout(() => {
        // 黑底淡出 + hero 缩回 thumb，露出下方静止原页
        this.getUIContext().animateTo({
          duration: ImageViewerNav.TRANSITION_MS - 40,
          curve: Curve.EaseInOut
        }, () => {
          this.applyHeroRect({
            x: this.thumbX,
            y: this.thumbY,
            w: this.thumbW,
            h: this.thumbH
          });
          this.heroRadius = 6;
          this.bgOpacity = 0;
        });
        setTimeout(() => {
          router.back();
        }, ImageViewerNav.TRANSITION_MS - 20);
      }, 16);
    } else {
      this.contentOpacity = 0;
      this.getUIContext().animateTo({
        duration: ImageViewerNav.TRANSITION_MS - 40,
        curve: Curve.EaseInOut
      }, () => {
        this.bgOpacity = 0;
      });
      setTimeout(() => {
        router.back();
      }, ImageViewerNav.TRANSITION_MS - 20);
    }
  }

  private goAdjacent(dir: number): void {
    const next = this.index + dir;
    if (next < 0 || next >= this.urls.length) {
      return;
    }
    this.index = next;
    this.swiperLocked = false;
    this.resetEpoch = this.resetEpoch + 1;
    this.swiperController.changeIndex(next, true);
    this.prefetchAround();
  }

  build() {
    Stack() {
      // 不透明黑底 scrim：opacity 0→1 盖住静止原页；关闭时 1→0 露出原页
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#FF000000')
        .opacity(this.bgOpacity)

      if (this.urls.length === 0) {
        Text('无图片')
          .fontColor(Color.White)
      } else {
        Swiper(this.swiperController) {
          ForEach(this.urls, (url: string, i: number) => {
            ZoomableImage({
              url: url,
              isActive: i === this.index,
              resetEpoch: this.resetEpoch,
              onToggleChrome: () => {
                // 0.4.1+：指标常显，单击不再切换 chrome
              },
              onDismiss: () => {
                this.close();
              },
              onZoomChange: (zoomed: boolean) => {
                this.swiperLocked = zoomed;
              },
              onRequestAdjacent: (dir: number) => {
                this.goAdjacent(dir);
              },
              onImageSize: (w: number, h: number) => {
                if (i === this.index) {
                  this.onHeroImageSize(w, h);
                }
              }
            })
          }, (url: string, i: number) => `iv-${i}-${url}`)
        }
        .index(this.index)
        .loop(false)
        .indicator(false)
        .cachedCount(1)
        .disableSwipe(this.swiperLocked)
        .onChange((i: number) => {
          this.index = i;
          this.swiperLocked = false;
          this.resetEpoch = this.resetEpoch + 1;
          this.prefetchAround();
        })
        .width('100%')
        .height('100%')
        .opacity(this.contentOpacity)
      }

      // 几何 hero：thumb 矩形 → 最终展示矩形（非全屏 Cover）
      if (this.showHeroOverlay && this.heroUrl.length > 0) {
        Image(this.heroUrl)
          .objectFit(ImageFit.Cover)
          .width(this.heroW)
          .height(this.heroH)
          .position({ x: this.heroX, y: this.heroY })
          .borderRadius(this.heroRadius)
          .hitTestBehavior(HitTestMode.None)
      }

      // 页码：仅多图；顶栏右侧；状态栏下方；常显（无需点按）
      if (this.urls.length > 1) {
        Text(`${this.index + 1} / ${this.urls.length}`)
          .fontSize(14)
          .fontColor(Color.White)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor('#66000000')
          .borderRadius(16)
          .position({
            right: 12,
            top: this.topInsetVp + 8
          })
          .opacity(this.contentOpacity)
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .backgroundColor(Color.Transparent)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width);
      const h = Number(n.height);
      if (!Number.isNaN(w) && !Number.isNaN(h) && w > 0 && h > 0) {
        const changed = Math.abs(w - this.screenW) > 0.5 || Math.abs(h - this.screenH) > 0.5;
        this.screenW = w;
        this.screenH = h;
        this.areaReady = true;
        if (changed && this.showHeroOverlay && this.enterStarted && !this.enterDone && !this.dismissing) {
          // 进入动画进行中：用最新视口校正终点（animateTo 已在飞时直接钉终值）
          const dest = this.recomputeFinal();
          this.applyHeroRect(dest);
        }
      }
    })
  }
}
