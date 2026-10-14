import { AppPreferences } from './AppPreferences';

export type LikeType = 'pos' | 'neg';
export type VoteDataType = 'comment' | 'tucao';

/**
 * 本地已投票记录（防重复点击）。key = `${dataType}:${commentId}` → pos|neg
 */
export class VoteStore {
  private static map: Map<string, string> = new Map();

  static makeKey(commentId: number, dataType: string): string {
    return `${dataType}:${commentId}`;
  }

  static loadFromJson(raw: string): void {
    VoteStore.map.clear();
    try {
      const obj = JSON.parse(raw) as Record<string, string>;
      const keys = Object.keys(obj);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const v = obj[k];
        if (v === 'pos' || v === 'neg') {
          VoteStore.map.set(k, v);
        }
      }
    } catch (_e) {
      VoteStore.map.clear();
    }
  }

  static toJson(): string {
    const obj: Record<string, string> = {};
    VoteStore.map.forEach((v: string, k: string) => {
      obj[k] = v;
    });
    return JSON.stringify(obj);
  }

  static hasVoted(commentId: number, dataType: string): boolean {
    return VoteStore.map.has(VoteStore.makeKey(commentId, dataType));
  }

  /** '' | 'pos' | 'neg' */
  static getVote(commentId: number, dataType: string): string {
    return VoteStore.map.get(VoteStore.makeKey(commentId, dataType)) ?? '';
  }

  static async markVoted(commentId: number, dataType: string, likeType: string): Promise<void> {
    if (likeType !== 'pos' && likeType !== 'neg') {
      return;
    }
    VoteStore.map.set(VoteStore.makeKey(commentId, dataType), likeType);
    try {
      await AppPreferences.persistVotedMap();
    } catch (_e) {
      // 内存已写入；落盘失败不阻断 UI
    }
  }
}
