import http from '@ohos.net.http';
import { image } from '@kit.ImageKit';
import { DEFAULT_UA, SITE_REFERER } from '../constants/Endpoints';

/**
 * 大图查看器解码缓存：预取 current±1，复用已解码 PixelMap。
 * 列表 FeedPreload.warmThumb 预热 CDN；完整 URL 在此 decode 后供 Image 直接使用。
 */
export class ImageViewerCache {
  private static maps: Map<string, image.PixelMap> = new Map();
  private static order: string[] = [];
  private static pinned: Set<string> = new Set();
  private static inflight: Map<string, Promise<image.PixelMap | null>> = new Map();
  private static readonly MAX_ENTRIES: number = 5;

  static peek(url: string): image.PixelMap | null {
    if (url.length === 0) {
      return null;
    }
    const pm = ImageViewerCache.maps.get(url);
    if (pm === undefined) {
      return null;
    }
    ImageViewerCache.touch(url);
    return pm;
  }

  static has(url: string): boolean {
    return url.length > 0 && ImageViewerCache.maps.has(url);
  }

  /** 预取 index 与邻页（±1），并钉住避免被 LRU 释放 */
  static prefetchAround(urls: string[], index: number): void {
    if (urls.length === 0) {
      return;
    }
    const pin: Set<string> = new Set();
    const push = (i: number): void => {
      if (i >= 0 && i < urls.length) {
        const u = urls[i];
        if (u.length > 0) {
          pin.add(u);
        }
      }
    };
    push(index);
    push(index - 1);
    push(index + 1);
    ImageViewerCache.pinned = pin;
    const list: string[] = [];
    pin.forEach((u: string) => {
      list.push(u);
    });
    for (let i = 0; i < list.length; i++) {
      ImageViewerCache.prefetch(list[i]).catch(() => {});
    }
  }

  static async prefetch(url: string): Promise<image.PixelMap | null> {
    if (url.length === 0) {
      return null;
    }
    const cached = ImageViewerCache.maps.get(url);
    if (cached !== undefined) {
      ImageViewerCache.touch(url);
      return cached;
    }
    const existing = ImageViewerCache.inflight.get(url);
    if (existing !== undefined) {
      return existing;
    }
    const task = ImageViewerCache.decodeUrl(url);
    ImageViewerCache.inflight.set(url, task);
    try {
      const pm = await task;
      if (pm !== null) {
        ImageViewerCache.put(url, pm);
      }
      return pm;
    } finally {
      ImageViewerCache.inflight.delete(url);
    }
  }

  /** 离开查看器时释放全部 PixelMap */
  static clearAll(): void {
    const keys = ImageViewerCache.order.slice();
    for (let i = 0; i < keys.length; i++) {
      ImageViewerCache.drop(keys[i], true);
    }
    ImageViewerCache.maps.clear();
    ImageViewerCache.order = [];
    ImageViewerCache.pinned.clear();
    ImageViewerCache.inflight.clear();
  }

  private static touch(url: string): void {
    const idx = ImageViewerCache.order.indexOf(url);
    if (idx >= 0) {
      ImageViewerCache.order.splice(idx, 1);
    }
    ImageViewerCache.order.push(url);
  }

  private static put(url: string, pm: image.PixelMap): void {
    if (ImageViewerCache.maps.has(url)) {
      // 已有缓存：释放新解码，保留旧引用（可能正被 Image 使用）
      try {
        pm.release();
      } catch (_e) {
        // ignore
      }
      ImageViewerCache.touch(url);
      return;
    }
    ImageViewerCache.maps.set(url, pm);
    ImageViewerCache.order.push(url);
    ImageViewerCache.evictIfNeeded();
  }

  private static evictIfNeeded(): void {
    while (ImageViewerCache.order.length > ImageViewerCache.MAX_ENTRIES) {
      let removed = false;
      for (let i = 0; i < ImageViewerCache.order.length; i++) {
        const candidate = ImageViewerCache.order[i];
        if (ImageViewerCache.pinned.has(candidate)) {
          continue;
        }
        ImageViewerCache.drop(candidate, true);
        removed = true;
        break;
      }
      if (!removed) {
        break;
      }
    }
  }

  private static drop(url: string, releaseNative: boolean): void {
    const pm = ImageViewerCache.maps.get(url);
    if (pm !== undefined) {
      if (releaseNative) {
        try {
          pm.release();
        } catch (_e) {
          // ignore
        }
      }
      ImageViewerCache.maps.delete(url);
    }
    const idx = ImageViewerCache.order.indexOf(url);
    if (idx >= 0) {
      ImageViewerCache.order.splice(idx, 1);
    }
  }

  private static async decodeUrl(url: string): Promise<image.PixelMap | null> {
    let req: http.HttpRequest | undefined = undefined;
    try {
      req = http.createHttp();
      const resp = await req.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'User-Agent': DEFAULT_UA,
          'Referer': SITE_REFERER,
          'Accept': 'image/*,*/*',
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 12000,
        readTimeout: 20000,
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        return null;
      }
      const body = resp.result;
      if (!(body instanceof ArrayBuffer) || body.byteLength === 0) {
        return null;
      }
      const src = image.createImageSource(body);
      try {
        const pm = await src.createPixelMap();
        return pm;
      } finally {
        src.release().catch(() => {});
      }
    } catch (_e) {
      return null;
    } finally {
      if (req !== undefined) {
        try {
          req.destroy();
        } catch (_e) {
          // ignore
        }
      }
    }
  }
}
