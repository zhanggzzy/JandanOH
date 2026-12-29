import { NewsPost } from '../models/NewsPost';
import { NewsApi } from '../services/NewsApi';
import { FeedPreload } from '../services/FeedPreload';

@Observed
export class NewsViewModel implements IDataSource {
  items: NewsPost[] = [];
  page: number = 1;
  loading: boolean = false;
  loadingMore: boolean = false;
  refreshing: boolean = false;
  errorMessage: string = '';
  hasMore: boolean = true;
  revision: number = 0;
  private readonly perPage: number = 10;

  private readonly listeners: Set<DataChangeListener> = new Set<DataChangeListener>();

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): NewsPost {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.add(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners.delete(listener);
  }

  private replacePosts(list: NewsPost[]): void {
    this.items = list.slice();
    this.listeners.forEach((listener: DataChangeListener) => listener.onDataReloaded());
  }

  private bump(): void {
    this.revision = this.revision + 1;
  }

  async loadInitial(): Promise<void> {
    if (this.items.length > 0 || this.loading) {
      return;
    }
    const cached = FeedPreload.peekNews();
    if (cached !== null && cached.length > 0) {
      this.replacePosts(cached);
      this.page = 1;
      this.hasMore = cached.length >= this.perPage;
      this.loading = false;
      this.bump();
      return;
    }
    this.loading = true;
    this.errorMessage = '';
    this.bump();
    try {
      const list = await NewsApi.fetchPosts(1, this.perPage);
      this.replacePosts(list);
      this.page = 1;
      this.hasMore = list.length >= this.perPage;
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '加载失败';
    } finally {
      this.loading = false;
      this.bump();
    }
  }

  async refresh(): Promise<void> {
    if (this.refreshing || this.loading) {
      return;
    }
    this.refreshing = true;
    this.errorMessage = '';
    this.bump();
    try {
      FeedPreload.invalidateNews();
      const list = await NewsApi.fetchPosts(1, this.perPage);
      this.replacePosts(list);
      this.page = 1;
      this.hasMore = list.length >= this.perPage;
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '刷新失败';
    } finally {
      this.refreshing = false;
      this.bump();
    }
  }

  async loadMore(): Promise<void> {
    if (!this.hasMore || this.loadingMore || this.loading || this.refreshing) {
      return;
    }
    this.loadingMore = true;
    this.bump();
    try {
      const next = this.page + 1;
      const list = await NewsApi.fetchPosts(next, this.perPage);
      if (list.length === 0) {
        this.hasMore = false;
      } else {
        for (const post of list) {
          const index: number = this.items.length;
          this.items.push(post);
          this.listeners.forEach((listener: DataChangeListener) => listener.onDataAdd(index));
        }
        this.page = next;
        this.hasMore = list.length >= this.perPage;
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
