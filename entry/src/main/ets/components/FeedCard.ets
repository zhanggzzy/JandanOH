import { JandanApi } from '../services/JandanApi';
import { promptAction } from '@kit.ArkUI';
import { AuthRequiredError } from '../services/HttpClient';
import { AuthGuard } from '../utils/AuthGuard';
import { CommentItem } from '../models/CommentItem';
import { ContentParser, ContentSegment, ContentSegmentType } from '../utils/ContentParser';
import { DateUtil } from '../utils/DateUtil';
import { ImageLayoutUtil } from '../utils/ImageLayoutUtil';
import { VoteBar } from './VoteBar';
import { FeedThumbImage } from './FeedThumbImage';
import router from '@ohos.router';

@Component
export struct FeedCard {
  @Prop item: CommentItem = new CommentItem();
  /** NSFW 入口遮罩（女装等） */
  @Prop maskNsfw: boolean = false;
  onOpenDetail?: (item: CommentItem) => void;

  @State private savingFavorite: boolean = false;

  private async addFavorite(commentId: number): Promise<void> {
    if (this.savingFavorite || commentId <= 0 || !AuthGuard.requireLogin('收藏')) {
      return;
    }
    this.savingFavorite = true;
    try {
      await JandanApi.addFavorite(commentId);
      promptAction.showToast({ message: '已收藏' });
    } catch (e) {
      if (e instanceof AuthRequiredError) {
        AuthGuard.promptLoginDialog(e.message);
      } else {
        promptAction.showToast({ message: (e as Error).message || '收藏失败' });
      }
    } finally {
      this.savingFavorite = false;
    }
  }

  private segments(): ContentSegment[] {
    return ContentParser.parse(this.item.content, this.item.images);
  }

  private fullUrls(): string[] {
    return this.item.images.map((img) => img.getFullUrl());
  }

  private openDetail(): void {
    if (this.onOpenDetail) {
      this.onOpenDetail(this.item);
    } else {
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
  }

  build() {
    Column() {
      Column() {
        Row() {
          Text(this.item.author.length > 0 ? this.item.author : '匿名')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.primary_text'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(DateUtil.relative(this.item.date))
            .fontSize(12)
            .fontColor($r('app.color.secondary_text'))
        }
        .width('100%')

        if (this.item.ip_location && this.item.ip_location.length > 0) {
          Text(this.item.ip_location)
            .fontSize(11)
            .fontColor($r('app.color.secondary_text'))
            .margin({ top: 2 })
            .alignSelf(ItemAlign.Start)
        }

        Column({ space: 8 }) {
          ForEach(this.segments(), (seg: ContentSegment, index: number) => {
            if (seg.type === ContentSegmentType.TEXT) {
              Text(seg.text)
                .fontSize(15)
                .fontColor($r('app.color.primary_text'))
                .lineHeight(22)
                .width('100%')
            } else {
              FeedThumbImage({
                url: seg.imageUrl,
                fullUrls: this.fullUrls(),
                imageIndex: seg.imageIndex >= 0 ? seg.imageIndex : 0,
                maskNsfw: this.maskNsfw,
                layoutMode: 'list',
                maxHeight: ImageLayoutUtil.LIST_MAX_HEIGHT
              })
            }
          }, (seg: ContentSegment, index: number) => `seg-${this.item.id}-${index}-${seg.type}`)
        }
        .width('100%')
        .margin({ top: 10 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .onClick(() => {
        this.openDetail();
      })

      // 投票区独立，避免与进详情点击冲突
      VoteBar({
        commentId: this.item.id,
        dataType: 'comment',
        oo: this.item.vote_positive,
        xx: this.item.vote_negative,
        tucaoCount: this.item.sub_comment_count,
        showTucao: true,
        onVoted: (_likeType: string, oo: number, xx: number) => {
          this.item.vote_positive = oo;
          this.item.vote_negative = xx;
        }
      })
      Button(this.savingFavorite ? '收藏中…' : '收藏', { type: ButtonType.Normal })
        .enabled(!this.savingFavorite)
        .alignSelf(ItemAlign.Start)
        .onClick(() => this.addFavorite(this.item.id))
    }
    // Full available width; side gutters come from parent List padding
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
  }
}
