import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { ZoomableImage } from '../../components/ZoomableImage';
import { ImageViewerCache } from '../../services/ImageViewerCache';
import { STORAGE_STATUS_BAR_PX } from '../../services/AppPreferences';

interface ImageViewerParams {
  urls?: string[];
  index?: number;
}

/**
 * 多图沉浸式查看器 0.4.0：自定义 ZoomableImage（无 photoview / 无保存相册 / 无共享元素）
 * Swiper + cachedCount≥1；顶栏关闭 + index/total；状态栏浅色图标；安全区；预取 ±1
 */
@Entry
@Component
struct ImageViewerPage {
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;
  @State urls: string[] = [];
  @State index: number = 0;
  @State showChrome: boolean = true;
  @State swiperLocked: boolean = false;
  @State topInsetVp: number = 0;
  @State resetEpoch: number = 0;
  private chromeTimerId: number = -1;
  private swiperController: SwiperController = new SwiperController();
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
    if (this.urls.length === 0) {
      // 空列表：直接返回
      setTimeout(() => {
        router.back();
      }, 0);
      return;
    }
    this.syncTopInset();
    this.applyImmersiveChrome(true);
    this.prefetchAround();
    this.bumpChromeTimer();
  }

  aboutToUpdate(): void {
    this.syncTopInset();
  }

  aboutToDisappear(): void {
    this.clearChromeTimer();
    this.applyImmersiveChrome(false);
    ImageViewerCache.clearAll();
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
    }, 2500);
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
    this.showChrome = true;
    this.bumpChromeTimer();
  }

  build() {
    Stack() {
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
                this.toggleChrome();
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
          this.showChrome = true;
          this.bumpChromeTimer();
        })
        .width('100%')
        .height('100%')
      }

      // 顶栏 chrome：安全区下方；关闭 + index/total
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
      .padding({ top: this.topInsetVp + 8, left: 12, right: 12, bottom: 8 })
      .opacity(this.showChrome ? 1 : 0)
      .animation({ duration: 220, curve: Curve.EaseInOut })
      .hitTestBehavior(this.showChrome ? HitTestMode.Default : HitTestMode.None)
      .align(Alignment.TopStart)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
