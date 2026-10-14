import router from '@ohos.router';
import { JandanApi } from '../../services/JandanApi';
import { CommentItem } from '../../models/CommentItem';
import { FeedCard } from '../../components/FeedCard';
import { LoadingView } from '../../components/LoadingView';
import { EmptyView } from '../../components/EmptyView';

interface HotTypeOption {
  key: string;
  label: string;
}

/**
 * 热榜：GET /api/v1/top/{4hr|pic3days|pic7days}
 */
@Entry
@Component
struct HotListPage {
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
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.errorMessage = '';
    this.revision++;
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
    this.load();
  }

  build() {
    Column() {
      Text(`${this.revision}`).height(0).opacity(0)

      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('热榜')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        Text('  ')
          .fontSize(16)
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.card_background'))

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
      .padding({ left: 12, right: 12, top: 10, bottom: 6 })

      if (this.loading) {
        LoadingView({ tip: '加载热榜…' })
      } else if (this.errorMessage.length > 0 && this.items.length === 0) {
        EmptyView({
          message: this.errorMessage,
          actionText: '重试',
          onRetry: () => {
            this.load();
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
