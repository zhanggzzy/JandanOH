import { webview } from '@kit.ArkWeb';
import {
  ACCOUNT_BRIDGE_URL,
  validateAccountNavigationUrl
} from '../services/AccountPolicy';
import { AccountTransport } from '../services/AccountTransport';
import { AccountSession } from '../services/AccountSession';

class AccountBridgeProxyObject {
  onResult(requestId: string, payloadJson: string): void {
    AccountTransport.handleBridgeCallback(requestId, payloadJson);
  }
}

/**
 * 专用隐藏同源 ArkWeb 桥接宿主：
 * - 仅在账号开关开启时挂载，关闭时不挂载、不发任何账号请求
 * - 严格限制主帧仅停留在 https://jandan.net，拒绝跨源与 HTTP 降级跳转
 * - 仅暴露单向结果回调 __jandanBridge.onResult，不接触登录页表单或凭据
 */
@Component
export struct AccountWebBridgeHost {
  private controller: webview.WebviewController = new webview.WebviewController();
  private proxyObj: AccountBridgeProxyObject = new AccountBridgeProxyObject();
  private verifiedOnce: boolean = false;

  aboutToAppear(): void {
    this.verifiedOnce = false;
    AccountTransport.attachHost(this.controller);
  }

  aboutToDisappear(): void {
    AccountTransport.detachHost();
  }

  build() {
    Web({ src: ACCOUNT_BRIDGE_URL, controller: this.controller })
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .javaScriptProxy({
        object: this.proxyObj,
        name: '__jandanBridge',
        methodList: ['onResult'],
        controller: this.controller,
      })
      .onLoadIntercept((event) => {
        if (!event || !event.data) {
          return false;
        }
        const reqUrl = event.data.getRequestUrl();
        const isMain = event.data.isMainFrame();
        if (!isMain) {
          return false;
        }
        const check = validateAccountNavigationUrl(reqUrl);
        if (!check.allowed) {
          AccountTransport.recordSanitizedSummary('NAV', reqUrl, 0, check.reason);
          return true;
        }
        return false;
      })
      .onPageEnd((event) => {
        const loadedUrl = event ? event.url : '';
        const check = validateAccountNavigationUrl(loadedUrl);
        if (!check.allowed) {
          return;
        }
        AccountTransport.markHostReady(loadedUrl);
        if (!this.verifiedOnce && AccountSession.isAccountEnabled()) {
          this.verifiedOnce = true;
          AccountSession.verifySession().catch(() => {});
        }
      })
      .width(1)
      .height(1)
      .opacity(0)
      .hitTestBehavior(HitTestMode.None)
  }
}
