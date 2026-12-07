import {
  commentInfoUrl, commentListUrl, favoriteAddUrl, favoriteDeleteUrl, favoriteListUrl,
  memberInfoUrl, memberLogoutUrl, tucaoListUrl, topUrl, voteUrl
} from '../constants/Endpoints';
import { HttpClient } from './HttpClient';
import { FavoriteItem } from '../models/FavoriteItem';
import { MemberInfo } from '../models/MemberInfo';
import { CommentItem } from '../models/CommentItem';
import { TucaoItem } from '../models/TucaoItem';
import type { ApiResponse } from '../models/ApiResponse';

export interface TucaoListResult {
  hot: TucaoItem[];
  list: TucaoItem[];
}

export interface FavoritesResult {
  total: number;
  list: FavoriteItem[];
}

interface FavoritesData {
  total: number;
  list: object[];
}

/** 投票接口响应（注意：用 error 而非 code；msg 常见拼写 sucess） */
export interface VoteResult {
  ok: boolean;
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
   * OO/XX 投票。
   * Body: { comment_id, like_type: "pos"|"neg", data_type: "comment"|"tucao" }
   * 成功：error===0（msg 可能为 "sucess" 拼写错误）；失败：error!==0
   */
  static async vote(
    commentId: number,
    likeType: string,
    dataType: string = 'comment'
  ): Promise<VoteResult> {
    const body: Record<string, Object> = {
      'comment_id': commentId,
      'like_type': likeType,
      'data_type': dataType,
    };
    const raw = await HttpClient.postJson(voteUrl(), body) as Record<string, Object>;
    // 站点 API 用 error 字段（非 code）；成功时常返回 msg:"sucess"（拼写错误）
    const errorCode = Number(raw['error'] ?? raw['code'] ?? -1);
    const msg = String(raw['msg'] ?? '');
    const success = errorCode === 0;
    return {
      ok: success,
      error: errorCode,
      msg: msg.length > 0 ? msg : (success ? 'sucess' : '投票失败'),
      commentId: Number(raw['comment_id'] ?? commentId),
    };
  }

  static async fetchCommentInfo(commentId: number): Promise<CommentItem> {
    const raw = await HttpClient.getJson(commentInfoUrl(commentId)) as ApiResponse<object>;
    JandanApi.checkResponse(raw.code, raw.msg, '读取评论计数失败');
    const data = raw.data as Record<string, Object> | null;
    if (!data || Number(data['id']) !== commentId ||
        typeof data['vote_positive'] !== 'number' || typeof data['vote_negative'] !== 'number') {
      throw new Error('站点未返回有效的评论计数');
    }
    return CommentItem.fromJson(data);
  }

  static async fetchMemberInfo(): Promise<MemberInfo> {
    const raw = await HttpClient.getJson(memberInfoUrl()) as ApiResponse<object>;
    JandanApi.checkResponse(raw.code, raw.msg, '校验登录状态失败');
    const member = raw.data ? MemberInfo.fromJson(raw.data) : new MemberInfo();
    if (member.id <= 0) {
      throw new Error('站点未返回有效的账号信息');
    }
    return member;
  }

  static async logoutMember(): Promise<void> {
    const raw = await HttpClient.getJson(memberLogoutUrl()) as ApiResponse<object>;
    JandanApi.checkResponse(raw.code, raw.msg, '站点退出失败');
  }

  static async addFavorite(commentId: number): Promise<void> {
    const body: Record<string, Object> = { 'comment_id': commentId };
    const raw = await HttpClient.postJson(favoriteAddUrl(), body) as ApiResponse<object>;
    JandanApi.checkResponse(raw.code, raw.msg, '收藏失败');
  }

  static async deleteFavorite(favoriteId: number): Promise<void> {
    const body: Record<string, Object> = { 'favorite_id': favoriteId };
    const raw = await HttpClient.postJson(favoriteDeleteUrl(), body) as ApiResponse<object>;
    JandanApi.checkResponse(raw.code, raw.msg, '取消收藏失败');
  }

  static async fetchFavorites(page: number): Promise<FavoritesResult> {
    const raw = await HttpClient.getJson(favoriteListUrl(page)) as ApiResponse<FavoritesData>;
    JandanApi.checkResponse(raw.code, raw.msg, '读取收藏失败');
    const data = raw.data;
    const total = Number(data?.total);
    if (!Number.isSafeInteger(total) || total < 0 || !Array.isArray(data?.list)) {
      throw new Error('站点未返回有效的收藏列表');
    }
    return { total: total, list: FavoriteItem.fromJsonArray(data.list) };
  }

  private static checkResponse(code: number, msg: string, fallback: string): void {
    if (code !== 0) {
      throw new Error(typeof msg === 'string' && msg.length > 0 ? msg : fallback);
    }
  }
}
