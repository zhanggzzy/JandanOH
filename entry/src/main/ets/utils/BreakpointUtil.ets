/**
 * 折叠屏 / 平板断点：按窗口宽度（vp）决定列表列数
 * <600 → 1 列（List）
 * 600–839 → 2 列 WaterFlow
 * ≥840 → 3 列 WaterFlow
 */
export class BreakpointUtil {
  static readonly WIDTH_SM: number = 600;
  static readonly WIDTH_MD: number = 840;

  /** 根据宽度（vp）返回列数 */
  static columnsOfWidth(widthVp: number): number {
    const w = widthVp > 0 ? widthVp : 0;
    if (w < BreakpointUtil.WIDTH_SM) {
      return 1;
    }
    if (w < BreakpointUtil.WIDTH_MD) {
      return 2;
    }
    return 3;
  }

  /** WaterFlow columnsTemplate */
  static columnsTemplate(cols: number): string {
    if (cols <= 1) {
      return '1fr';
    }
    if (cols === 2) {
      return '1fr 1fr';
    }
    return '1fr 1fr 1fr';
  }

  /** 是否使用瀑布流（多列） */
  static useWaterFlow(cols: number): boolean {
    return cols >= 2;
  }
}
