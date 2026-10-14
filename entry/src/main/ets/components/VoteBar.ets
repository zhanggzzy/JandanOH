import { common } from '@kit.AbilityKit';
import { JandanApi } from '../services/JandanApi';
import { VoteStore } from '../services/VoteStore';
import { AppPreferences } from '../services/AppPreferences';

/**
 * OO / XX 投票条：乐观更新 + 本地 Preferences 防重复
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

  @State private ooLocal: number = 0;
  @State private xxLocal: number = 0;
  @State private voted: string = ''; // '' | pos | neg
  @State private busy: boolean = false;
  @State private tip: string = '';
  private boundId: number = -1;
  private boundDataType: string = '';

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
    this.boundId = this.commentId;
    this.boundDataType = this.dataType;
    this.ooLocal = this.oo;
    this.xxLocal = this.xx;
    this.voted = this.commentId > 0 ? VoteStore.getVote(this.commentId, this.dataType) : '';
    this.tip = '';
    this.busy = false;
  }

  private async ensurePrefs(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      if (this.commentId > 0 && this.voted.length === 0) {
        this.voted = VoteStore.getVote(this.commentId, this.dataType);
      }
    } catch (_e) {
      // ignore
    }
  }

  private async doVote(likeType: string): Promise<void> {
    if (this.commentId <= 0 || this.busy) {
      return;
    }
    await this.ensurePrefs();
    if (this.voted.length > 0) {
      this.tip = '已投过票';
      return;
    }
    this.busy = true;
    this.tip = '';
    const prevOo = this.ooLocal;
    const prevXx = this.xxLocal;
    // 乐观更新
    if (likeType === 'pos') {
      this.ooLocal = this.ooLocal + 1;
    } else {
      this.xxLocal = this.xxLocal + 1;
    }
    this.voted = likeType;
    try {
      const result = await JandanApi.vote(this.commentId, likeType, this.dataType);
      if (!result.ok) {
        this.ooLocal = prevOo;
        this.xxLocal = prevXx;
        this.voted = '';
        this.tip = result.msg.length > 0 ? result.msg : `投票失败(${result.error})`;
        return;
      }
      await VoteStore.markVoted(this.commentId, this.dataType, likeType);
      if (this.onVoted) {
        this.onVoted(likeType, this.ooLocal, this.xxLocal);
      }
    } catch (e) {
      const err = e as Error;
      this.ooLocal = prevOo;
      this.xxLocal = prevXx;
      this.voted = '';
      this.tip = err.message ?? '网络错误';
    } finally {
      this.busy = false;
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
