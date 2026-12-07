import router from '@ohos.router';
import { webview } from '@kit.ArkWeb';
import { HtmlUtil } from '../../utils/HtmlUtil';
import { DateUtil } from '../../utils/DateUtil';

interface NewsDetailParams {
  id?: number;
  title?: string;
  date?: string;
  link?: string;
  contentHtml?: string;
}

@Entry
@Component
struct NewsDetailPage {
  @State title: string = '';
  @State date: string = '';
  @State link: string = '';
  @State contentHtml: string = '';
  @State useWeb: boolean = true;
  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params = router.getParams() as NewsDetailParams;
    if (params) {
      this.title = params.title ?? '';
      this.date = params.date ?? '';
      this.link = params.link ?? '';
      this.contentHtml = params.contentHtml ?? '';
    }
  }

  private htmlDoc(): string {
    return HtmlUtil.wrapArticle(this.title, this.contentHtml, false);
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('新鲜事')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        Text(this.useWeb ? '纯文本' : '网页')
          .fontSize(13)
          .fontColor($r('app.color.secondary_text'))
          .onClick(() => {
            this.useWeb = !this.useWeb;
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.card_background'))

      if (this.date.length > 0) {
        Text(DateUtil.formatDisplay(this.date))
          .fontSize(12)
          .fontColor($r('app.color.secondary_text'))
          .margin({ left: 16, top: 8, bottom: 4 })
          .alignSelf(ItemAlign.Start)
      }

      if (this.useWeb) {
        Web({ src: 'about:blank', controller: this.controller, incognitoMode: true })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(Color.White)
          .onControllerAttached(() => {
            try {
              this.controller.loadData(this.htmlDoc(), 'text/html', 'UTF-8');
            } catch (_e) {
              // 部分模拟器不支持 loadData 时回退纯文本
              this.useWeb = false;
            }
          })
      } else {
        Scroll() {
          Column({ space: 12 }) {
            Text(this.title)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.primary_text'))
              .width('100%')
            Text(HtmlUtil.stripTags(this.contentHtml))
              .fontSize(15)
              .lineHeight(24)
              .fontColor($r('app.color.primary_text'))
              .width('100%')
            if (this.link.length > 0) {
              Text(this.link)
                .fontSize(12)
                .fontColor('#2980B9')
                .width('100%')
                .margin({ top: 8 })
            }
            Blank().height(24)
          }
          .padding(16)
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
