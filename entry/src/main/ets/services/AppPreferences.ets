import preferences from '@ohos.data.preferences';
import { common } from '@kit.AbilityKit';
import { VoteStore } from './VoteStore';
import {
  DEFAULT_HOME_TABS,
  HOME_TAB_BEAUTY,
  homeTabsToJson,
  normalizeHomeTabs,
  parseHomeTabsJson
} from '../constants/HomeTabConfig';

const STORE_NAME: string = 'jandan_oh_prefs';
export const KEY_SHOW_BEAUTY: string = 'show_beauty';
export const KEY_NSFW_ENABLED: string = 'nsfw_enabled';
export const KEY_VOTED_MAP: string = 'voted_ids';
export const KEY_HOME_TABS: string = 'home_tabs';
export const KEY_ACCOUNT_ENABLED: string = 'account_enabled';
export const KEY_SESSION_OWNER_ID: string = 'account_session_owner_id';
export const KEY_SESSION_VOTED_MAP: string = 'account_session_voted_ids';

/** AppStorage keys（Index / Settings / Account 联动） */
export const STORAGE_SHOW_BEAUTY: string = 'pref_show_beauty';
export const STORAGE_NSFW_ENABLED: string = 'pref_nsfw_enabled';
/** 账号功能总开关，默认关闭；仅用户明确确认官方提示并保存后生效 */
export const STORAGE_ACCOUNT_ENABLED: string = 'pref_account_enabled';
/** JSON 字符串数组，如 ["hot","pic","news","duan"] */
export const STORAGE_HOME_TABS: string = 'pref_home_tabs';
/** 当前首页 Tab key（预取 / 回前台） */
export const STORAGE_CURRENT_TAB: string = 'pref_current_tab';
/** 状态栏高度（px），沉浸式顶栏 inset；UI 侧 px2vp */
export const STORAGE_STATUS_BAR_PX: string = 'ui_status_bar_px';
/** 底部导航指示条高度（px）；UI 侧 px2vp */
export const STORAGE_NAV_INDICATOR_PX: string = 'ui_nav_indicator_px';
/** 首页列表底部滚动留白高度（vp），供末尾透明占位；勿用 List.padding(bottom) 以免实心托盘 */
export const STORAGE_CONTENT_BOTTOM_PAD_VP: string = 'ui_content_bottom_pad_vp';

/**
 * Preferences 持久化：NSFW / 女装偏好 / 账号功能开关 + 历史 voted_ids + 会话级投票记录 + 首页底部标签
 * 注意：不存储任何账号密码、Cookie 或 Token。
 * EntryAbility.onCreate 中 init；组件内也可 ensureInit(getContext(this))
 */
export class AppPreferences {
  private static prefs: preferences.Preferences | null = null;
  private static initPromise: Promise<void> | null = null;

  static async init(context: common.Context): Promise<void> {
    if (AppPreferences.prefs !== null) {
      return;
    }
    if (AppPreferences.initPromise !== null) {
      await AppPreferences.initPromise;
      return;
    }
    AppPreferences.initPromise = AppPreferences.doInit(context);
    try {
      await AppPreferences.initPromise;
    } catch (e) {
      AppPreferences.initPromise = null;
      throw e as Error;
    }
  }

  private static async doInit(context: common.Context): Promise<void> {
    AppPreferences.prefs = await preferences.getPreferences(context, STORE_NAME);
    const showBeauty = (await AppPreferences.prefs.get(KEY_SHOW_BEAUTY, false)) as boolean;
    const nsfw = (await AppPreferences.prefs.get(KEY_NSFW_ENABLED, false)) as boolean;
    const accountEnabled = (await AppPreferences.prefs.get(KEY_ACCOUNT_ENABLED, false)) as boolean;
    const homeTabsRaw = (await AppPreferences.prefs.get(
      KEY_HOME_TABS,
      homeTabsToJson(DEFAULT_HOME_TABS)
    )) as string;
    const homeTabsJson = homeTabsToJson(parseHomeTabsJson(homeTabsRaw));
    const tabs = parseHomeTabsJson(homeTabsJson);
    let beautyOn = showBeauty;
    for (let i = 0; i < tabs.length; i++) {
      if (tabs[i] === HOME_TAB_BEAUTY) {
        beautyOn = true;
        break;
      }
    }
    AppStorage.setOrCreate(STORAGE_SHOW_BEAUTY, beautyOn);
    AppStorage.setOrCreate(STORAGE_NSFW_ENABLED, nsfw);
    AppStorage.setOrCreate(STORAGE_ACCOUNT_ENABLED, accountEnabled === true);
    if (accountEnabled === true && AppStorage.get<string>('account_status') === 'disabled') {
      AppStorage.setOrCreate('account_status', 'logged_out');
    }
    AppStorage.setOrCreate(STORAGE_HOME_TABS, homeTabsJson);
    const cur = AppStorage.get<string>(STORAGE_CURRENT_TAB);
    if (cur === undefined || cur.length === 0) {
      AppStorage.setOrCreate(STORAGE_CURRENT_TAB, tabs.length > 0 ? tabs[0] : DEFAULT_HOME_TABS[0]);
    }
    // 原地升级保留旧设备 voted_ids
    const votedRaw = (await AppPreferences.prefs.get(KEY_VOTED_MAP, '{}')) as string;
    VoteStore.loadFromJson(votedRaw);

    if (accountEnabled === true) {
      const ownerId = Number(await AppPreferences.prefs.get(KEY_SESSION_OWNER_ID, 0));
      const sessionVotedRaw = (await AppPreferences.prefs.get(KEY_SESSION_VOTED_MAP, '{}')) as string;
      VoteStore.loadSessionFromJson(ownerId, sessionVotedRaw);
    } else {
      VoteStore.loadSessionFromJson(0, '{}');
    }
  }

  static async ensureInit(context: common.Context): Promise<void> {
    await AppPreferences.init(context);
  }

  private static requirePrefs(): preferences.Preferences {
    if (AppPreferences.prefs === null) {
      throw new Error('AppPreferences 未初始化');
    }
    return AppPreferences.prefs;
  }

  static async setShowBeauty(value: boolean): Promise<void> {
    const p = AppPreferences.requirePrefs();
    await p.put(KEY_SHOW_BEAUTY, value);
    await p.flush();
    AppStorage.setOrCreate(STORAGE_SHOW_BEAUTY, value);
  }

  static async setNsfwEnabled(value: boolean): Promise<void> {
    const p = AppPreferences.requirePrefs();
    await p.put(KEY_NSFW_ENABLED, value);
    await p.flush();
    AppStorage.setOrCreate(STORAGE_NSFW_ENABLED, value);
  }

  static getAccountEnabled(): boolean {
    return AppStorage.get<boolean>(STORAGE_ACCOUNT_ENABLED) === true;
  }

  /**
   * 写入账号功能开关：先持久化并 flush 成功后再更新 AppStorage
   */
  static async setAccountEnabled(value: boolean): Promise<void> {
    const p = AppPreferences.requirePrefs();
    await p.put(KEY_ACCOUNT_ENABLED, value);
    await p.flush();
    AppStorage.setOrCreate(STORAGE_ACCOUNT_ENABLED, value);
  }

  static getHomeTabs(): string[] {
    const raw = AppStorage.get<string>(STORAGE_HOME_TABS);
    if (raw === undefined || raw.length === 0) {
      return DEFAULT_HOME_TABS.slice();
    }
    return parseHomeTabsJson(raw);
  }

  static async setHomeTabs(tabs: string[]): Promise<void> {
    const normalized = normalizeHomeTabs(tabs);
    const json = homeTabsToJson(normalized);
    let beautyOn = false;
    for (let i = 0; i < normalized.length; i++) {
      if (normalized[i] === HOME_TAB_BEAUTY) {
        beautyOn = true;
        break;
      }
    }
    const p = AppPreferences.requirePrefs();
    await p.put(KEY_HOME_TABS, json);
    await p.put(KEY_SHOW_BEAUTY, beautyOn);
    await p.flush();
    AppStorage.setOrCreate(STORAGE_HOME_TABS, json);
    AppStorage.setOrCreate(STORAGE_SHOW_BEAUTY, beautyOn);
  }

  static async persistVotedMap(): Promise<void> {
    if (AppPreferences.prefs === null) {
      return;
    }
    await AppPreferences.prefs.put(KEY_VOTED_MAP, VoteStore.toJson());
    await AppPreferences.prefs.flush();
  }

  static async persistSessionVotedMap(ownerId: number, rawJson: string): Promise<void> {
    if (AppPreferences.prefs === null) {
      return;
    }
    await AppPreferences.prefs.put(KEY_SESSION_OWNER_ID, ownerId);
    await AppPreferences.prefs.put(KEY_SESSION_VOTED_MAP, rawJson);
    await AppPreferences.prefs.flush();
  }
}
