import { CommentItem } from '../models/CommentItem';
import { JandanApi } from '../services/JandanApi';
import { FeedPreload } from '../services/FeedPreload';

/**
 * 社区流 ViewModel：下拉刷新 + start_id 上拉分页
 * revision 递增用于驱动外层 @State 刷新（兼容部分预览器）
 * 优先消费 FeedPreload 缓存
 */
@Observed
export class FeedViewModel {
  postId: number = 0;
  items: CommentItem[] = [];
  loading: boolean = false;
  loadingMore: boolean = false;
  refreshing: boolean = false;
  errorMessage: string = '';
  hasMore: boolean = true;
  revision: number = 0;
  private lastStartId: number = 0;

  constructor(postId: number) {
    this.postId = postId;
  }

  private bump(): void {
    this.revision = this.revision + 1;
  }

  private applyList(list: CommentItem[]): void {
    this.items = list.slice();
    this.hasMore = list.length > 0;
    this.lastStartId = list.length > 0 ? list[list.length - 1].id : 0;
  }

  async refresh(): Promise<void> {
    if (this.loading || this.refreshing) {
      return;
    }
    this.refreshing = true;
    this.errorMessage = '';
    this.bump();
    try {
      FeedPreload.invalidateFeed(this.postId);
      const list = await JandanApi.fetchCommentList(this.postId);
      this.applyList(list);
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '加载失败';
    } finally {
      this.refreshing = false;
      this.bump();
    }
  }

  async loadInitial(): Promise<void> {
    if (this.items.length > 0 || this.loading) {
      return;
    }
    const cached = FeedPreload.peekFeed(this.postId);
    if (cached !== null && cached.length > 0) {
      this.applyList(cached);
      this.loading = false;
      this.bump();
      return;
    }
    this.loading = true;
    this.errorMessage = '';
    this.bump();
    try {
      const list = await JandanApi.fetchCommentList(this.postId);
      this.applyList(list);
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '加载失败';
    } finally {
      this.loading = false;
      this.bump();
    }
  }

  async loadMore(): Promise<void> {
    if (!this.hasMore || this.loadingMore || this.loading || this.refreshing) {
      return;
    }
    if (this.lastStartId <= 0) {
      this.hasMore = false;
      this.bump();
      return;
    }
    this.loadingMore = true;
    this.bump();
    try {
      const list = await JandanApi.fetchCommentList(this.postId, this.lastStartId);
      if (list.length === 0) {
        this.hasMore = false;
      } else {
        this.items = this.items.concat(list);
        this.lastStartId = list[list.length - 1].id;
        this.hasMore = true;
      }
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '加载更多失败';
    } finally {
      this.loadingMore = false;
      this.bump();
    }
  }
}
