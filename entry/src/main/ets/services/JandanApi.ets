import { commentListUrl, tucaoListUrl, topUrl } from '../constants/Endpoints';
import { HttpClient } from './HttpClient';
import { AccountApi } from './AccountApi';
import { VoteOutcome } from './AccountPolicy';
import { CommentItem } from '../models/CommentItem';
import { TucaoItem } from '../models/TucaoItem';
import { ApiResponse } from '../models/ApiResponse';

export interface TucaoListResult {
  hot: TucaoItem[];
  list: TucaoItem[];
}

/** 投票接口响应（注意：用 error 而非 code；msg 常见拼写 sucess） */
export interface VoteResult {
  ok: boolean;
  outcome: VoteOutcome;
  error: number;
  msg: string;
  commentId: number;
}

/**
 * 社区流 / 吐槽 / 热榜 / 投票 API
 */
export class JandanApi {
  /**
   * 评论列表。omit startId → 最新约 30 条；
   * 传入上一页最后一条 id 作为 start_id 拉更旧一页（exclusive cursor）。
   */
  static async fetchCommentList(postId: number, startId?: number): Promise<CommentItem[]> {
    const url = commentListUrl(postId, startId);
    const raw = await HttpClient.getJson(url) as ApiResponse<object[]>;
    if (raw.code !== 0) {
      throw new Error(raw.msg || `comment/list 失败 code=${raw.code}`);
    }
    const data = raw.data ?? [];
    return CommentItem.fromJsonArray(data as object[]);
  }

  static async fetchTucaoList(commentId: number): Promise<TucaoListResult> {
    const url = tucaoListUrl(commentId);
    const raw = await HttpClient.getJson(url) as ApiResponse<Record<string, Object>>;
    if (raw.code !== 0) {
      throw new Error(raw.msg || `tucao/list 失败 code=${raw.code}`);
    }
    const data = raw.data ?? {};
    const hotRaw = (data['hot'] as object[]) ?? [];
    const listRaw = (data['list'] as object[]) ?? [];
    return {
      hot: TucaoItem.fromJsonArray(hotRaw),
      list: TucaoItem.fromJsonArray(listRaw),
    };
  }

  /** type: 4hr | pic3days | pic7days — 条目结构与 comment/list 一致 */
  static async fetchTop(type: string = '4hr'): Promise<CommentItem[]> {
    const url = topUrl(type);
    const raw = await HttpClient.getJson(url) as ApiResponse<object[]>;
    if (raw.code !== 0) {
      throw new Error(raw.msg || `top 失败 code=${raw.code}`);
    }
    return CommentItem.fromJsonArray(raw.data ?? []);
  }

  /**
   * OO/XX 投票（必须经账号门禁与同源 HTTPS 账号传输，禁止匿名写入）。
   * Body: { comment_id, like_type: "pos"|"neg", data_type: "comment"|"tucao" }
   * 成功：error===0（msg 可能为 "sucess" 拼写错误）；失败：error!==0
   */
  static async vote(
    commentId: number,
    likeType: string,
    dataType: string = 'comment'
  ): Promise<VoteResult> {
    const parsed = await AccountApi.vote(commentId, likeType, dataType);
    return {
      ok: parsed.outcome === 'ok',
      outcome: parsed.outcome,
      error: parsed.error,
      msg: parsed.msg,
      commentId: parsed.commentId,
    };
  }
}
