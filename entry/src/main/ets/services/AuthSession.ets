import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { memberInfoUrl, memberLogoutUrl, SITE_API } from '../constants/Endpoints';
import { MemberInfo } from '../models/MemberInfo';
import { buildCookieHeader, isJandanCookieDomain, parseSessionCookies } from './AuthCookieParser';
import { AuthStorage } from './AuthStorage';
import { AppPreferences } from './AppPreferences';
import { shouldAttachSessionCookie } from './AccountGate';
import { AuthRequiredError } from './HttpClient';
import { JandanApi } from './JandanApi';

export const STORAGE_AUTH_LOGGED_IN: string = 'auth_logged_in';
export const STORAGE_AUTH_NICKNAME: string = 'auth_nickname';
export const STORAGE_AUTH_UID: string = 'auth_uid';

interface StoredSession {
  cookies: string;
  member: MemberInfo;
}

export class AuthSession {
  private static storage: AuthStorage | null = null;
  private static operations: Promise<void> = Promise.resolve();
  private static cookies: string = '';
  private static pendingCookies: string = '';
  private static member: MemberInfo = new MemberInfo();
  private static phase: string = '';
  private static revision: number = 0;

  static init(context: common.Context): Promise<void> {
    if (!AppPreferences.isAccountEnabled() || AuthSession.storage !== null) {
      return AuthSession.operations;
    }
    const storage = new AuthStorage(context);
    AuthSession.storage = storage;
    let restoredRevision = -1;
    return AuthSession.enqueue(async () => {
      const raw = await storage.load();
      if (raw.length === 0 || !AppPreferences.isAccountEnabled()) {
        return;
      }
      try {
        const saved = JSON.parse(raw) as StoredSession;
        const cookies = parseSessionCookies(saved.cookies);
        const member = MemberInfo.fromJson(saved.member);
        if (cookies['egg_auth'] && member.id > 0) {
          AuthSession.cookies = buildCookieHeader(cookies);
          AuthSession.revision++;
          AuthSession.setMember(member);
          restoredRevision = AuthSession.revision;
        }
      } catch (_e) {
        // Ignore unreadable stored data without logging it.
      }
    }).then(() => {
      if (restoredRevision === AuthSession.revision && AuthSession.isLoggedIn()) {
        AuthSession.refreshMember(restoredRevision);
      }
    });
  }

  private static async refreshMember(revision: number): Promise<void> {
    try {
      const member = await JandanApi.fetchMemberInfo();
      if (AuthSession.revision === revision && AuthSession.isLoggedIn()) {
        AuthSession.setMember(member);
      }
    } catch (_e) {
      // HTTP 403 is handled by HttpClient. Keep the cache on transient failures.
    }
  }

  static isLoggedIn(): boolean {
    return AppPreferences.isAccountEnabled() && AuthSession.phase.length === 0 && AuthSession.member.id > 0;
  }

  static getRevision(): number {
    return AuthSession.revision;
  }

  static canRequest(url: string): boolean {
    if (url === memberLogoutUrl() && AuthSession.phase === 'logout') {
      return true;
    }
    return !url.startsWith(`${SITE_API}/member/`) || AppPreferences.isAccountEnabled();
  }

  static getCookieHeaderForUrl(url: string): string {
    if (!isJandanCookieDomain(url) || !shouldAttachSessionCookie(
      AppPreferences.isAccountEnabled(), AuthSession.isLoggedIn(), AuthSession.phase, url, memberLogoutUrl()
    )) {
      return '';
    }
    if (AuthSession.phase === 'login') {
      return url === memberInfoUrl() ? AuthSession.pendingCookies : '';
    }
    return AuthSession.cookies;
  }

  static prepareFreshOnEnable(context: common.Context): Promise<void> {
    return AuthSession.enqueue(async () => {
      AuthSession.storage = AuthSession.storage ?? new AuthStorage(context);
      AuthSession.phase = 'clearing';
      try {
        await AuthSession.clearLocal();
      } finally {
        AuthSession.phase = '';
      }
    });
  }

  static completeWebLogin(rawCookieString: string): Promise<void> {
    const revision = AuthSession.revision;
    return AuthSession.enqueue(async () => {
      if (!AppPreferences.isAccountEnabled()) {
        throw new Error('账号功能未开启');
      }
      if (AuthSession.revision !== revision) {
        throw new Error('登录状态已变更，请重试');
      }
      const storage = AuthSession.storage;
      if (storage === null) {
        throw new Error('登录服务尚未就绪，请重试');
      }
      const cookies = parseSessionCookies(rawCookieString);
      if (!cookies['egg_auth'] && !cookies['egg_login_uid']) {
        throw new Error('尚未取得登录会话，请在网页完成登录后重试');
      }

      AuthSession.phase = 'login';
      AuthSession.pendingCookies = buildCookieHeader(cookies);
      try {
        const member = await JandanApi.fetchMemberInfo();
        if (!cookies['egg_auth']) {
          throw new Error('无法读取 HttpOnly 登录凭证，请重试');
        }
        const saved: StoredSession = { cookies: AuthSession.pendingCookies, member: member };
        try {
          await storage.save(JSON.stringify(saved));
        } catch (_e) {
          throw new Error('无法保存登录状态，请重试');
        }
        AuthSession.cookies = saved.cookies;
        AuthSession.revision++;
        AuthSession.setMember(member);
      } catch (e) {
        if (e instanceof AuthRequiredError && cookies['egg_login_uid'] && !cookies['egg_auth']) {
          throw new Error('无法读取 HttpOnly 登录凭证，请重试');
        }
        throw e;
      } finally {
        AuthSession.pendingCookies = '';
        AuthSession.phase = '';
      }
    });
  }

  static logout(): Promise<void> {
    return AuthSession.enqueue(async () => {
      if (!AppPreferences.isAccountEnabled()) {
        return;
      }
      AuthSession.phase = 'logout';
      try {
        try {
          await JandanApi.logoutMember();
        } catch (_e) {
          hilog.warn(0x0000, 'JandanOH', '远端退出请求失败，继续清理本地会话');
        }
        await AuthSession.clearLocal();
      } finally {
        AuthSession.phase = '';
      }
    });
  }

  static async handleUnauthorized(revision: number, sentCookie: boolean): Promise<void> {
    // Login and logout own their 403 handling. Ignore replies from older sessions.
    if (!sentCookie || revision !== AuthSession.revision || !AuthSession.isLoggedIn()) {
      return;
    }
    await AuthSession.enqueue(async () => {
      if (revision !== AuthSession.revision || !AuthSession.isLoggedIn()) {
        return;
      }
      AuthSession.phase = 'clearing';
      try {
        await AuthSession.clearLocal();
      } catch (_e) {
        hilog.warn(0x0000, 'JandanOH', '失效会话的本地清理未完整完成');
      } finally {
        AuthSession.phase = '';
      }
    });
  }

  private static async clearLocal(): Promise<void> {
    let webCleared = false;
    try {
      // A restored session can expire before this process has created a Web component.
      webview.WebviewController.initializeWebEngine();
      webview.WebCookieManager.clearAllCookiesSync();
      await webview.WebCookieManager.saveCookieAsync();
      webCleared = true;
    } catch (_e) {
      hilog.warn(0x0000, 'JandanOH', '网页会话清理失败');
    }
    try {
      await AuthSession.storage?.clear();
    } catch (_e) {
      throw new Error('本地登录记录清理失败，请重试');
    } finally {
      AuthSession.cookies = '';
      AuthSession.pendingCookies = '';
      AuthSession.revision++;
      AuthSession.setMember(new MemberInfo());
    }
    if (!webCleared) {
      throw new Error('网页会话清理失败，请重试');
    }
  }

  private static enqueue(operation: () => Promise<void>): Promise<void> {
    const result = AuthSession.operations.then(operation);
    AuthSession.operations = result.catch(() => {});
    return result;
  }

  private static setMember(member: MemberInfo): void {
    AuthSession.member = member;
    AppStorage.setOrCreate(STORAGE_AUTH_NICKNAME, member.nickname);
    AppStorage.setOrCreate(STORAGE_AUTH_UID, member.id);
    AppStorage.setOrCreate(STORAGE_AUTH_LOGGED_IN, member.id > 0);
  }
}
