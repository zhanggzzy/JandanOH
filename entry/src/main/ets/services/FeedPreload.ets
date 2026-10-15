import { CommentItem } from '../models/CommentItem';
import { NewsPost } from '../models/NewsPost';
import { JandanApi } from './JandanApi';
import { NewsApi } from './NewsApi';
import {
  HOME_TAB_HOT,
  HOME_TAB_NEWS,
  homeTabPostId,
  parseHomeTabsJson
} from '../constants/HomeTabConfig';
import { STORAGE_CURRENT_TAB, STORAGE_HOME_TABS } from './AppPreferences';
import http from '@ohos.net.http';
import { DEFAULT_UA, SITE_REFERER } from '../constants/Endpoints';

/** 约一屏条目数 */
export const PREFETCH_DEPTH: number = 12;
/** 缩略图 URL 预热上限（仅发轻量请求，不解析整图） */
const THUMB_PREFETCH_MAX: number = 8;

/**
 * 启动 / 回前台 / 切入 Tab 时预取当前与左右邻 Tab 约一屏数据 + 缩略图 URL
 * 不超额：每 Tab 仅一页缓存；已有缓存则跳过
 */
export class FeedPreload {
  private static feedByPost: Map<number, CommentItem[]> = new Map();
  private static newsItems: NewsPost[] = [];
  private static hotByType: Map<string, CommentItem[]> = new Map();
  private static inflight: Map<string, Promise<void>> = new Map();

  static peekFeed(postId: number): CommentItem[] | null {
    const list = FeedPreload.feedByPost.get(postId);
    if (list === undefined || list.length === 0) {
      return null;
    }
    return list.slice();
  }

  static peekNews(): NewsPost[] | null {
    if (FeedPreload.newsItems.length === 0) {
      return null;
    }
    return FeedPreload.newsItems.slice();
  }

  static peekHot(type: string = '4hr'): CommentItem[] | null {
    const list = FeedPreload.hotByType.get(type);
    if (list === undefined || list.length === 0) {
      return null;
    }
    return list.slice();
  }

  static invalidateFeed(postId: number): void {
    FeedPreload.feedByPost.delete(postId);
  }

  static invalidateNews(): void {
    FeedPreload.newsItems = [];
  }

  static invalidateHot(type?: string): void {
    if (type !== undefined && type.length > 0) {
      FeedPreload.hotByType.delete(type);
    } else {
      FeedPreload.hotByType.clear();
    }
  }

  static async prefetchTab(key: string): Promise<void> {
    if (key === HOME_TAB_HOT) {
      await FeedPreload.prefetchHot('4hr');
      return;
    }
    if (key === HOME_TAB_NEWS) {
      await FeedPreload.prefetchNews();
      return;
    }
    const postId = homeTabPostId(key);
    if (postId > 0) {
      await FeedPreload.prefetchFeed(postId);
    }
  }

  /** 当前 Tab + 左右邻 */
  static async prefetchAround(currentKey: string, tabs: string[]): Promise<void> {
    const keys: string[] = [];
    let idx = -1;
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i] === currentKey) {
        idx = i;
        break;
      }
    }
    if (idx < 0 && tabs.length > 0) {
      idx = 0;
      currentKey = tabs[0];
    }
    if (idx >= 0) {
      keys.push(tabs[idx]);
      if (idx - 1 >= 0) {
        keys.push(tabs[idx - 1]);
      }
      if (idx + 1 < tabs.length) {
        keys.push(tabs[idx + 1]);
      }
    }
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < keys.length; i++) {
      tasks.push(FeedPreload.prefetchTab(keys[i]));
    }
    await Promise.all(tasks);
  }

  static async prefetchFromAppStorage(): Promise<void> {
    const tabsJson = AppStorage.get<string>(STORAGE_HOME_TABS) ?? '';
    const tabs = parseHomeTabsJson(tabsJson.length > 0 ? tabsJson : '[]');
    let current = AppStorage.get<string>(STORAGE_CURRENT_TAB) ?? '';
    if (current.length === 0 && tabs.length > 0) {
      current = tabs[0];
    }
    await FeedPreload.prefetchAround(current, tabs);
  }

  private static async prefetchFeed(postId: number): Promise<void> {
    const gate = `feed-${postId}`;
    const cached = FeedPreload.feedByPost.get(postId);
    if (cached !== undefined && cached.length > 0) {
      return;
    }
    const existing = FeedPreload.inflight.get(gate);
    if (existing !== undefined) {
      await existing;
      return;
    }
    const task = (async (): Promise<void> => {
      try {
        const list = await JandanApi.fetchCommentList(postId);
        const sliced = list.slice(0, PREFETCH_DEPTH);
        FeedPreload.feedByPost.set(postId, sliced);
        FeedPreload.warmThumbsFromComments(sliced);
      } catch (_e) {
        // 预取失败静默
      } finally {
        FeedPreload.inflight.delete(gate);
      }
    })();
    FeedPreload.inflight.set(gate, task);
    await task;
  }

  private static async prefetchNews(): Promise<void> {
    const gate = 'news';
    if (FeedPreload.newsItems.length > 0) {
      return;
    }
    const existing = FeedPreload.inflight.get(gate);
    if (existing !== undefined) {
      await existing;
      return;
    }
    const task = (async (): Promise<void> => {
      try {
        const perPage = PREFETCH_DEPTH > 10 ? 15 : 10;
        const list = await NewsApi.fetchPosts(1, perPage);
        FeedPreload.newsItems = list.slice(0, PREFETCH_DEPTH);
        FeedPreload.warmThumbsFromNews(FeedPreload.newsItems);
      } catch (_e) {
        // ignore
      } finally {
        FeedPreload.inflight.delete(gate);
      }
    })();
    FeedPreload.inflight.set(gate, task);
    await task;
  }

  private static async prefetchHot(type: string): Promise<void> {
    const gate = `hot-${type}`;
    const cached = FeedPreload.hotByType.get(type);
    if (cached !== undefined && cached.length > 0) {
      return;
    }
    const existing = FeedPreload.inflight.get(gate);
    if (existing !== undefined) {
      await existing;
      return;
    }
    const task = (async (): Promise<void> => {
      try {
        const list = await JandanApi.fetchTop(type);
        const sliced = list.slice(0, PREFETCH_DEPTH);
        FeedPreload.hotByType.set(type, sliced);
        FeedPreload.warmThumbsFromComments(sliced);
      } catch (_e) {
        // ignore
      } finally {
        FeedPreload.inflight.delete(gate);
      }
    })();
    FeedPreload.inflight.set(gate, task);
    await task;
  }

  private static warmThumbsFromComments(items: CommentItem[]): void {
    let n = 0;
    for (let i = 0; i < items.length && n < THUMB_PREFETCH_MAX; i++) {
      const imgs = items[i].images;
      if (imgs.length === 0) {
        continue;
      }
      const url = imgs[0].getThumbUrl();
      if (url.length > 0) {
        FeedPreload.warmThumb(url);
        n++;
      }
    }
  }

  private static warmThumbsFromNews(items: NewsPost[]): void {
    let n = 0;
    for (let i = 0; i < items.length && n < THUMB_PREFETCH_MAX; i++) {
      const url = items[i].thumbnailUrl;
      if (url.length > 0) {
        FeedPreload.warmThumb(url);
        n++;
      }
    }
  }

  /** 短超时 GET，触发 CDN/连接预热后立刻销毁（不保留 body） */
  private static warmThumb(url: string): void {
    try {
      const req = http.createHttp();
      req.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'User-Agent': DEFAULT_UA,
          'Referer': SITE_REFERER,
          'Accept': 'image/*,*/*',
        },
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 4000,
        readTimeout: 4000,
      }).then(() => {
        req.destroy();
      }).catch(() => {
        try {
          req.destroy();
        } catch (_e) {
          // ignore
        }
      });
    } catch (_e) {
      // ignore
    }
  }
}
