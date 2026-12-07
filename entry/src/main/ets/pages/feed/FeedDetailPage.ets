import { promptAction } from '@kit.ArkUI';
import { AuthRequiredError } from '../../services/HttpClient';
import { AuthGuard } from '../../utils/AuthGuard';
import router from '@ohos.router';
import { JandanApi } from '../../services/JandanApi';
import { TucaoItem } from '../../models/TucaoItem';
import { CommentImage } from '../../models/CommentImage';
import { ContentParser, ContentSegment, ContentSegmentType } from '../../utils/ContentParser';
import { DateUtil } from '../../utils/DateUtil';
import { VoteBar } from '../../components/VoteBar';
import { LoadingView } from '../../components/LoadingView';
import { EmptyView } from '../../components/EmptyView';
import { ImageLayoutUtil } from '../../utils/ImageLayoutUtil';
import { FeedThumbImage } from '../../components/FeedThumbImage';

interface FeedDetailParams {
  commentId?: number;
  author?: string;
  date?: string;
  content?: string;
  votePositive?: number;
  voteNegative?: number;
  imagesJson?: string;
  ipLocation?: string;
  subCommentCount?: number;
}

@Entry
@Component
struct FeedDetailPage {
  @State commentId: number = 0;
  @State author: string = '';
  @State date: string = '';
  @State content: string = '';
  @State votePositive: number = 0;
  @State voteNegative: number = 0;
  @State images: CommentImage[] = [];
  @State ipLocation: string = '';
  @State subCommentCount: number = 0;

  @State hot: TucaoItem[] = [];
  @State list: TucaoItem[] = [];
  @State loading: boolean = true;
  @State errorMessage: string = '';

  aboutToAppear(): void {
    const params = router.getParams() as FeedDetailParams;
    if (params) {
      this.commentId = params.commentId ?? 0;
      this.author = params.author ?? '';
      this.date = params.date ?? '';
      this.content = params.content ?? '';
      this.votePositive = params.votePositive ?? 0;
      this.voteNegative = params.voteNegative ?? 0;
      this.ipLocation = params.ipLocation ?? '';
      this.subCommentCount = params.subCommentCount ?? 0;
      if (params.imagesJson) {
        try {
          const arr = JSON.parse(params.imagesJson) as object[];
          this.images = arr.map((o: object) => CommentImage.fromJson(o));
        } catch (_e) {
          this.images = [];
        }
      }
    }
    this.loadTucao();
  }

  private async loadTucao(): Promise<void> {
    if (this.commentId <= 0) {
      this.loading = false;
      this.errorMessage = '无效的评论 ID';
      return;
    }
    this.loading = true;
    this.errorMessage = '';
    try {
      const result = await JandanApi.fetchTucaoList(this.commentId);
      this.hot = result.hot;
      this.list = result.list;
    } catch (e) {
      const err = e as Error;
      this.errorMessage = err.message ?? '吐槽加载失败';
    } finally {
      this.loading = false;
    }
  }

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

  private tucaoRequest: number = 0;

  private async refreshTucao(tucaoId: number): Promise<TucaoItem> {
    const request = ++this.tucaoRequest;
    const result = await JandanApi.fetchTucaoList(this.commentId);
    if (request === this.tucaoRequest) {
      this.hot = result.hot;
      this.list = result.list;
    }
    const item = result.list.find((row: TucaoItem) => row.id === tucaoId) ??
      result.hot.find((row: TucaoItem) => row.id === tucaoId);
    if (item === undefined) {
      throw new Error('站点未返回该吐槽的计数');
    }
    return item;
  }

  private segments(): ContentSegment[] {
    return ContentParser.parse(this.content, this.images);
  }

  private fullUrls(): string[] {
    return this.images.map((img: CommentImage) => img.getFullUrl());
  }

  @Builder
  TucaoRow(item: TucaoItem) {
    Column() {
      Row() {
        Text(item.author.length > 0 ? item.author : '匿名')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.primary_text'))
          .layoutWeight(1)
        Text(DateUtil.relative(item.date))
          .fontSize(11)
          .fontColor($r('app.color.secondary_text'))
      }
      .width('100%')
      Text(item.content)
        .fontSize(14)
        .fontColor($r('app.color.primary_text'))
        .lineHeight(20)
        .margin({ top: 6 })
        .width('100%')
      VoteBar({
        commentId: item.id,
        dataType: 'tucao',
        oo: item.vote_positive,
        xx: item.vote_negative,
        tucaoCount: 0,
        showTucao: false,
        onRefreshRequired: (id: number): Promise<TucaoItem> => this.refreshTucao(id)
      })
    }
    .width('100%')
    .padding(12)
    .margin({ top: 8 })
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(8)
  }

  /** 打开 ImageViewer 时禁止源页默认侧滑/淡出，配合查看器黑底 scrim */
  pageTransition() {
    PageTransitionEnter({ type: RouteType.None, duration: 0 })
    PageTransitionExit({ type: RouteType.None, duration: 0 })
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('吐槽')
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

      Scroll() {
        Column() {
          Column() {
            Row() {
              Text(this.author.length > 0 ? this.author : '匿名')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .layoutWeight(1)
              Text(DateUtil.formatDisplay(this.date))
                .fontSize(12)
                .fontColor($r('app.color.secondary_text'))
            }
            .width('100%')

            Column({ space: 8 }) {
              ForEach(this.segments(), (seg: ContentSegment, index: number) => {
                if (seg.type === ContentSegmentType.TEXT) {
                  Text(seg.text)
                    .fontSize(15)
                    .lineHeight(22)
                    .width('100%')
                } else {
                  FeedThumbImage({
                    url: seg.imageUrl,
                    fullUrls: this.fullUrls(),
                    imageIndex: seg.imageIndex >= 0 ? seg.imageIndex : 0,
                    layoutMode: 'detail',
                    maxHeight: ImageLayoutUtil.DETAIL_MAX_HEIGHT
                  })
                }
              }, (seg: ContentSegment, index: number) => `dseg-${index}`)
            }
            .margin({ top: 10 })
            .width('100%')
            .alignItems(HorizontalAlign.Start)

            VoteBar({
              commentId: this.commentId,
              dataType: 'comment',
              oo: this.votePositive,
              xx: this.voteNegative,
              tucaoCount: this.subCommentCount,
              showTucao: true,
              onVoted: (likeType: string, oo: number, xx: number) => {
                this.votePositive = oo;
                this.voteNegative = xx;
              }
            })
            Button(this.savingFavorite ? '收藏中…' : '收藏', { type: ButtonType.Normal })
              .enabled(!this.savingFavorite)
              .alignSelf(ItemAlign.Start)
              .onClick(() => this.addFavorite(this.commentId))
          }
          .width('100%')
          .padding(14)
          .margin({ top: 12 })
          .backgroundColor($r('app.color.card_background'))
          .borderRadius(10)

          Text(`吐槽（热门 ${this.hot.length} · 全部 ${this.list.length}）`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .margin({ left: 4, top: 16, bottom: 4 })
            .alignSelf(ItemAlign.Start)

          if (this.loading) {
            LoadingView({ tip: '加载吐槽…' })
              .height(160)
          } else if (this.errorMessage.length > 0 && this.hot.length === 0 && this.list.length === 0) {
            EmptyView({
              message: this.errorMessage,
              actionText: '重试',
              onRetry: () => {
                this.loadTucao();
              }
            })
              .height(160)
          } else if (this.hot.length === 0 && this.list.length === 0) {
            Text('暂无吐槽')
              .fontSize(13)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 24, bottom: 24 })
          } else {
            if (this.hot.length > 0) {
              Text('热门')
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .margin({ left: 4, top: 8 })
                .alignSelf(ItemAlign.Start)
              ForEach(this.hot, (item: TucaoItem) => {
                this.TucaoRow(item)
              }, (item: TucaoItem) => `hot-${item.id}`)
            }
            ForEach(this.list, (item: TucaoItem) => {
              this.TucaoRow(item)
            }, (item: TucaoItem) => `tucao-${item.id}`)
          }

          Blank().height(32)
        }
        .width('100%')
        .padding({ left: 12, right: 12 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
