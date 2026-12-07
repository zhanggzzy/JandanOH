type AccountAction = 'disabled' | 'login_required' | 'allowed';

export const ACCOUNT_ENABLE_NOTICE_TITLE: string = '开启账号功能？';
export const ACCOUNT_ENABLE_NOTICE_MESSAGE: string =
  '煎蛋在 jandan.net/app 列出的授权移动端只有安卓版、iOS 版和微信小程序。本应用是未获煎蛋授权的第三方客户端。\n\n' +
  '煎蛋提醒，请勿在未授权应用中输入账号、密码或其他敏感信息。煎蛋对这类应用的安全性、数据处理和服务不作保证，也不承担相关损失。' +
  '开发者和使用者依法承担相应责任。\n\n' +
  '本应用不收集、不存储密码，登录全程在煎蛋官方网页完成。';

export function resolveAccountAction(accountEnabled: boolean, isLoggedIn: boolean): AccountAction {
  if (!accountEnabled) {
    return 'disabled';
  }
  return isLoggedIn ? 'allowed' : 'login_required';
}

export function shouldAttachSessionCookie(
  accountEnabled: boolean, isLoggedIn: boolean, phase: string, url: string, logoutUrl: string
): boolean {
  if (phase === 'logout') {
    return url === logoutUrl;
  }
  return accountEnabled && (isLoggedIn || phase === 'login');
}
