import router from '@ohos.router';

/** 缩略图窗口坐标（vp，相对窗口左上） */
export interface ThumbRectVp {
  x: number;
  y: number;
  w: number;
  h: number;
}

/**
 * 打开 ImageViewer：记录 hero 缩略图几何 / URL；自然尺寸可选（秒开动画不依赖）。
 */
export class ImageViewerNav {
  static readonly TRANSITION_MS: number = 360;

  /** 当前作为转场源的 FeedThumbImage 实例 uid；0 = 无 */
  static heroUid: number = 0;
  static thumbX: number = 0;
  static thumbY: number = 0;
  static thumbW: number = 0;
  static thumbH: number = 0;
  static hasThumb: boolean = false;
  static heroUrl: string = '';
  /** 自然像素尺寸；0 = 未知。秒开终点用 thumb 宽高比，此值仅供可选无缝校正 */
  static imgNatW: number = 0;
  static imgNatH: number = 0;

  private static nextUid: number = 1;

  static allocUid(): number {
    const id = ImageViewerNav.nextUid;
    ImageViewerNav.nextUid = ImageViewerNav.nextUid + 1;
    if (ImageViewerNav.nextUid > 2000000000) {
      ImageViewerNav.nextUid = 1;
    }
    return id;
  }

  static isHero(uid: number): boolean {
    return uid > 0 && ImageViewerNav.heroUid === uid;
  }

  static open(
    urls: string[],
    index: number,
    uid: number,
    rect?: ThumbRectVp,
    heroUrl?: string,
    imgNatW?: number,
    imgNatH?: number
  ): void {
    if (!urls || urls.length === 0) {
      return;
    }
    let i = index;
    if (i < 0) {
      i = 0;
    }
    if (i >= urls.length) {
      i = urls.length - 1;
    }
    ImageViewerNav.heroUid = uid;
    ImageViewerNav.heroUrl = (heroUrl && heroUrl.length > 0) ? heroUrl : (urls[i] ?? '');
    const nw = imgNatW ?? 0;
    const nh = imgNatH ?? 0;
    ImageViewerNav.imgNatW = (nw > 0 && nh > 0) ? nw : 0;
    ImageViewerNav.imgNatH = (nw > 0 && nh > 0) ? nh : 0;
    if (rect && rect.w > 1 && rect.h > 1) {
      ImageViewerNav.thumbX = rect.x;
      ImageViewerNav.thumbY = rect.y;
      ImageViewerNav.thumbW = rect.w;
      ImageViewerNav.thumbH = rect.h;
      ImageViewerNav.hasThumb = true;
    } else {
      ImageViewerNav.hasThumb = false;
      ImageViewerNav.thumbX = 0;
      ImageViewerNav.thumbY = 0;
      ImageViewerNav.thumbW = 0;
      ImageViewerNav.thumbH = 0;
    }
    router.pushUrl({
      url: 'pages/feed/ImageViewerPage',
      params: {
        urls: urls,
        index: i,
        thumbX: ImageViewerNav.thumbX,
        thumbY: ImageViewerNav.thumbY,
        thumbW: ImageViewerNav.thumbW,
        thumbH: ImageViewerNav.thumbH,
        hasThumb: ImageViewerNav.hasThumb,
        heroUrl: ImageViewerNav.heroUrl,
        imgNatW: ImageViewerNav.imgNatW,
        imgNatH: ImageViewerNav.imgNatH
      }
    }).catch(() => {});
  }

  /** 转场结束后清除 hero，避免其它缩略图误匹配 */
  static clearHero(): void {
    ImageViewerNav.heroUid = 0;
    ImageViewerNav.hasThumb = false;
    ImageViewerNav.heroUrl = '';
    ImageViewerNav.imgNatW = 0;
    ImageViewerNav.imgNatH = 0;
  }
}
