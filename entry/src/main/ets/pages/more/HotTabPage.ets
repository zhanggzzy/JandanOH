import { JandanApi } from '../../services/JandanApi';
import { CommentItem } from '../../models/CommentItem';
import { FeedCard } from '../../components/FeedCard';
import { LoadingView } from '../../components/LoadingView';
import { EmptyView } from '../../components/EmptyView';
import { FeedPreload } from '../../services/FeedPreload';
import { STORAGE_CONTENT_BOTTOM_PAD_VP } from '../../services/AppPreferences';

interface HotTypeOption {
  key: string;
  label: string;
}

/**
 * 热榜 Tab 内容：时间维度筛选条固定在顶栏下方，不随列表滚动
 */
@Component
export struct HotTabPage {
  @StorageProp(STORAGE_CONTENT_BOTTOM_PAD_VP) contentBottomPadVp: number = 80;
  @State topType: string = '4hr';
  @State items: CommentItem[] = [];
  @State loading: boolean = true;
  @State refreshing: boolean = false;
  @State errorMessage: string = '';
  @State revision: number = 0;

  private readonly types: HotTypeOption[] = [
    { key: '4hr', label: '4小时' },
    { key: 'pic3days', label: '3日图' },
    { key: 'pic7days', label: '7日图' },
  ];

  aboutToAppear(): void {
    this.load(true);
  }

  private async load(useCache: boolean): Promise<void> {
    this.loading = true;
    this.errorMessage = '';
    this.revision++;
    if (useCache && this.topType === '4hr') {
      const cached = FeedPreload.peekHot(this.topType);
      if (cached !== null && cached.length > 0) {
        this.items = cached.slice();
        this.loading = false;
        this.revision++;
        return;
      }
    }
    try {
      const list = await JandanApi.fetchTop(this.topType);
      this.items = list.slice();
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '热榜加载失败';
      this.items = [];
    } finally {
      this.loading = false;
      this.revision++;
    }
  }

  private async refresh(): Promise<void> {
    this.refreshing = true;
    this.errorMessage = '';
    try {
      FeedPreload.invalidateHot(this.topType);
      const list = await JandanApi.fetchTop(this.topType);
      this.items = list.slice();
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '刷新失败';
    } finally {
      this.refreshing = false;
      this.revision++;
    }
  }

  private switchType(key: string): void {
    if (this.topType === key) {
      return;
    }
    this.topType = key;
    this.items = [];
    this.load(true);
  }

  build() {
    Column() {
      Text(`${this.revision}`).height(0).opacity(0)

      // 粘性筛选条：不在 Scroll/List 内
      Row({ space: 8 }) {
        ForEach(this.types, (opt: HotTypeOption) => {
          Text(opt.label)
            .fontSize(13)
            .fontWeight(this.topType === opt.key ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.topType === opt.key ? Color.White : $r('app.color.primary_text'))
            .padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .borderRadius(16)
            .backgroundColor(this.topType === opt.key ? $r('app.color.accent') : $r('app.color.card_background'))
            .onClick(() => {
              this.switchType(opt.key);
            })
        }, (opt: HotTypeOption) => `hot-type-${opt.key}`)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 6 })
      .backgroundColor($r('app.color.page_background'))

      if (this.loading) {
        LoadingView({ tip: '加载热榜…' })
      } else if (this.errorMessage.length > 0 && this.items.length === 0) {
        EmptyView({
          message: this.errorMessage,
          actionText: '重试',
          onRetry: () => {
            this.load(false);
          }
        })
      } else if (this.items.length === 0) {
        EmptyView({
          message: '暂无热榜内容',
          actionText: '刷新',
          onRetry: () => {
            this.refresh();
          }
        })
      } else {
        Refresh({ refreshing: this.refreshing }) {
          List({ space: 0 }) {
            ForEach(this.items, (item: CommentItem) => {
              ListItem() {
                FeedCard({ item: item })
              }
              .width('100%')
            }, (item: CommentItem) => `hot-${this.topType}-${item.id}`)

            ListItem() {
              Column().width('100%').height(this.contentBottomPadVp)
            }
            .width('100%')
          }
          .width('100%')
          .height('100%')
          .padding({ left: 12, right: 12 })
          .edgeEffect(EdgeEffect.Spring)
          .scrollBar(BarState.Off)
        }
        .onRefreshing(() => {
          this.refresh();
        })
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
