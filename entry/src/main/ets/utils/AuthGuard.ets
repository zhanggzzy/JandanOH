import router from '@ohos.router';
import { promptAction } from '@kit.ArkUI';
import { AppPreferences } from '../services/AppPreferences';
import { AuthSession } from '../services/AuthSession';
import { resolveAccountAction } from '../services/AccountGate';

export class AuthGuard {
  static requireLogin(actionLabel: string): boolean {
    const action = resolveAccountAction(AppPreferences.isAccountEnabled(), AuthSession.isLoggedIn());
    if (action === 'allowed') {
      return true;
    }
    if (action === 'disabled') {
      AuthGuard.promptAccountDisabled();
    } else {
      AuthGuard.promptLoginDialog(`登录煎蛋账号后可进行${actionLabel}`);
    }
    return false;
  }

  static promptLoginDialog(reason: string): void {
    if (!AppPreferences.isAccountEnabled()) {
      AuthGuard.promptAccountDisabled();
      return;
    }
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

  private static promptAccountDisabled(): void {
    AlertDialog.show({
      title: '账号功能未开启',
      message: '请前往设置开启账号功能',
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '去设置',
        action: () => AuthGuard.openSettings()
      }
    });
  }

  static openSettings(): void {
    router.pushUrl({ url: 'pages/settings/SettingsPage' }, router.RouterMode.Single).catch(() => {
      promptAction.showToast({ message: '无法打开设置，请重试' });
    });
  }

  static openLogin(): void {
    if (!AppPreferences.isAccountEnabled()) {
      AuthGuard.openSettings();
      return;
    }
    router.pushUrl({ url: 'pages/account/LoginPage' }, router.RouterMode.Single).catch(() => {
      promptAction.showToast({ message: '无法打开登录页，请重试' });
    });
  }
}
