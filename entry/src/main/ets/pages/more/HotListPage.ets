import router from '@ohos.router';
import { HotTabPage } from './HotTabPage';

/**
 * 热榜独立路由页（保留兼容）；主栏已用 HotTabPage
 */
@Entry
@Component
struct HotListPage {
  build() {
    Column() {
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

      HotTabPage()
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
