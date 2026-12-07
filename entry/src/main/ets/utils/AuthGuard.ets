import router from '@ohos.router';
import { promptAction } from '@kit.ArkUI';
import { AuthSession } from '../services/AuthSession';

export class AuthGuard {
  static requireLogin(actionLabel: string): boolean {
    if (AuthSession.isLoggedIn()) {
      return true;
    }
    AuthGuard.promptLoginDialog(`登录煎蛋账号后可进行${actionLabel}`);
    return false;
  }

  static promptLoginDialog(reason: string): void {
    AlertDialog.show({
      title: '需要登录',
      message: reason,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '去登录',
        action: () => AuthGuard.openLogin()
      }
    });
  }

  static openLogin(): void {
    router.pushUrl({ url: 'pages/account/LoginPage' }, router.RouterMode.Single).catch(() => {
      promptAction.showToast({ message: '无法打开登录页，请重试' });
    });
  }
}
