import router from '@ohos.router';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_ACCOUNT_ENABLED,
  STORAGE_STATUS_BAR_PX
} from '../../services/AppPreferences';
import {
  AccountSession,
  STORAGE_ACCOUNT_NICKNAME,
  STORAGE_ACCOUNT_SESSION_EPOCH,
  STORAGE_ACCOUNT_STATUS,
  STORAGE_ACCOUNT_USER_ID
} from '../../services/AccountSession';
import { AccountApi } from '../../services/AccountApi';
import {
  FavoriteCommentItem,
  GATE_DISABLED_MESSAGE,
  GATE_LOGIN_REQUIRED_MESSAGE
} from '../../services/AccountPolicy';
import { HtmlUtil } from '../../utils/HtmlUtil';
import { DateUtil } from '../../utils/DateUtil';
import { LoadingView } from '../../components/LoadingView';
import { EmptyView } from '../../components/EmptyView';

/**
 * 我的收藏页（基于当前已验证账号会话读取 /api/member/comment/favorites，服务端确认后删除并刷新）
 *
 * 约束：
 * - 路由守卫：关态引导去设置（0 请求）；开启未登录引导去官方登录页（0 请求）
 * - 明确区分加载中、错误、空列表、数据列表；绝不把未登录或错误页当成空列表
 * - 监听 sessionEpoch：退出、关闭开关或换号时立即清空列表，杜绝跨账号残留
 */
@Entry
@Component
struct AccountFavoritesPage {
  @StorageProp(STORAGE_ACCOUNT_ENABLED) @Watch('onSessionChanged') accountEnabled: boolean = false;
  @StorageProp(STORAGE_ACCOUNT_STATUS) @Watch('onSessionChanged') accountStatus: string = 'disabled';
  @StorageProp(STORAGE_ACCOUNT_USER_ID) @Watch('onSessionChanged') accountUserId: number = 0;
  @StorageProp(STORAGE_ACCOUNT_NICKNAME) accountNickname: string = '';
  @StorageProp(STORAGE_ACCOUNT_SESSION_EPOCH) @Watch('onSessionChanged') sessionEpoch: number = 0;
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;

  @State private topInsetVp: number = 0;
  @State private items: FavoriteCommentItem[] = [];
  @State private total: number = 0;
  @State private page: number = 1;
  @State private loading: boolean = false;
  @State private errorMessage: string = '';
  @State private deletingId: number = 0;

  private loadSeq: number = 0;
  private loadedForEpoch: number = -1;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
    this.syncTopInset();
    if (AccountSession.isLoggedIn()) {
      this.loadFavorites(1);
    }
  }

  aboutToUpdate(): void {
    this.syncTopInset();
  }

  private syncTopInset(): void {
    try {
      const vp = this.getUIContext().px2vp(this.statusBarPx);
      this.topInsetVp = vp > 0 ? vp : 0;
    } catch (_e) {
      this.topInsetVp = 0;
    }
  }

  private onSessionChanged(): void {
    if (!AccountSession.isLoggedIn()) {
      this.loadSeq = this.loadSeq + 1;
      this.items = [];
      this.total = 0;
      this.page = 1;
      this.loading = false;
      this.errorMessage = '';
      this.deletingId = 0;
      this.loadedForEpoch = -1;
      return;
    }
    if (this.loadedForEpoch !== this.sessionEpoch) {
      this.items = [];
      this.total = 0;
      this.page = 1;
      this.loadFavorites(1);
    }
  }

  private async loadFavorites(targetPage: number): Promise<void> {
    if (!AccountSession.isLoggedIn()) {
      this.items = [];
      this.total = 0;
      this.loading = false;
      return;
    }
    const seq = this.loadSeq + 1;
    this.loadSeq = seq;
    const epoch = AccountSession.getSessionEpoch();
    this.loadedForEpoch = epoch;
    this.loading = true;
    this.errorMessage = '';

    const res = await AccountApi.fetchFavorites(targetPage);
    if (seq !== this.loadSeq || epoch !== AccountSession.getSessionEpoch()) {
      return;
    }
    this.loading = false;

    if (res.outcome === 'ok') {
      this.page = targetPage;
      this.items = res.items;
      this.total = res.total;
      this.errorMessage = '';
    } else if (res.outcome === 'unauthorized') {
      this.items = [];
      this.total = 0;
      this.errorMessage = res.message;
    } else {
      this.errorMessage = res.message.length > 0 ? res.message : '加载收藏失败';
    }
  }

  private confirmDelete(item: FavoriteCommentItem): void {
    if (this.deletingId !== 0 || !AccountSession.isLoggedIn()) {
      return;
    }
    try {
      AlertDialog.show({
        title: '取消收藏',
        message: `确定从「我的收藏」中移除 #${item.commentId} 吗？`,
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: '取消',
          action: () => {}
        },
        secondaryButton: {
          value: '确认移除',
          fontColor: $r('app.color.accent'),
          action: () => {
            this.performDelete(item);
          }
        }
      });
    } catch (_e) {
      this.performDelete(item);
    }
  }

  private async performDelete(item: FavoriteCommentItem): Promise<void> {
    if (!AccountSession.isLoggedIn()) {
      return;
    }
    const epoch = AccountSession.getSessionEpoch();
    this.deletingId = item.id;
    const res = await AccountApi.deleteFavorite(item.id, item.commentId);
    if (epoch !== AccountSession.getSessionEpoch()) {
      this.deletingId = 0;
      return;
    }
    this.deletingId = 0;

    if (res.outcome === 'ok') {
      try {
        promptAction.showToast({ message: '已取消收藏', duration: 1800 });
      } catch (_e) {
        // ignore
      }
      await this.loadFavorites(this.page);
    } else if (res.outcome === 'unauthorized') {
      this.items = [];
      this.total = 0;
      try {
        promptAction.showToast({ message: res.message, duration: 2200 });
      } catch (_e) {
        // ignore
      }
    } else {
      try {
        promptAction.showToast({
          message: res.message.length > 0 ? res.message : '取消收藏失败，请重试',
          duration: 2400
        });
      } catch (_e) {
        // ignore
      }
    }
  }

  private plainSnippet(html: string): string {
    const clean = HtmlUtil.stripTags(html);
    return clean.length > 0 ? clean : '（含图片或媒体内容）';
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('我的收藏')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        if (this.accountEnabled && this.accountStatus === 'logged_in') {
          Text('刷新')
            .fontSize(14)
            .fontColor($r('app.color.accent'))
            .onClick(() => {
              this.loadFavorites(this.page);
            })
        } else {
          Text('  ')
            .fontSize(14)
        }
      }
      .width('100%')
      .height(56 + this.topInsetVp)
      .padding({ left: 16, right: 16, top: this.topInsetVp })
      .backgroundColor($r('app.color.card_background'))

      if (!this.accountEnabled) {
        Column({ space: 12 }) {
          Text(GATE_DISABLED_MESSAGE)
            .fontSize(15)
            .fontColor($r('app.color.primary_text'))
          Row({ space: 12 }) {
            Button('返回')
              .backgroundColor($r('app.color.divider'))
              .fontColor($r('app.color.primary_text'))
              .onClick(() => router.back())
            Button('前往设置')
              .backgroundColor($r('app.color.accent'))
              .fontColor(Color.White)
              .onClick(() => {
                router.replaceUrl({ url: 'pages/settings/SettingsPage' });
              })
          }
          .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else if (this.accountStatus !== 'logged_in' || this.accountUserId <= 0) {
        Column({ space: 12 }) {
          Text(this.errorMessage.length > 0 ? this.errorMessage : GATE_LOGIN_REQUIRED_MESSAGE)
            .fontSize(15)
            .fontColor($r('app.color.primary_text'))
            .textAlign(TextAlign.Center)
          Row({ space: 12 }) {
            Button('返回')
              .backgroundColor($r('app.color.divider'))
              .fontColor($r('app.color.primary_text'))
              .onClick(() => router.back())
            Button('去登录')
              .backgroundColor($r('app.color.accent'))
              .fontColor(Color.White)
              .onClick(() => {
                router.pushUrl({ url: 'pages/account/AccountLoginPage' });
              })
          }
          .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .padding(24)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column() {
          Row() {
            Text(`当前账号：${this.accountNickname.length > 0 ? this.accountNickname : `#${this.accountUserId}`}`)
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .layoutWeight(1)
            Text(`共 ${this.total} 条 · 第 ${this.page} 页`)
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 6 })

          if (this.loading && this.items.length === 0) {
            LoadingView({ tip: '加载我的收藏…' })
              .layoutWeight(1)
          } else if (this.errorMessage.length > 0 && this.items.length === 0) {
            EmptyView({
              message: this.errorMessage,
              actionText: '重试',
              onRetry: () => {
                this.loadFavorites(this.page);
              }
            })
              .layoutWeight(1)
          } else if (this.items.length === 0) {
            EmptyView({
              message: '暂无收藏内容',
              actionText: '刷新',
              onRetry: () => {
                this.loadFavorites(1);
              }
            })
              .layoutWeight(1)
          } else {
            if (this.errorMessage.length > 0) {
              Text(this.errorMessage)
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .width('100%')
                .padding({ left: 16, right: 16, bottom: 4 })
            }
            List({ space: 8 }) {
              ForEach(this.items, (item: FavoriteCommentItem) => {
                ListItem() {
                  Column({ space: 6 }) {
                    Row() {
                      Text(`#${item.commentId} · ${item.commentAuthor.length > 0 ? item.commentAuthor : '匿名'}`)
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.primary_text'))
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      if (item.postTitle.length > 0) {
                        Text(`@${item.postTitle}`)
                          .fontSize(11)
                          .fontColor($r('app.color.secondary_text'))
                      }
                    }
                    .width('100%')

                    Text(this.plainSnippet(item.commentContent))
                      .fontSize(14)
                      .fontColor($r('app.color.primary_text'))
                      .lineHeight(20)
                      .maxLines(5)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')

                    Row() {
                      Text(item.commentDate.length > 0 ? DateUtil.formatDisplay(item.commentDate) : '')
                        .fontSize(11)
                        .fontColor($r('app.color.secondary_text'))
                        .layoutWeight(1)
                      Text(this.deletingId === item.id ? '移除中…' : '取消收藏')
                        .fontSize(12)
                        .fontColor($r('app.color.accent'))
                        .padding({ left: 8, right: 4, top: 4, bottom: 4 })
                        .onClick(() => {
                          this.confirmDelete(item);
                        })
                    }
                    .width('100%')
                  }
                  .width('100%')
                  .padding(14)
                  .backgroundColor($r('app.color.card_background'))
                  .borderRadius(10)
                }
              }, (item: FavoriteCommentItem) => `fav-${this.accountUserId}-${item.id}-${item.commentId}`)

              ListItem() {
                Row({ space: 16 }) {
                  if (this.page > 1) {
                    Text('上一页')
                      .fontSize(13)
                      .fontColor($r('app.color.accent'))
                      .padding(8)
                      .onClick(() => {
                        this.loadFavorites(this.page - 1);
                      })
                  }
                  if (this.page * 20 < this.total) {
                    Text('下一页')
                      .fontSize(13)
                      .fontColor($r('app.color.accent'))
                      .padding(8)
                      .onClick(() => {
                        this.loadFavorites(this.page + 1);
                      })
                  }
                }
                .width('100%')
                .justifyContent(FlexAlign.Center)
                .padding({ top: 8, bottom: 24 })
              }
            }
            .width('100%')
            .layoutWeight(1)
            .padding({ left: 12, right: 12, top: 4 })
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
