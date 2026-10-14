import { CommentItem } from '../models/CommentItem';
import { HtmlUtil } from '../utils/HtmlUtil';
import { ImageLayoutUtil } from '../utils/ImageLayoutUtil';
import { VoteBar } from './VoteBar';
import { FeedThumbImage } from './FeedThumbImage';
import router from '@ohos.router';

/**
 * 瀑布流紧凑卡片：封面优先 + 短文案 + OO/XX/吐槽
 * 长图 Cover 裁切（maxHeight ~240）并角标「长图」
 */
@Component
export struct FeedMasonryCard {
  @Prop item: CommentItem = new CommentItem();
  @Prop maskNsfw: boolean = false;

  /** 用条目 id 做伪随机宽高比，让瀑布流高度错落（非长图） */
  private preferAspect(): number {
    const id = this.item.id > 0 ? this.item.id : 1;
    const variants: number[] = [0.78, 0.9, 1.0, 1.12, 1.2];
    return variants[id % variants.length];
  }

  private thumbUrl(): string {
    if (this.item.images.length === 0) {
      return '';
    }
    return this.item.images[0].getThumbUrl();
  }

  private fullUrls(): string[] {
    return this.item.images.map((img) => img.getFullUrl());
  }

  private plainText(): string {
    const raw = (this.item.content ?? '').replace(/#img#/g, ' ').trim();
    return HtmlUtil.stripTags(raw);
  }

  private openDetail(): void {
    router.pushUrl({
      url: 'pages/feed/FeedDetailPage',
      params: {
        commentId: this.item.id,
        author: this.item.author,
        date: this.item.date,
        content: this.item.content,
        votePositive: this.item.vote_positive,
        voteNegative: this.item.vote_negative,
        imagesJson: JSON.stringify(this.item.images),
        ipLocation: this.item.ip_location,
        subCommentCount: this.item.sub_comment_count,
      }
    });
  }

  build() {
    Column() {
      if (this.thumbUrl().length > 0) {
        FeedThumbImage({
          url: this.thumbUrl(),
          fullUrls: this.fullUrls(),
          imageIndex: 0,
          maskNsfw: this.maskNsfw,
          layoutMode: 'masonry',
          maxHeight: ImageLayoutUtil.MASONRY_MAX_HEIGHT,
          preferAspect: this.preferAspect(),
          showCountBadge: this.item.images.length
        })
          .borderRadius({ topLeft: 10, topRight: 10 })
          .clip(true)
      }

      Column({ space: 6 }) {
        Text(this.item.author.length > 0 ? this.item.author : '匿名')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.primary_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (this.plainText().length > 0) {
          Text(this.plainText())
            .fontSize(13)
            .fontColor($r('app.color.primary_text'))
            .lineHeight(18)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        VoteBar({
          commentId: this.item.id,
          dataType: 'comment',
          oo: this.item.vote_positive,
          xx: this.item.vote_negative,
          tucaoCount: this.item.sub_comment_count,
          showTucao: true
        })
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 10, bottom: 8 })
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.openDetail();
      })
    }
    .width('100%')
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(10)
    .clip(true)
    .shadow({
      radius: 4,
      color: '#14000000',
      offsetX: 0,
      offsetY: 1
    })
  }
}
