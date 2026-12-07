import router from '@ohos.router';
import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_ACCOUNT_ENABLED,
  STORAGE_STATUS_BAR_PX
} from '../../services/AppPreferences';
import {
  ACCOUNT_LOGIN_URL,
  GATE_DISABLED_MESSAGE,
  isLoginRedirectTarget,
  validateAccountNavigationUrl
} from '../../services/AccountPolicy';
import {
  AccountSession,
  STORAGE_ACCOUNT_ERROR_MSG,
  STORAGE_ACCOUNT_STATUS
} from '../../services/AccountSession';
import { AccountTransport } from '../../services/AccountTransport';

/**
 * 煎蛋官方网页登录页（https://jandan.net/member/login）
 *
 * 安全约束：
 * - 路由守卫：账号开关关闭时绝不挂载 WebView、不发任何账号请求，仅引导前往设置
 * - 凭据仅由官方网页处理：本页禁用应用 JS 桥（无 javaScriptProxy）、禁用表单读取（无 runJavaScript）、不记录凭据日志
 * - 拒绝跨源及 HTTP 降级主帧跳转
 * - 仅以受保护读 GET /api/member/get_info 成功判定登录态
 */
@Entry
@Component
struct AccountLoginPage {
  @StorageProp(STORAGE_ACCOUNT_ENABLED) accountEnabled: boolean = false;
  @StorageProp(STORAGE_ACCOUNT_STATUS) accountStatus: string = 'disabled';
  @StorageProp(STORAGE_ACCOUNT_ERROR_MSG) accountErrorMsg: string = '';
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;

  @State private topInsetVp: number = 0;
  @State private checking: boolean = false;
  @State private bannerMessage: string = '';

  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
    this.syncTopInset();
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

  private async verifyAfterLogin(): Promise<void> {
    if (!this.accountEnabled || this.checking) {
      return;
    }
    this.checking = true;
    this.bannerMessage = '';
    try {
      const res = await AccountSession.verifySession();
      if (res.outcome === 'authenticated' && res.user !== null) {
        try {
          promptAction.showToast({
            message: `已登录：${res.user.nickname.length > 0 ? res.user.nickname : `#${res.user.id}`}`,
            duration: 2000
          });
        } catch (_e) {
          // ignore
        }
        router.back();
      } else if (res.outcome === 'error') {
        this.bannerMessage = res.message.length > 0 ? res.message : '校验登录状态失败，请重试';
      } else {
        this.bannerMessage = '尚未检测到已登录会话，请在官方页完成登录后再试';
      }
    } finally {
      this.checking = false;
    }
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('官方登录')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        if (this.accountEnabled) {
          Text(this.checking ? '校验中…' : '确认登录')
            .fontSize(14)
            .fontColor($r('app.color.accent'))
            .onClick(() => {
              this.verifyAfterLogin();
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
            .textAlign(TextAlign.Center)
          Text('当前未开启账号功能，已阻止打开登录页面。')
            .fontSize(12)
            .fontColor($r('app.color.secondary_text'))
            .textAlign(TextAlign.Center)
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
        .padding(24)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column() {
          Text('您正在访问煎蛋官方网站 https://jandan.net/member/login。本应用不收集、不读取、不存储账号与密码。')
            .fontSize(11)
            .fontColor($r('app.color.secondary_text'))
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.page_background'))

          if (this.bannerMessage.length > 0) {
            Row({ space: 8 }) {
              Text(this.bannerMessage)
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .layoutWeight(1)
              Text('重试')
                .fontSize(12)
                .fontColor($r('app.color.accent'))
                .fontWeight(FontWeight.Medium)
                .onClick(() => {
                  this.verifyAfterLogin();
                })
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor('#FFF3F0')
          }

          Web({ src: ACCOUNT_LOGIN_URL, controller: this.controller })
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .layoutWeight(1)
            .width('100%')
            .backgroundColor(Color.White)
            .onLoadIntercept((event) => {
              if (!event || !event.data) {
                return false;
              }
              const reqUrl = event.data.getRequestUrl();
              if (!event.data.isMainFrame()) {
                return false;
              }
              const check = validateAccountNavigationUrl(reqUrl);
              if (!check.allowed) {
                AccountTransport.recordSanitizedSummary('NAV', reqUrl, 0, check.reason);
                this.bannerMessage = `已拦截非安全跳转（${check.reason}），仅允许访问 https://jandan.net`;
                return true;
              }
              return false;
            })
            .onPageEnd((event) => {
              const currentUrl = event ? event.url : '';
              const check = validateAccountNavigationUrl(currentUrl);
              if (check.allowed && !isLoginRedirectTarget(currentUrl)) {
                // 站方登录成功后通常会从 /member/login 跳转到 /member 或其他同源页；通过受保护读确认身份
                this.verifyAfterLogin();
              }
            })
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
