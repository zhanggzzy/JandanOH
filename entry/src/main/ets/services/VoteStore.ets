import { AppPreferences } from './AppPreferences';
import { ConfirmedVoteRecord, VoteStateCoordinator } from './AccountPolicy';

export type LikeType = 'pos' | 'neg';
export type VoteDataType = 'comment' | 'tucao';

/** AppStorage key：用于跨列表/详情同步服务端已确认的投票计数与状态 */
export const STORAGE_VOTE_REVISION: string = 'ui_vote_revision';

/**
 * 投票记录与并发锁存储：
 * - 历史基线 voted_ids（设备级防重复，不归属任何账号，只读保留）
 * - 当前有效账号会话投票记录（与账号 ID 绑定，退出/关闭/换号立即清空）
 * - 列表与详情共用的单目标并发锁 + 服务端确认计数快照
 */
export class VoteStore {
  private static readonly coordinator: VoteStateCoordinator = new VoteStateCoordinator();

  static makeKey(commentId: number, dataType: string): string {
    return VoteStateCoordinator.makeKey(commentId, dataType);
  }

  /** 基线升级加载历史 voted_ids（设备级记录） */
  static loadFromJson(raw: string): void {
    VoteStore.coordinator.loadLegacyFromJson(raw);
    VoteStore.bumpRevision();
  }

  static toJson(): string {
    return VoteStore.coordinator.legacyToJson();
  }

  /** 加载当前会话关联的已投记录（冷启动恢复同一账号时生效） */
  static loadSessionFromJson(ownerId: number, raw: string): void {
    VoteStore.coordinator.loadSessionFromJson(ownerId, raw);
    VoteStore.bumpRevision();
  }

  static sessionToJson(): string {
    return VoteStore.coordinator.sessionToJson();
  }

  static getSessionOwnerId(): number {
    return VoteStore.coordinator.getSessionOwnerId();
  }

  /**
   * 绑定当前已验证账号；若切换账号则清空上一账号的会话投票记录并落盘
   */
  static async bindSessionOwner(ownerId: number): Promise<void> {
    const changed = VoteStore.coordinator.bindSessionOwner(ownerId);
    if (changed) {
      try {
        await AppPreferences.persistSessionVotedMap(
          VoteStore.coordinator.getSessionOwnerId(),
          VoteStore.coordinator.sessionToJson()
        );
      } catch (_e) {
        // 内存状态已隔离
      }
      VoteStore.bumpRevision();
    }
  }

  /** 退出登录 / 关闭开关 / 会话失效时立即清空会话投票记录（保留设备历史 voted_ids） */
  static async clearSessionVotes(): Promise<void> {
    VoteStore.coordinator.clearSessionState();
    try {
      await AppPreferences.persistSessionVotedMap(0, '{}');
    } catch (_e) {
      // ignore
    }
    VoteStore.bumpRevision();
  }

  static hasLegacyVoted(commentId: number, dataType: string): boolean {
    return VoteStore.coordinator.getLegacyVote(commentId, dataType).length > 0;
  }

  /** '' | 'pos' | 'neg'（历史设备记录，不归属账号） */
  static getLegacyVote(commentId: number, dataType: string): string {
    return VoteStore.coordinator.getLegacyVote(commentId, dataType);
  }

  /** '' | 'pos' | 'neg'（当前账号会话记录） */
  static getSessionVote(commentId: number, dataType: string): string {
    return VoteStore.coordinator.getSessionVote(commentId, dataType);
  }

  /** 兼容旧调用：返回会话记录，其次历史设备记录 */
  static getVote(commentId: number, dataType: string): string {
    const sessionVote = VoteStore.getSessionVote(commentId, dataType);
    if (sessionVote.length > 0) {
      return sessionVote;
    }
    return VoteStore.getLegacyVote(commentId, dataType);
  }

  static hasVoted(commentId: number, dataType: string): boolean {
    return VoteStore.getVote(commentId, dataType).length > 0;
  }

  static acquireLock(commentId: number, dataType: string): number {
    return VoteStore.coordinator.acquireLock(commentId, dataType);
  }

  static releaseLock(commentId: number, dataType: string): void {
    VoteStore.coordinator.releaseLock(commentId, dataType);
  }

  static isInFlight(commentId: number, dataType: string): boolean {
    return VoteStore.coordinator.isInFlight(commentId, dataType);
  }

  static getConfirmedVote(
    commentId: number,
    dataType: string,
    sessionEpoch: number
  ): ConfirmedVoteRecord | null {
    return VoteStore.coordinator.getConfirmedVote(commentId, dataType, sessionEpoch);
  }

  /**
   * 仅在服务端确认成功后写入当前账号会话防重复记录与计数快照（不污染基线 voted_ids）
   */
  static async markSessionVoted(
    commentId: number,
    dataType: string,
    likeType: string,
    oo: number,
    xx: number,
    sessionEpoch: number,
    seq: number
  ): Promise<boolean> {
    const recorded = VoteStore.coordinator.recordConfirmedVote(
      commentId,
      dataType,
      likeType,
      oo,
      xx,
      sessionEpoch,
      seq
    );
    if (!recorded) {
      return false;
    }
    try {
      await AppPreferences.persistSessionVotedMap(
        VoteStore.coordinator.getSessionOwnerId(),
        VoteStore.coordinator.sessionToJson()
      );
    } catch (_e) {
      // 内存已写入；落盘失败不阻断 UI
    }
    VoteStore.bumpRevision();
    return true;
  }

  private static bumpRevision(): void {
    try {
      const prev = AppStorage.get<number>(STORAGE_VOTE_REVISION) ?? 0;
      AppStorage.setOrCreate(STORAGE_VOTE_REVISION, prev + 1);
    } catch (_e) {
      // 非 ArkUI 上下文忽略
    }
  }
}
