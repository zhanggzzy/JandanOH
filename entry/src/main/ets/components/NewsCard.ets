import { NewsPost } from '../models/NewsPost';
import { DateUtil } from '../utils/DateUtil';
import router from '@ohos.router';

@Component
export struct NewsCard {
  @Prop post: NewsPost = new NewsPost();

  build() {
    Row({ space: 12 }) {
      Column({ space: 6 }) {
        Text(this.post.plainTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.primary_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.post.plainExcerpt())
          .fontSize(13)
          .fontColor($r('app.color.secondary_text'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(DateUtil.formatDisplay(this.post.date))
          .fontSize(11)
          .fontColor($r('app.color.secondary_text'))
          .alignSelf(ItemAlign.Start)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.post.thumbnailUrl.length > 0) {
        Image(this.post.thumbnailUrl)
          .width(88)
          .height(72)
          .objectFit(ImageFit.Cover)
          .borderRadius(6)
          .backgroundColor('#F0F0F0')
      }
    }
    .width('100%')
    .padding(14)
    .margin({ top: 8, bottom: 4 })
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(10)
    .shadow({
      radius: 6,
      color: '#14000000',
      offsetX: 0,
      offsetY: 2
    })
    .alignItems(VerticalAlign.Top)
    .onClick(() => {
      router.pushUrl({
        url: 'pages/news/NewsDetailPage',
        params: {
          id: this.post.id,
          title: this.post.plainTitle(),
          date: this.post.date,
          link: this.post.link,
          contentHtml: this.post.content.rendered,
        }
      });
    })
  }
}
