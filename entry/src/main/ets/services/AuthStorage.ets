import preferences from '@ohos.data.preferences';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { asset } from '@kit.AssetStoreKit';
import { BusinessError } from '@kit.BasicServicesKit';

const STORE_AUTH_NAME: string = 'jandan_oh_auth';
const SESSION_KEY: string = 'session';
const SIGNED_OUT: string = 'signed_out';
const SESSION_ALIAS: string = 'jandan_oh_auth_session';

export class AuthStorage {
  private context: common.Context;

  constructor(context: common.Context) {
    this.context = context;
  }

  private assetQuery(): asset.AssetMap {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto(SESSION_ALIAS));
    return query;
  }

  private async preferencesStore(): Promise<preferences.Preferences> {
    return preferences.getPreferences(this.context, STORE_AUTH_NAME);
  }

  private async writeAsset(data: string): Promise<void> {
    const attributes = this.assetQuery();
    attributes.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(data));
    // 原子覆盖同一 alias，避免更新时先删除已有的会话。
    attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    await asset.add(attributes);
  }

  async save(data: string): Promise<void> {
    const store = await this.preferencesStore();
    const fallback = await store.get(SESSION_KEY, '') as string;
    try {
      await this.writeAsset(data);
    } catch (_e) {
      await store.put(SESSION_KEY, data);
      await store.flush();
      return;
    }
    if (fallback.length > 0) {
      await store.delete(SESSION_KEY);
      await store.flush();
    }
  }

  async load(): Promise<string> {
    // 降级写入或退出可能发生在 Asset Store 临时不可用时，优先处理该记录。
    const store = await this.preferencesStore();
    const fallback = await store.get(SESSION_KEY, '') as string;
    if (fallback.length > 0) {
      return fallback === SIGNED_OUT ? '' : fallback;
    }
    try {
      const query = this.assetQuery();
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const results = await asset.query(query);
      const secret = results[0]?.get(asset.Tag.SECRET);
      if (secret instanceof Uint8Array) {
        return util.TextDecoder.create('utf-8').decodeToString(secret);
      }
    } catch (_e) {
      // 无已存资产或当前系统不支持 Asset Store。
    }
    return '';
  }

  async clear(): Promise<void> {
    let removedAsset = true;
    try {
      await asset.remove(this.assetQuery());
    } catch (e) {
      removedAsset = (e as BusinessError).code === asset.ErrorCode.NOT_FOUND;
    }

    const store = await this.preferencesStore();
    if (removedAsset) {
      await store.delete(SESSION_KEY);
    } else {
      // 阻止一度不可访问的旧资产在下一次启动时恢复。
      await store.put(SESSION_KEY, SIGNED_OUT);
    }
    await store.flush();
  }
}
