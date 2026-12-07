import { webview } from '@kit.ArkWeb';
import { AppPreferences, STORAGE_ACCOUNT_ENABLED } from './AppPreferences';
import { AccountTransport } from './AccountTransport';
import { VoteStore } from './VoteStore';
import {
  ACCOUNT_API_GET_INFO,
  ACCOUNT_API_LOGOUT,
  MemberInfoParseResult,
  MemberUserInfo,
  parseMemberInfoResponse,
  SESSION_EXPIRED_MESSAGE
} from './AccountPolicy';

export type AccountStatus = 'disabled' | 'logged_out' | 'checking' | 'logged_in' | 'error';

export const STORAGE_ACCOUNT_STATUS: string = 'account_status';
export const STORAGE_ACCOUNT_USER_ID: string = 'account_user_id';
export const STORAGE_ACCOUNT_NICKNAME: string = 'account_nickname';
export const STORAGE_ACCOUNT_SESSION_EPOCH: string = 'account_session_epoch';
export const STORAGE_ACCOUNT_FAV_REVISION: string = 'account_fav_revision';
export const STORAGE_ACCOUNT_ERROR_MSG: string = 'account_error_msg';

/**
 * 账号会话与状态中心
 *
 * 职责：
 * - 维护开关态、受保护读确认后的登录态、单调递增 sessionEpoch（防迟到回调回填）
 * - 关闭开关时立即终止新请求、递增 epoch、清理本机 ArkWeb Cookie 与存储、清空会话投票与收藏态
 * - 退出登录时调用站方 /api/member/logout（尽力）并彻底清空本机会话，保持开关仍开启
 */
export class AccountSession {
  private static sessionEpoch: number = 1;
  private static currentUser: MemberUserInfo | null = null;
  private static favoritedCommentIds: Set<number> = new Set();

  static initDefaults(): void {
    AppStorage.setOrCreate(STORAGE_ACCOUNT_ENABLED, false);
    AppStorage.setOrCreate(STORAGE_ACCOUNT_STATUS, 'disabled');
    AppStorage.setOrCreate(STORAGE_ACCOUNT_USER_ID, 0);
    AppStorage.setOrCreate(STORAGE_ACCOUNT_NICKNAME, '');
    AppStorage.setOrCreate(STORAGE_ACCOUNT_SESSION_EPOCH, AccountSession.sessionEpoch);
    AppStorage.setOrCreate(STORAGE_ACCOUNT_FAV_REVISION, 0);
    AppStorage.setOrCreate(STORAGE_ACCOUNT_ERROR_MSG, '');
  }

  static isAccountEnabled(): boolean {
    return AppPreferences.getAccountEnabled();
  }

  static getStatus(): AccountStatus {
    if (!AccountSession.isAccountEnabled()) {
      return 'disabled';
    }
    const raw = AppStorage.get<string>(STORAGE_ACCOUNT_STATUS) ?? 'logged_out';
    if (
      raw === 'disabled' ||
      raw === 'logged_out' ||
      raw === 'checking' ||
      raw === 'logged_in' ||
      raw === 'error'
    ) {
      return raw;
    }
    return 'logged_out';
  }

  static isLoggedIn(): boolean {
    return (
      AccountSession.isAccountEnabled() &&
      AccountSession.getStatus() === 'logged_in' &&
      AccountSession.currentUser !== null &&
      AccountSession.currentUser.id > 0
    );
  }

  static getCurrentUser(): MemberUserInfo | null {
    return AccountSession.isLoggedIn() ? AccountSession.currentUser : null;
  }

  static getSessionEpoch(): number {
    return AccountSession.sessionEpoch;
  }

  static isCommentFavoritedInSession(commentId: number): boolean {
    if (!AccountSession.isLoggedIn()) {
      return false;
    }
    return AccountSession.favoritedCommentIds.has(commentId);
  }

  static markCommentFavoritedInSession(commentId: number, epoch: number): void {
    if (epoch !== AccountSession.sessionEpoch || !AccountSession.isLoggedIn()) {
      return;
    }
    AccountSession.favoritedCommentIds.add(commentId);
    AccountSession.bumpFavRevision();
  }

  static unmarkCommentFavoritedInSession(commentId: number, epoch: number): void {
    if (epoch !== AccountSession.sessionEpoch) {
      return;
    }
    AccountSession.favoritedCommentIds.delete(commentId);
    AccountSession.bumpFavRevision();
  }

  /**
   * 开启账号功能（必须已通过 SettingsPage 官方提示确认）：
   * 先写入持久化，再进入未登录态（不自动打开登录页）
   */
  static async enableAccountFeature(): Promise<void> {
    await AppPreferences.setAccountEnabled(true);
    AccountSession.currentUser = null;
    AccountSession.favoritedCommentIds.clear();
    AccountSession.bumpEpoch();
    AccountSession.publishState('logged_out', null, '');
  }

  /**
   * 关闭账号功能：
   * 1. 立即递增 epoch 并中止在途桥接请求（阻止迟到响应回填 UI）
   * 2. 清除本机 ArkWeb 会话、存储、内存态与会话投票记录
   * 3. 持久化关闭态
   */
  static async disableAccountFeature(): Promise<void> {
    AccountSession.bumpEpoch();
    AccountTransport.detachHost();
    await AccountSession.wipeLocalSessionData();
    await AppPreferences.setAccountEnabled(false);
    AccountSession.publishState('disabled', null, '');
  }

  /**
   * 用受保护读 GET /api/member/get_info 确认当前会话真实身份
   * - 绝不把“有 Cookie”或普通页面 200 当作已登录
   * - 网络超时或 5xx 进入可重试 error 态，不当作已登录，也不误删本机 Cookie
   */
  static async verifySession(): Promise<MemberInfoParseResult> {
    if (!AccountSession.isAccountEnabled()) {
      AccountSession.publishState('disabled', null, '');
      return {
        outcome: 'unauthorized',
        user: null,
        message: '账号功能未开启',
        errorCode: 0,
      };
    }

    const epoch = AccountSession.sessionEpoch;
    AccountSession.publishState('checking', AccountSession.currentUser, '');

    const raw = await AccountTransport.request('GET', ACCOUNT_API_GET_INFO);
    const parsed = parseMemberInfoResponse(raw);
    AccountTransport.recordSanitizedSummary(
      'GET',
      ACCOUNT_API_GET_INFO,
      raw.statusCode,
      parsed.outcome
    );

    // 若期间关闭了开关、退出了登录或触发了新会话轮次，彻底丢弃迟到响应
    if (epoch !== AccountSession.sessionEpoch || !AccountSession.isAccountEnabled()) {
      return {
        outcome: 'unauthorized',
        user: null,
        message: 'stale_session_callback_ignored',
        errorCode: 0,
      };
    }

    if (parsed.outcome === 'authenticated' && parsed.user !== null) {
      const prevUid = AccountSession.currentUser !== null ? AccountSession.currentUser.id : 0;
      AccountSession.currentUser = parsed.user;
      if (prevUid !== parsed.user.id) {
        AccountSession.favoritedCommentIds.clear();
        AccountSession.bumpFavRevision();
      }
      await VoteStore.bindSessionOwner(parsed.user.id);
      AccountSession.publishState('logged_in', parsed.user, '');
      return parsed;
    }

    if (parsed.outcome === 'unauthorized') {
      await AccountSession.handleSessionExpired(epoch, parsed.message);
      return parsed;
    }

    // 网络超时或服务端临时错误：保持未确认错误态并可重试
    AccountSession.currentUser = null;
    AccountSession.publishState('error', null, parsed.message);
    return parsed;
  }

  /**
   * 主动退出登录：尽力调用站方 /api/member/logout，随后无条件清理本机会话；开关保持开启
   */
  static async logout(): Promise<void> {
    if (AccountSession.isAccountEnabled()) {
      try {
        const raw = await AccountTransport.request('GET', ACCOUNT_API_LOGOUT);
        AccountTransport.recordSanitizedSummary(
          'GET',
          ACCOUNT_API_LOGOUT,
          raw.statusCode,
          raw.statusCode >= 200 && raw.statusCode < 300 ? 'logout_ok' : 'logout_fallback_local'
        );
      } catch (_e) {
        AccountTransport.recordSanitizedSummary('GET', ACCOUNT_API_LOGOUT, 0, 'logout_local_only');
      }
    }
    AccountSession.bumpEpoch();
    AccountTransport.abortAllPending('已退出登录');
    await AccountSession.wipeLocalSessionData();
    const nextStatus: AccountStatus = AccountSession.isAccountEnabled() ? 'logged_out' : 'disabled';
    AccountSession.publishState(nextStatus, null, '');
  }

  /**
   * 确认会话失效（401 / 403 / 登录跳转 / 失效业务码）：
   * 立即清空旧会话与收藏视图，回到未登录态（保持开关仍开启）
   */
  static async handleSessionExpired(expectedEpoch: number, reason: string = SESSION_EXPIRED_MESSAGE): Promise<void> {
    if (expectedEpoch !== AccountSession.sessionEpoch) {
      return;
    }
    AccountSession.bumpEpoch();
    await AccountSession.wipeLocalSessionData();
    const nextStatus: AccountStatus = AccountSession.isAccountEnabled() ? 'logged_out' : 'disabled';
    AccountSession.publishState(nextStatus, null, reason);
  }

  private static async wipeLocalSessionData(): Promise<void> {
    AccountSession.currentUser = null;
    AccountSession.favoritedCommentIds.clear();
    await VoteStore.clearSessionVotes();
    AccountSession.clearArkWebCookiesAndStorage();
    AccountSession.bumpFavRevision();
  }

  private static clearArkWebCookiesAndStorage(): void {
    try {
      webview.WebCookieManager.clearAllCookiesSync();
      webview.WebCookieManager.saveCookieAsync();
    } catch (_e) {
      // 某些预览器或未初始化 Web 内核时忽略
    }
    try {
      webview.WebStorage.deleteAllData();
    } catch (_e) {
      // ignore
    }
  }

  private static bumpEpoch(): void {
    AccountSession.sessionEpoch = AccountSession.sessionEpoch + 1;
    try {
      AppStorage.setOrCreate(STORAGE_ACCOUNT_SESSION_EPOCH, AccountSession.sessionEpoch);
    } catch (_e) {
      // ignore
    }
  }

  private static bumpFavRevision(): void {
    try {
      const prev = AppStorage.get<number>(STORAGE_ACCOUNT_FAV_REVISION) ?? 0;
      AppStorage.setOrCreate(STORAGE_ACCOUNT_FAV_REVISION, prev + 1);
    } catch (_e) {
      // ignore
    }
  }

  private static publishState(
    status: AccountStatus,
    user: MemberUserInfo | null,
    errorMsg: string
  ): void {
    try {
      AppStorage.setOrCreate(STORAGE_ACCOUNT_STATUS, status);
      AppStorage.setOrCreate(STORAGE_ACCOUNT_USER_ID, user !== null ? user.id : 0);
      AppStorage.setOrCreate(STORAGE_ACCOUNT_NICKNAME, user !== null ? user.nickname : '');
      AppStorage.setOrCreate(STORAGE_ACCOUNT_ERROR_MSG, errorMsg);
    } catch (_e) {
      // ignore
    }
  }
}
