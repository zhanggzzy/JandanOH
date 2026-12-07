import { common } from '@kit.AbilityKit';
import { JandanApi } from '../services/JandanApi';
import { VoteStore } from '../services/VoteStore';
import { AppPreferences } from '../services/AppPreferences';
import { AuthSession, STORAGE_AUTH_UID } from '../services/AuthSession';
import { AuthRequiredError } from '../services/HttpClient';
import { TucaoItem } from '../models/TucaoItem';
import { AuthGuard } from '../utils/AuthGuard';

/**
 * OO / XX 投票条，提交后用服务端计数覆盖乐观值。
 */
@Component
export struct VoteBar {
  @Prop commentId: number = 0;
  @Prop dataType: string = 'comment'; // comment | tucao
  @Prop @Watch('syncCounts') oo: number = 0;
  @Prop @Watch('syncCounts') xx: number = 0;
  @Prop tucaoCount: number = 0;
  showTucao: boolean = true;
  /** 投票成功后回写父组件计数（可选） */
  onVoted?: (likeType: string, oo: number, xx: number) => void;

  onRefreshRequired?: (commentId: number) => Promise<TucaoItem>;

  @StorageProp(STORAGE_AUTH_UID) @Watch('applyProps') uid: number = 0;
  @State private ooLocal: number = 0;
  @State private xxLocal: number = 0;
  @State private voted: string = ''; // '' | pos | neg
  @State private busy: boolean = false;
  @State private tip: string = '';
  private boundId: number = -1;
  private boundDataType: string = '';
  private binding: number = 0;
  private refreshPending: boolean = false;

  aboutToAppear(): void {
    this.applyProps();
  }

  aboutToUpdate(): void {
    // List 复用时 commentId / dataType 会变
    if (this.commentId !== this.boundId || this.dataType !== this.boundDataType) {
      this.applyProps();
    }
  }

  private applyProps(): void {
    this.binding++;
    this.boundId = this.commentId;
    this.boundDataType = this.dataType;
    this.syncCounts();
    this.voted = this.uid > 0 ? VoteStore.getVote(this.commentId, this.voteScope()) : '';
    this.tip = '';
    this.busy = false;
    this.refreshPending = false;
  }

  private syncCounts(): void {
    this.ooLocal = this.oo;
    this.xxLocal = this.xx;
  }

  private voteScope(): string {
    return `${this.dataType}:${this.uid}`;
  }

  private async ensurePrefs(): Promise<void> {
    try {
      await AppPreferences.ensureInit(getContext(this) as common.UIAbilityContext);
    } catch (_e) {
      // A Preferences failure does not prevent voting.
    }
  }

  private async refreshCounts(id: number, likeType: string, binding: number): Promise<void> {
    let oo: number;
    let xx: number;
    if (this.dataType === 'tucao' && this.onRefreshRequired) {
      const item = await this.onRefreshRequired(id);
      oo = item.vote_positive;
      xx = item.vote_negative;
    } else {
      const item = await JandanApi.fetchCommentInfo(id);
      oo = item.vote_positive;
      xx = item.vote_negative;
    }
    if (this.binding === binding) {
      this.ooLocal = oo;
      this.xxLocal = xx;
      this.refreshPending = false;
      this.onVoted?.(likeType, oo, xx);
    }
  }

  private async doVote(likeType: string): Promise<void> {
    if (this.commentId <= 0 || this.busy || !AuthGuard.requireLogin('OO/XX 投票')) {
      return;
    }
    const id = this.commentId;
    const dataType = this.dataType;
    const scope = this.voteScope();
    const binding = this.binding;
    const revision = AuthSession.getRevision();
    this.busy = true;
    this.tip = '';
    let prevOo = this.ooLocal;
    let prevXx = this.xxLocal;
    let accepted = this.refreshPending;
    try {
      await this.ensurePrefs();
      if (this.binding !== binding || AuthSession.getRevision() !== revision ||
          !AuthGuard.requireLogin('OO/XX 投票')) {
        return;
      }
      if (this.refreshPending) {
        await this.refreshCounts(id, this.voted, binding);
        return;
      }
      this.voted = VoteStore.getVote(id, scope);
      if (this.voted.length > 0) {
        this.tip = '已投过票';
        return;
      }
      prevOo = this.ooLocal;
      prevXx = this.xxLocal;
      this.ooLocal = prevOo + (likeType === 'pos' ? 1 : 0);
      this.xxLocal = prevXx + (likeType === 'neg' ? 1 : 0);
      this.voted = likeType;
      const result = await JandanApi.vote(id, likeType, dataType);
      if (result.ok) {
        accepted = true;
        await VoteStore.markVoted(id, scope, likeType);
      }
      if (this.binding !== binding) {
        return;
      }
      if (!result.ok) {
        this.ooLocal = prevOo;
        this.xxLocal = prevXx;
        this.voted = '';
        this.tip = result.msg;
        return;
      }
      this.refreshPending = true;
      await this.refreshCounts(id, likeType, binding);
    } catch (e) {
      if (e instanceof AuthRequiredError && !AuthSession.isLoggedIn()) {
        AuthGuard.promptLoginDialog(e.message);
      }
      if (this.binding === binding) {
        this.ooLocal = prevOo;
        this.xxLocal = prevXx;
        if (!accepted) {
          this.voted = '';
        }
        this.tip = accepted ? '已提交投票，计数刷新失败，点 OO 或 XX 重试' : (e as Error).message;
      }
    } finally {
      if (this.binding === binding) {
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
