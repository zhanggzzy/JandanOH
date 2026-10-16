import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { ZoomableImage } from '../../components/ZoomableImage';
import { ImageViewerCache } from '../../services/ImageViewerCache';
import { ImageViewerNav } from '../../services/ImageViewerNav';
import { STORAGE_STATUS_BAR_PX } from '../../services/AppPreferences';

interface ImageViewerParams {
  urls?: string[];
  index?: number;
  thumbX?: number;
  thumbY?: number;
  thumbW?: number;
  thumbH?: number;
  hasThumb?: boolean;
  heroUrl?: string;
}

/**
 * 多图沉浸式查看器 0.4.1：
 * - 顶栏仅 index/total（多图右上、避让状态栏，常显）；无关闭钮；单击不再显隐 chrome
 * - 缩放转场：sharedTransition + 无侧滑 pageTransition；有缩略图几何时用 overlay 从 thumb 放大/缩回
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
  /** 几何转场中的 hero 帧 */
  @State private heroX: number = 0;
  @State private heroY: number = 0;
  @State private heroW: number = 0;
  @State private heroH: number = 0;
  @State private bgOpacity: number = 0;
  @State private contentOpacity: number = 0;
  @State private showHeroOverlay: boolean = false;
  @State private dismissing: boolean = false;
  @State private screenW: number = 360;
  @State private screenH: number = 780;
  private swiperController: SwiperController = new SwiperController();
  private enterDone: boolean = false;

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
    // 禁用默认右侧抽屉侧滑；缩放由 sharedTransition + hero overlay 负责
    PageTransitionEnter({ duration: 0 })
    PageTransitionExit({ duration: 0 })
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


  private beginEnterTransition(): void {
    if (this.hasThumb && this.thumbW > 1 && this.thumbH > 1) {
      this.heroX = this.thumbX;
      this.heroY = this.thumbY;
      this.heroW = this.thumbW;
      this.heroH = this.thumbH;
      this.showHeroOverlay = true;
      this.bgOpacity = 0;
      this.contentOpacity = 0;
      setTimeout(() => {
        // 用当前测得的全屏尺寸作为终点（onAreaChange 可能已更新 screenW/H）
        this.getUIContext().animateTo({
          duration: ImageViewerNav.TRANSITION_MS,
          curve: Curve.EaseInOut
        }, () => {
          this.heroX = 0;
          this.heroY = 0;
          this.heroW = this.screenW;
          this.heroH = this.screenH;
          this.bgOpacity = 1;
        });
        setTimeout(() => {
          this.contentOpacity = 1;
          this.showHeroOverlay = false;
          this.enterDone = true;
        }, ImageViewerNav.TRANSITION_MS);
      }, 32);
    } else {
      this.bgOpacity = 1;
      this.contentOpacity = 1;
      this.showHeroOverlay = false;
      this.enterDone = true;
    }
  }

  private close(): void {
    if (this.dismissing) {
      return;
    }
    this.dismissing = true;
    if (this.hasThumb && this.thumbW > 1 && this.thumbH > 1) {
      // 反转：内容隐去，hero 从全屏缩回缩略图位置，再 pop
      this.contentOpacity = 0;
      this.showHeroOverlay = true;
      this.heroX = 0;
      this.heroY = 0;
      this.heroW = this.screenW;
      this.heroH = this.screenH;
      setTimeout(() => {
        this.getUIContext().animateTo({
          duration: ImageViewerNav.TRANSITION_MS - 40,
          curve: Curve.EaseInOut
        }, () => {
          this.heroX = this.thumbX;
          this.heroY = this.thumbY;
          this.heroW = this.thumbW;
          this.heroH = this.thumbH;
          this.bgOpacity = 0;
        });
        setTimeout(() => {
          router.back();
        }, ImageViewerNav.TRANSITION_MS - 20);
      }, 16);
    } else {
      router.back();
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
      // 背景（几何转场时单独淡入）
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#000000')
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
              shareHero: i === this.index && !this.showHeroOverlay,
              onToggleChrome: () => {
                // 0.4.1：指标常显，单击不再切换 chrome
              },
              onDismiss: () => {
                this.close();
              },
              onZoomChange: (zoomed: boolean) => {
                this.swiperLocked = zoomed;
              },
              onRequestAdjacent: (dir: number) => {
                this.goAdjacent(dir);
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

      // 几何 hero overlay：从缩略图 bounds 放大到全屏 / 关闭时缩回
      if (this.showHeroOverlay && this.heroUrl.length > 0) {
        Image(this.heroUrl)
          .objectFit(ImageFit.Cover)
          .width(this.heroW)
          .height(this.heroH)
          .position({ x: this.heroX, y: this.heroY })
          .borderRadius(this.contentOpacity < 0.5 && this.heroW < this.screenW * 0.9 ? 6 : 0)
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
    .backgroundColor(Color.Transparent)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_o: Area, n: Area) => {
      const w = Number(n.width);
      const h = Number(n.height);
      if (!Number.isNaN(w) && !Number.isNaN(h) && w > 0 && h > 0) {
        this.screenW = w;
        this.screenH = h;
        // 进入动画尚未开始时校正全屏目标尺寸
        if (!this.enterDone && this.showHeroOverlay && this.heroW > this.thumbW + 1) {
          this.heroW = w;
          this.heroH = h;
        }
      }
    })
  }
}
