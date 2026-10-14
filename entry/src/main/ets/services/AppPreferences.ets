import preferences from '@ohos.data.preferences';
import { common } from '@kit.AbilityKit';
import { VoteStore } from './VoteStore';

const STORE_NAME: string = 'jandan_oh_prefs';
export const KEY_SHOW_BEAUTY: string = 'show_beauty';
export const KEY_NSFW_ENABLED: string = 'nsfw_enabled';
export const KEY_VOTED_MAP: string = 'voted_ids';

/** AppStorage keys（Index / Settings 联动） */
export const STORAGE_SHOW_BEAUTY: string = 'pref_show_beauty';
export const STORAGE_NSFW_ENABLED: string = 'pref_nsfw_enabled';

/**
 * Preferences 持久化：NSFW / 女装开关 + 已投票 id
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
    await AppPreferences.initPromise;
  }

  private static async doInit(context: common.Context): Promise<void> {
    AppPreferences.prefs = await preferences.getPreferences(context, STORE_NAME);
    const showBeauty = (await AppPreferences.prefs.get(KEY_SHOW_BEAUTY, false)) as boolean;
    const nsfw = (await AppPreferences.prefs.get(KEY_NSFW_ENABLED, false)) as boolean;
    AppStorage.setOrCreate(STORAGE_SHOW_BEAUTY, showBeauty);
    AppStorage.setOrCreate(STORAGE_NSFW_ENABLED, nsfw);
    const votedRaw = (await AppPreferences.prefs.get(KEY_VOTED_MAP, '{}')) as string;
    VoteStore.loadFromJson(votedRaw);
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

  static async persistVotedMap(): Promise<void> {
    if (AppPreferences.prefs === null) {
      return;
    }
    await AppPreferences.prefs.put(KEY_VOTED_MAP, VoteStore.toJson());
    await AppPreferences.prefs.flush();
  }
}
