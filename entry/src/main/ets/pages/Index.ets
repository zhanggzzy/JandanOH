import { NewsListPage } from './news/NewsListPage';
import { FeedListPage } from './feed/FeedListPage';
import { MorePage } from './more/MorePage';
import { CategoryIds } from '../services/CategoryIds';
import router from '@ohos.router';

/**
 * 主页 Tabs：新鲜事 | 无聊图 | 段子 | 树洞 | 更多
 * 女装仅在设置开启后出现在「更多」中
 */
@Entry
@Component
struct Index {
  @State currentIndex: number = 0;
  private controller: TabsController = new TabsController();

  @Builder
  TabTitle(title: string, index: number) {
    Text(title)
      .fontSize(this.currentIndex === index ? 16 : 14)
      .fontWeight(this.currentIndex === index ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.currentIndex === index ? $r('app.color.accent') : $r('app.color.secondary_text'))
      .padding({ left: 8, right: 8, top: 10, bottom: 10 })
  }

  build() {
    Column() {
      Row() {
        Text('煎蛋')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.primary_text'))
        Blank()
        Text('设置')
          .fontSize(14)
          .fontColor($r('app.color.secondary_text'))
          .padding(8)
          .onClick(() => {
            router.pushUrl({ url: 'pages/settings/SettingsPage' });
          })
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 12 })
      .backgroundColor($r('app.color.card_background'))

      Tabs({ barPosition: BarPosition.Start, index: this.currentIndex, controller: this.controller }) {
        TabContent() {
          NewsListPage()
        }
        .width('100%')
        .tabBar(this.TabTitle('新鲜事', 0))

        TabContent() {
          FeedListPage({ postId: CategoryIds.PIC })
        }
        .width('100%')
        .tabBar(this.TabTitle('无聊图', 1))

        TabContent() {
          FeedListPage({ postId: CategoryIds.DUAN })
        }
        .width('100%')
        .tabBar(this.TabTitle('段子', 2))

        TabContent() {
          FeedListPage({ postId: CategoryIds.TREEHOLE })
        }
        .width('100%')
        .tabBar(this.TabTitle('树洞', 3))

        TabContent() {
          MorePage()
        }
        .width('100%')
        .tabBar(this.TabTitle('更多', 4))
      }
      .vertical(false)
      .barMode(BarMode.Scrollable)
      .barHeight(44)
      .animationDuration(200)
      .onChange((index: number) => {
        this.currentIndex = index;
      })
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
