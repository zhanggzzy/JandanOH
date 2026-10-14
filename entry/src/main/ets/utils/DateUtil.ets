/**
 * 简单相对时间 / 展示格式（输入多为 ISO 带 +08:00）
 */
export class DateUtil {
  static formatDisplay(iso: string): string {
    if (!iso || iso.length === 0) {
      return '';
    }
    // 已是可读本地串时截断秒以下
    const cleaned = iso.replace('T', ' ').replace(/\+08:00$/, '').replace(/Z$/, '');
    if (cleaned.length >= 16) {
      return cleaned.substring(0, 16);
    }
    return cleaned;
  }

  static relative(iso: string, nowMs: number = Date.now()): string {
    if (!iso) {
      return '';
    }
    const t = Date.parse(iso);
    if (Number.isNaN(t)) {
      return DateUtil.formatDisplay(iso);
    }
    const diff = Math.max(0, nowMs - t);
    const sec = Math.floor(diff / 1000);
    if (sec < 60) {
      return '刚刚';
    }
    const min = Math.floor(sec / 60);
    if (min < 60) {
      return `${min} 分钟前`;
    }
    const hour = Math.floor(min / 60);
    if (hour < 24) {
      return `${hour} 小时前`;
    }
    const day = Math.floor(hour / 24);
    if (day < 7) {
      return `${day} 天前`;
    }
    return DateUtil.formatDisplay(iso);
  }
}
