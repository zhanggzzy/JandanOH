import { FeedViewModel } from '../../viewmodels/FeedViewModel';
import { FeedCard } from '../../components/FeedCard';
import { FeedMasonryCard } from '../../components/FeedMasonryCard';
import { LoadingView } from '../../components/LoadingView';
import { EmptyView } from '../../components/EmptyView';
import { CommentItem } from '../../models/CommentItem';
import { CategoryIds } from '../../services/CategoryIds';
import { BreakpointUtil } from '../../utils/BreakpointUtil';
import { STORAGE_CONTENT_BOTTOM_PAD_VP } from '../../services/AppPreferences';

/**
 * 可复用社区流列表（无聊图 / 段子 / 树洞 / 随手拍 / 问答 / 女装）
 * 窄屏 List + FeedCard；宽屏/折叠 WaterFlow + FeedMasonryCard
 */
@Component
export struct FeedListPage {
  @Prop postId: number = CategoryIds.PIC;
  @Prop maskNsfw: boolean = false;
  @StorageProp(STORAGE_CONTENT_BOTTOM_PAD_VP) contentBottomPadVp: number = 80;
  @State private vm: FeedViewModel = new FeedViewModel(CategoryIds.PIC);
  @State private ready: boolean = false;
  /** 当前列数：1=List，2/3=WaterFlow */
  @State private columns: number = 1;

  aboutToAppear(): void {
    this.vm = new FeedViewModel(this.postId);
    this.ready = true;
    this.vm.loadInitial().then(() => {
      // @Observed 变更驱动刷新
    });
  }

  private onWidthChange(widthVp: number): void {
    const next = BreakpointUtil.columnsOfWidth(widthVp);
    if (next !== this.columns) {
      this.columns = next;
    }
  }

  @Builder
  LoadMoreFooter() {
    Row() {
      if (this.vm.loadingMore) {
        LoadingProgress().width(28).height(28)
        Text('加载更多…')
          .fontSize(12)
          .fontColor($r('app.color.secondary_text'))
          .margin({ left: 8 })
      } else if (!this.vm.hasMore) {
        Text('—— 没有更多了 ——')
          .fontSize(12)
          .fontColor($r('app.color.secondary_text'))
      } else {
        Text('上拉加载更多')
          .fontSize(12)
          .fontColor($r('app.color.secondary_text'))
      }
    }
    .width('100%')
    .height(48)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  SingleColumnList() {
    Refresh({ refreshing: this.vm.refreshing }) {
      List({ space: 0 }) {
        ForEach(this.vm.items, (item: CommentItem) => {
          ListItem() {
            FeedCard({ item: item, maskNsfw: this.maskNsfw })
          }
          .width('100%')
        }, (item: CommentItem) => `c-${item.id}`)

        ListItem() {
          this.LoadMoreFooter()
        }
        .width('100%')
        .onAppear(() => {
          this.vm.loadMore();
        })

        // 滚动末透明占位：勿用 List.padding(bottom)（会整体上移视口画实心托盘）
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
      this.vm.refresh();
    })
    .width('100%')
    .layoutWeight(1)
    .backgroundColor($r('app.color.page_background'))
  }

  @Builder
  WaterFlowList() {
    Refresh({ refreshing: this.vm.refreshing }) {
      WaterFlow() {
        ForEach(this.vm.items, (item: CommentItem) => {
          FlowItem() {
            FeedMasonryCard({ item: item, maskNsfw: this.maskNsfw })
          }
          .width('100%')
        }, (item: CommentItem) => `w-${item.id}`)

        FlowItem() {
          this.LoadMoreFooter()
        }
        .width('100%')
        .onAppear(() => {
          this.vm.loadMore();
        })

        FlowItem() {
          Column().width('100%').height(this.contentBottomPadVp)
        }
        .width('100%')
      }
      .columnsTemplate(BreakpointUtil.columnsTemplate(this.columns))
      .columnsGap(8)
      .rowsGap(8)
      .padding({ left: 12, right: 12, top: 12 })
      .width('100%')
      .height('100%')
      .edgeEffect(EdgeEffect.Spring)
      .scrollBar(BarState.Off)
      .onReachEnd(() => {
        this.vm.loadMore();
      })
    }
    .onRefreshing(() => {
      this.vm.refresh();
    })
    .width('100%')
    .layoutWeight(1)
    .backgroundColor($r('app.color.page_background'))
  }

  build() {
    Column() {
      // 依赖 revision，确保异步赋值后 UI 刷新
      Text(`${this.vm.revision}`).height(0).opacity(0)
      if (!this.ready || this.vm.loading) {
        LoadingView({ tip: `加载${CategoryIds.displayName(this.postId)}…` })
      } else if (this.vm.errorMessage.length > 0 && this.vm.items.length === 0) {
        EmptyView({
          message: this.vm.errorMessage,
          actionText: '重试',
          onRetry: () => {
            this.vm.loadInitial();
          }
        })
      } else if (this.vm.items.length === 0) {
        EmptyView({
          message: '暂无内容',
          actionText: '刷新',
          onRetry: () => {
            this.vm.refresh();
          }
        })
      } else if (BreakpointUtil.useWaterFlow(this.columns)) {
        this.WaterFlowList()
      } else {
        this.SingleColumnList()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w = Number(newVal.width);
      if (!Number.isNaN(w) && w > 0) {
        this.onWidthChange(w);
      }
    })
  }
}
