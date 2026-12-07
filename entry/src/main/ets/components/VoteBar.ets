import { common } from '@kit.AbilityKit';
import { JandanApi } from '../services/JandanApi';
import { STORAGE_VOTE_REVISION, VoteStore } from '../services/VoteStore';
import { AppPreferences, STORAGE_ACCOUNT_ENABLED } from '../services/AppPreferences';
import {
  AccountSession,
  STORAGE_ACCOUNT_SESSION_EPOCH,
  STORAGE_ACCOUNT_STATUS
} from '../services/AccountSession';
import {
  evaluateAccountGate,
  LEGACY_DEVICE_VOTED_MESSAGE,
  SESSION_ALREADY_VOTED_MESSAGE,
  SESSION_EXPIRED_MESSAGE
} from '../services/AccountPolicy';
import { showAccountGatePrompt } from '../services/AccountGateUi';

/**
 * OO / XX 投票条：
 * - 先查账号开关与已验证会话门禁（关态门禁先于历史 voted_ids），再查会话/设备防重复与单目标并发锁
 * - 服务端确认成功后才更新计数与已投状态；失败、拒绝或超时不虚增、不自动重发
 * - 跨列表/详情通过 VoteStore 共享并发锁与已确认计数，防止较早 UI 回调覆盖更新
 */
@Component
export struct VoteBar {
  @Prop commentId: number = 0;
  @Prop dataType: string = 'comment'; // comment | tucao
  @Prop oo: number = 0;
  @Prop xx: number = 0;
  @Prop tucaoCount: number = 0;
  showTucao: boolean = true;
  /** 投票成功后回写父组件计数（可选） */
  onVoted?: (likeType: string, oo: number, xx: number) => void;

  @StorageProp(STORAGE_ACCOUNT_ENABLED) @Watch('syncSharedState') accountEnabled: boolean = false;
  @StorageProp(STORAGE_ACCOUNT_STATUS) @Watch('syncSharedState') accountStatus: string = 'disabled';
  @StorageProp(STORAGE_ACCOUNT_SESSION_EPOCH) @Watch('syncSharedState') sessionEpoch: number = 0;
  @StorageProp(STORAGE_VOTE_REVISION) @Watch('syncSharedState') voteRevision: number = 0;

  @State private ooLocal: number = 0;
  @State private xxLocal: number = 0;
  @State private voted: string = ''; // '' | pos | neg（仅当前有效账号会话高亮）
  @State private busy: boolean = false;
  @State private tip: string = '';
  private boundId: number = -1;
  private boundDataType: string = '';
  private boundPropOo: number = -1;
  private boundPropXx: number = -1;

  aboutToAppear(): void {
    this.applyProps();
  }

  aboutToUpdate(): void {
    // List 复用时 commentId / dataType 会变，或列表刷新后服务端 oo / xx 更新
    if (this.commentId !== this.boundId || this.dataType !== this.boundDataType) {
      this.applyProps();
    } else if (this.oo !== this.boundPropOo || this.xx !== this.boundPropXx) {
      this.boundPropOo = this.oo;
      this.boundPropXx = this.xx;
      this.ooLocal = this.oo;
      this.xxLocal = this.xx;
    }
  }

  private applyProps(): void {
    this.boundId = this.commentId;
    this.boundDataType = this.dataType;
    this.boundPropOo = this.oo;
    this.boundPropXx = this.xx;
    this.ooLocal = this.oo;
    this.xxLocal = this.xx;
    this.tip = '';
    this.busy = this.commentId > 0 ? VoteStore.isInFlight(this.commentId, this.dataType) : false;
    this.syncSharedState();
  }

  private syncSharedState(): void {
    if (this.commentId <= 0) {
      this.voted = '';
      this.busy = false;
      return;
    }
    if (!this.accountEnabled || !AccountSession.isLoggedIn()) {
      this.voted = '';
      this.busy = false;
      return;
    }
    const confirmed = VoteStore.getConfirmedVote(
      this.commentId,
      this.dataType,
      AccountSession.getSessionEpoch()
    );
    if (confirmed !== null) {
      this.ooLocal = confirmed.oo;
      this.xxLocal = confirmed.xx;
      this.voted = confirmed.likeType;
    } else {
      this.voted = VoteStore.getSessionVote(this.commentId, this.dataType);
    }
    this.busy = VoteStore.isInFlight(this.commentId, this.dataType);
  }

  private async ensurePrefs(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
    } catch (_e) {
      // ignore
    }
  }

  private async doVote(likeType: string): Promise<void> {
    if (this.commentId <= 0) {
      return;
    }
    await this.ensurePrefs();

    // 1. 账号门禁必须最先执行（关态绝不先报“已投过票”，也不展示登录入口）
    const gate = evaluateAccountGate(AccountSession.isAccountEnabled(), AccountSession.isLoggedIn());
    if (gate.decision !== 'allowed') {
      this.tip = gate.message;
      showAccountGatePrompt(gate);
      return;
    }

    // 2. 当前会话防重复
    const sessionVote = VoteStore.getSessionVote(this.commentId, this.dataType);
    if (sessionVote.length > 0) {
      this.voted = sessionVote;
      this.tip = SESSION_ALREADY_VOTED_MESSAGE;
      return;
    }

    // 3. 基线升级保留的设备历史 voted_ids 防重复（明确标注为本设备历史记录，不归属当前账号）
    const legacyVote = VoteStore.getLegacyVote(this.commentId, this.dataType);
    if (legacyVote.length > 0) {
      this.tip = LEGACY_DEVICE_VOTED_MESSAGE;
      return;
    }

    // 4. 列表与详情共用单目标并发锁
    const targetId = this.commentId;
    const targetType = this.dataType;
    const seq = VoteStore.acquireLock(targetId, targetType);
    if (seq === 0) {
      return;
    }

    const epoch = AccountSession.getSessionEpoch();
    const prevOo = this.ooLocal;
    const prevXx = this.xxLocal;
    this.busy = true;
    this.tip = '';

    try {
      const result = await JandanApi.vote(targetId, likeType, targetType);

      // 会话已关闭/退出/切换：丢弃迟到回调，绝不回填账号 UI
      if (epoch !== AccountSession.getSessionEpoch() || !AccountSession.isAccountEnabled()) {
        return;
      }

      if (result.outcome === 'unauthorized') {
        this.tip = result.msg.length > 0 ? result.msg : SESSION_EXPIRED_MESSAGE;
        showAccountGatePrompt({
          decision: 'unauthenticated',
          message: this.tip,
        });
        return;
      }

      if (result.outcome === 'unknown_timeout') {
        // 超时结果未知：不虚增计数，不自动重发，提示先刷新确认
        this.tip = result.msg;
        return;
      }

      if (!result.ok) {
        this.tip = result.msg.length > 0 ? result.msg : `投票失败(${result.error})`;
        return;
      }

      // 仅服务端确认成功后更新计数与会话防重复记录
      const nextOo = likeType === 'pos' ? prevOo + 1 : prevOo;
      const nextXx = likeType === 'neg' ? prevXx + 1 : prevXx;
      const recorded = await VoteStore.markSessionVoted(
        targetId,
        targetType,
        likeType,
        nextOo,
        nextXx,
        epoch,
        seq
      );
      if (recorded && this.boundId === targetId && this.boundDataType === targetType) {
        this.ooLocal = nextOo;
        this.xxLocal = nextXx;
        this.voted = likeType;
        this.tip = '';
        if (this.onVoted) {
          this.onVoted(likeType, nextOo, nextXx);
        }
      }
    } catch (e) {
      const err = e as Error;
      if (epoch === AccountSession.getSessionEpoch() && this.boundId === targetId) {
        this.tip = err.message ?? '网络错误，计数未变更';
      }
    } finally {
      VoteStore.releaseLock(targetId, targetType);
      if (this.boundId === targetId && this.boundDataType === targetType) {
        this.busy = false;
      }
    }
  }

  build() {
    Column() {
      Row({ space: 16 }) {
        Text(`OO ${this.ooLocal}`)
          .fontSize(13)
          .fontColor(this.voted === 'pos' ? $r('app.color.accent') : $r('app.color.vote_oo'))
          .fontWeight(this.voted === 'pos' ? FontWeight.Bold : FontWeight.Medium)
          .opacity(this.voted === 'neg' ? 0.45 : 1)
          .padding({ left: 4, right: 4, top: 4, bottom: 4 })
          .onClick(() => {
            this.doVote('pos');
          })
        Text(`XX ${this.xxLocal}`)
          .fontSize(13)
          .fontColor(this.voted === 'neg' ? $r('app.color.accent') : $r('app.color.vote_xx'))
          .fontWeight(this.voted === 'neg' ? FontWeight.Bold : FontWeight.Medium)
          .opacity(this.voted === 'pos' ? 0.45 : 1)
          .padding({ left: 4, right: 4, top: 4, bottom: 4 })
          .onClick(() => {
            this.doVote('neg');
          })
        if (this.showTucao) {
          Text(`吐槽 ${this.tucaoCount}`)
            .fontSize(13)
            .fontColor($r('app.color.secondary_text'))
        }
        Blank()
        if (this.busy) {
          LoadingProgress().width(16).height(16)
        }
      }
      .width('100%')
      .padding({ top: 8 })

      if (this.tip.length > 0) {
        Text(this.tip)
          .fontSize(11)
          .fontColor($r('app.color.secondary_text'))
          .margin({ top: 2 })
          .alignSelf(ItemAlign.Start)
      }
    }
    .width('100%')
  }
}
