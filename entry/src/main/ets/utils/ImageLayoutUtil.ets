/**
 * 长图判定与列表展示辅助
 * 高宽比 ≥ LONG_ASPECT（默认 2.0）视为长图：列表裁切 +「长图」角标
 */
export class ImageLayoutUtil {
  /** 高 / 宽 ≥ 此值视为长图 */
  static readonly LONG_ASPECT: number = 2.0;
  /** 列表卡片图片最大高度 vp */
  static readonly LIST_MAX_HEIGHT: number = 360;
  /** 瀑布流封面最大高度 vp */
  static readonly MASONRY_MAX_HEIGHT: number = 240;
  /** 详情页图片最大高度 vp */
  static readonly DETAIL_MAX_HEIGHT: number = 420;

  static isLongAspect(width: number, height: number): boolean {
    if (width <= 0 || height <= 0) {
      return false;
    }
    return (height / width) >= ImageLayoutUtil.LONG_ASPECT;
  }

  /**
   * 在视口内按「宽度铺满」时内容高度是否超出视口（长图浏览模式）
   */
  static needsFitWidthPan(imgW: number, imgH: number, viewW: number, viewH: number): boolean {
    if (imgW <= 0 || imgH <= 0 || viewW <= 0 || viewH <= 0) {
      return false;
    }
    const fitH = viewW * (imgH / imgW);
    return fitH > viewH + 1;
  }
}
