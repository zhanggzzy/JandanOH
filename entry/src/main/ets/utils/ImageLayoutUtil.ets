/**
 * 长图判定与列表 / 查看器布局辅助
 * 高宽比 ≥ LONG_ASPECT（默认 2.0）视为长图：列表裁切 +「长图」角标；
 * 查看器宽度铺满、顶对齐。
 */

/** 视口内最终展示矩形（vp，相对查看器全屏 Stack 左上） */
export interface ImageRectVp {
  x: number;
  y: number;
  w: number;
  h: number;
}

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

  /** 与 ZoomableImage 一致：长图或宽铺满后超出视口 → 宽铺满顶对齐 */
  static useFitWidth(imgW: number, imgH: number, viewW: number, viewH: number): boolean {
    return ImageLayoutUtil.isLongAspect(imgW, imgH)
      || ImageLayoutUtil.needsFitWidthPan(imgW, imgH, viewW, viewH);
  }

  /**
   * 打开后 Image 最终展示矩形（相对全屏查看器）：
   * - 普通图：contain 居中
   * - 长图 / 需宽铺满：宽=viewW，高=contentH（可超出视口），顶对齐 x=0,y=0
   * 无有效尺寸时回退为整屏。
   */
  static computeFinalRect(imgW: number, imgH: number, viewW: number, viewH: number): ImageRectVp {
    if (viewW <= 0 || viewH <= 0) {
      return { x: 0, y: 0, w: 0, h: 0 };
    }
    if (imgW <= 0 || imgH <= 0) {
      return { x: 0, y: 0, w: viewW, h: viewH };
    }
    if (ImageLayoutUtil.useFitWidth(imgW, imgH, viewW, viewH)) {
      const contentH = viewW * (imgH / imgW);
      return { x: 0, y: 0, w: viewW, h: contentH };
    }
    const scale = Math.min(viewW / imgW, viewH / imgH);
    const w = imgW * scale;
    const h = imgH * scale;
    return {
      x: (viewW - w) / 2,
      y: (viewH - h) / 2,
      w: w,
      h: h
    };
  }
}
