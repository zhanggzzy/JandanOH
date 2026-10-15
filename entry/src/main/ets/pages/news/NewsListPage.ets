import { NewsViewModel } from '../../viewmodels/NewsViewModel';
import { NewsCard } from '../../components/NewsCard';
import { LoadingView } from '../../components/LoadingView';
import { EmptyView } from '../../components/EmptyView';
import { NewsPost } from '../../models/NewsPost';
import { STORAGE_CONTENT_BOTTOM_PAD_VP } from '../../services/AppPreferences';

@Component
export struct NewsListPage {
  @StorageProp(STORAGE_CONTENT_BOTTOM_PAD_VP) contentBottomPadVp: number = 80;
  @State private vm: NewsViewModel = new NewsViewModel();

  aboutToAppear(): void {
    this.vm.loadInitial();
  }

  build() {
    Column() {
      Text(`${this.vm.revision}`).height(0).opacity(0)
      if (this.vm.loading && this.vm.items.length === 0) {
        LoadingView({ tip: '加载新鲜事…' })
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
          message: '暂无新鲜事',
          actionText: '刷新',
          onRetry: () => {
            this.vm.refresh();
          }
        })
      } else {
        Refresh({ refreshing: this.vm.refreshing }) {
          List() {
            ForEach(this.vm.items, (post: NewsPost) => {
              ListItem() {
                NewsCard({ post: post })
              }
              .width('100%')
            }, (post: NewsPost) => `news-${post.id}`)

            ListItem() {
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
            .width('100%')
            .onAppear(() => {
              this.vm.loadMore();
            })

            ListItem() {
              Column().width('100%').height(this.contentBottomPadVp)
            }
            .width('100%')
          }
          .width('100%')
          .height('100%')
          .padding({ left: 12, right: 12 })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .onRefreshing(() => {
          this.vm.refresh();
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
