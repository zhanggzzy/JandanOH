import router from '@ohos.router';
import { STORAGE_ACCOUNT_ENABLED } from '../../services/AppPreferences';
import { FavoriteItem } from '../../models/FavoriteItem';
import { AuthSession, STORAGE_AUTH_LOGGED_IN } from '../../services/AuthSession';
import { AuthRequiredError } from '../../services/HttpClient';
import { JandanApi } from '../../services/JandanApi';
import { AuthGuard } from '../../utils/AuthGuard';
import { DateUtil } from '../../utils/DateUtil';
import { HtmlUtil } from '../../utils/HtmlUtil';

@Entry
@Component
struct FavoritesPage {
  @StorageProp(STORAGE_ACCOUNT_ENABLED) @Watch('onAuthChanged') accountEnabled: boolean = false;
  @StorageProp(STORAGE_AUTH_LOGGED_IN) @Watch('onAuthChanged') loggedIn: boolean = false;
  @State private items: FavoriteItem[] = [];
  @State private more: boolean = true;
  @State private loading: boolean = false;
  @State private deletingId: number = 0;
  @State private errorMessage: string = '';
  private nextPage: number = 1;
  private visible: boolean = false;

  onPageShow(): void {
    this.visible = true;
    if (this.accountEnabled && this.loggedIn && this.nextPage === 1) {
      this.loadNextPage();
    }
  }

  onPageHide(): void {
    this.visible = false;
  }

  private onAuthChanged(): void {
    this.resetList();
    if (this.visible && this.accountEnabled && this.loggedIn) {
      this.loadNextPage();
    }
  }

  private resetList(): void {
    this.items = [];
    this.nextPage = 1;
    this.more = true;
    this.loading = false;
    this.deletingId = 0;
    this.errorMessage = '';
  }

  private showError(error: Error, fallback: string): void {
    if (error instanceof AuthRequiredError) {
      if (this.visible && !AuthSession.isLoggedIn()) {
        AuthGuard.promptLoginDialog(error.message);
      }
    } else {
      this.errorMessage = error.message || fallback;
    }
  }

  private async loadNextPage(): Promise<void> {
    if (!AuthSession.isLoggedIn() || this.loading || !this.more || this.deletingId !== 0) {
      return;
    }
    const revision = AuthSession.getRevision();
    this.loading = true;
    this.errorMessage = '';
    try {
      const result = await JandanApi.fetchFavorites(this.nextPage);
      if (AuthSession.getRevision() !== revision) {
        return;
      }
      const ids = new Set<number>(this.items.map((item: FavoriteItem) => item.id));
      const items = this.items.slice();
      for (const item of result.list) {
        if (!ids.has(item.id)) {
          items.push(item);
          ids.add(item.id);
        }
      }
      this.items = items;
      this.more = result.list.length > 0 && this.nextPage * 20 < result.total;
      this.nextPage++;
    } catch (e) {
      if (AuthSession.getRevision() === revision || e instanceof AuthRequiredError) {
        this.showError(e as Error, '读取收藏失败');
      }
    } finally {
      if (AuthSession.getRevision() === revision) {
        this.loading = false;
      }
    }
  }

  private confirmDelete(item: FavoriteItem): void {
    AlertDialog.show({
      title: '取消收藏？',
      message: '将从你的收藏列表中移除此条目。',
      primaryButton: { value: '保留', action: () => {} },
      secondaryButton: { value: '取消收藏', action: () => this.removeFavorite(item) }
    });
  }

  private async removeFavorite(item: FavoriteItem): Promise<void> {
    if (!AuthSession.isLoggedIn() || this.loading || this.deletingId !== 0) {
      return;
    }
    const revision = AuthSession.getRevision();
    this.deletingId = item.id;
    this.errorMessage = '';
    try {
      await JandanApi.deleteFavorite(item.id);
      if (AuthSession.getRevision() === revision) {
        this.resetList();
        await this.loadNextPage();
      }
    } catch (e) {
      if (AuthSession.getRevision() === revision || e instanceof AuthRequiredError) {
        this.showError(e as Error, '取消收藏失败');
      }
    } finally {
      if (AuthSession.getRevision() === revision) {
        this.deletingId = 0;
      }
    }
  }

  @Builder
  FavoriteRow(item: FavoriteItem) {
    Column({ space: 6 }) {
      Text(item.comment_author || '匿名')
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.primary_text'))
      Text(`${item.post_title}  ${DateUtil.formatDisplay(item.comment_date)}`)
        .fontSize(12)
        .fontColor($r('app.color.secondary_text'))
      Text(HtmlUtil.stripTags(item.comment_content))
        .fontSize(15)
        .lineHeight(22)
        .fontColor($r('app.color.primary_text'))
      Button(this.deletingId === item.id ? '正在取消…' : '取消收藏')
        .enabled(!this.loading && this.deletingId === 0)
        .onClick(() => this.confirmDelete(item))
    }
    .width('100%')
    .padding(14)
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(8)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text(this.accountEnabled ? '我的收藏' : '账号功能')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.card_background'))

      if (!this.accountEnabled) {
        Text('账号功能未开启')
          .margin({ top: 32, bottom: 12 })
        Button('前往设置')
          .onClick(() => AuthGuard.openSettings())
      } else if (!this.loggedIn) {
        Text('登录后可以查看我的收藏')
          .margin({ top: 32, bottom: 12 })
        Button('去登录')
          .onClick(() => AuthGuard.openLogin())
      } else {
        if (this.errorMessage.length > 0) {
          Text(this.errorMessage)
            .width('100%')
            .padding(12)
        }
        List({ space: 10 }) {
          ForEach(this.items, (item: FavoriteItem) => {
            ListItem() {
              this.FavoriteRow(item)
            }
          }, (item: FavoriteItem) => String(item.id))
          if (this.loading) {
            ListItem() {
              Text('正在加载收藏…').padding(12)
            }
          } else if (this.more) {
            ListItem() {
              Button(this.errorMessage.length > 0 ? '重试加载' : '加载更多')
                .width('100%')
                .enabled(this.deletingId === 0)
                .onClick(() => this.loadNextPage())
            }
          } else if (this.items.length === 0) {
            ListItem() {
              Text('暂无收藏').padding(12)
            }
          }
        }
        .layoutWeight(1)
        .width('100%')
        .padding(12)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
