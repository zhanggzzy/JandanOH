import router from '@ohos.router';
import { promptAction } from '@kit.ArkUI';
import { AccountGateResult } from './AccountPolicy';

/**
 * 统一账号门禁交互：
 * - 关态：仅提示“请在设置中开启账号功能”并提供去设置入口，绝不展示登录入口
 * - 已开未登录：提示“请先登录煎蛋账号”并提供去官方登录页入口，不自动重放原操作
 */
export function showAccountGatePrompt(gate: AccountGateResult): void {
  if (gate.decision === 'allowed') {
    return;
  }
  const isDisabled = gate.decision === 'disabled';
  const title = isDisabled ? '账号功能未开启' : '需要登录煎蛋账号';
  const actionLabel = isDisabled ? '去设置' : '去登录';
  const targetRoute = isDisabled ? 'pages/settings/SettingsPage' : 'pages/account/AccountLoginPage';
  try {
    AlertDialog.show({
      title: title,
      message: gate.message,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: actionLabel,
        fontColor: $r('app.color.accent'),
        action: () => {
          router.pushUrl({ url: targetRoute });
        }
      }
    });
  } catch (_e) {
    try {
      promptAction.showToast({ message: gate.message, duration: 2200 });
    } catch (_e2) {
      // ignore
    }
  }
}
