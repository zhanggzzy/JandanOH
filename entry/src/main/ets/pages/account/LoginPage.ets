import router from '@ohos.router';
import { webview } from '@kit.ArkWeb';
import { promptAction } from '@kit.ArkUI';
import { LOGIN_PAGE_URL, SITE_ORIGIN } from '../../constants/Endpoints';
import { buildCookieHeader, isJandanCookieDomain, parseSessionCookies } from '../../services/AuthCookieParser';
import { AuthSession } from '../../services/AuthSession';
import { AppPreferences, STORAGE_ACCOUNT_ENABLED } from '../../services/AppPreferences';
import { AuthGuard } from '../../utils/AuthGuard';

@Entry
@Component
struct LoginPage {
  @StorageProp(STORAGE_ACCOUNT_ENABLED) @Watch('onAccountChanged') accountEnabled: boolean = false;
  @State private errorMessage: string = '';
  @State private checking: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  private timer: number = -1;
  private visible: boolean = false;
  private lastAttempt: string | null = null;
  private pageUrl: string = LOGIN_PAGE_URL;

  onPageShow(): void {
    this.visible = true;
    this.updatePolling();
  }

  onPageHide(): void {
    this.visible = false;
    this.updatePolling();
  }

  aboutToDisappear(): void {
    this.onPageHide();
    this.lastAttempt = null;
  }

  private onAccountChanged(): void {
    if (!this.accountEnabled) {
      this.lastAttempt = null;
      this.pageUrl = LOGIN_PAGE_URL;
      this.errorMessage = '';
    }
    this.updatePolling();
  }

  private updatePolling(): void {
    clearInterval(this.timer);
    this.timer = -1;
    if (this.visible && this.accountEnabled) {
      this.timer = setInterval(() => this.checkLogin(false), 1000);
    }
  }

  private async checkLogin(retry: boolean): Promise<void> {
    if (!this.visible || this.checking || !AppPreferences.isAccountEnabled()) {
      return;
    }
    let cookie: string;
    try {
      cookie = buildCookieHeader(parseSessionCookies(webview.WebCookieManager.fetchCookieSync(SITE_ORIGIN)));
    } catch (_e) {
      if (retry) {
        this.errorMessage = '暂时无法读取网页会话，请重试';
      }
      return;
    }
    const page = this.pageUrl.split(/[?#]/)[0];
    const leftLogin = isJandanCookieDomain(page) && page !== LOGIN_PAGE_URL && page !== `${LOGIN_PAGE_URL}/`;
    if (!retry && ((cookie.length === 0 && !leftLogin) || this.lastAttempt === cookie)) {
      return;
    }

    this.lastAttempt = cookie;
    this.checking = true;
    this.errorMessage = '';
    try {
      await AuthSession.completeWebLogin(cookie);
      if (this.visible && AppPreferences.isAccountEnabled()) {
        this.onPageHide();
        router.back();
        promptAction.showToast({ message: '登录成功' });
      }
    } catch (e) {
      this.errorMessage = (e as Error).message || '登录校验失败，请重试';
    } finally {
      this.checking = false;
    }
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text(this.accountEnabled ? '登录煎蛋账号' : '账号功能')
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
      } else {
        if (this.checking) {
          Text('正在校验登录状态…')
            .padding(12)
        } else if (this.errorMessage.length > 0) {
          Row({ space: 8 }) {
            Text(this.errorMessage)
              .layoutWeight(1)
              .fontColor($r('app.color.primary_text'))
            Button('重试')
              .onClick(() => this.checkLogin(true))
          }
          .width('100%')
          .padding(12)
        }

        Web({ src: LOGIN_PAGE_URL, controller: this.controller })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .onLoadIntercept((event) => event.data.isMainFrame() && !isJandanCookieDomain(event.data.getRequestUrl()))
          .onNavigationEntryCommitted((event) => {
            if (event.isMainFrame) {
              this.pageUrl = event.url;
              this.checkLogin(false);
            }
          })
          .onPageEnd((event) => {
            if (event && isJandanCookieDomain(event.url)) {
              this.pageUrl = event.url;
              this.checkLogin(false);
            }
          })
          .layoutWeight(1)
          .width('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
