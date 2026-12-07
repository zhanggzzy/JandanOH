/**
 * 煎蛋现网 API 基址（勿使用已失效的 oxwlxojflwblxbsapi）
 */
export const API_V1: string = 'https://api.jandan.net/api/v1';
export const SITE_ORIGIN: string = 'https://jandan.net';
export const SITE_API: string = `${SITE_ORIGIN}/api`;
export const LOGIN_PAGE_URL: string = `${SITE_ORIGIN}/member/login`;
export const WP_BASE: string = 'https://jandan.net/?rest_route=/wp/v2';
export const SITE_REFERER: string = `${SITE_ORIGIN}/`;
export const DEFAULT_UA: string =
  'Mozilla/5.0 (Linux; Android 13; HarmonyOS) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36 JandanOH/1.0';

/** 社区流列表 */
export function commentListUrl(postId: number, startId?: number): string {
  let url = `${API_V1}/comment/list/${postId}`;
  if (startId !== undefined && startId > 0) {
    url += `?start_id=${startId}`;
  }
  return url;
}

/** 吐槽列表 */
export function tucaoListUrl(commentId: number): string {
  return `${API_V1}/tucao/list/${commentId}`;
}

/** 热榜 */
export function topUrl(type: string): string {
  return `${API_V1}/top/${type}`;
}

/** OO/XX 投票（站点 API；响应 msg 常为拼写错误 sucess） */
export function voteUrl(): string {
  return `${SITE_API}/comment/vote`;
}

export function commentInfoUrl(commentId: number): string {
  return `${SITE_API}/comment/info/${commentId}`;
}

export function memberInfoUrl(): string {
  return `${SITE_API}/member/get_info`;
}

export function memberLogoutUrl(): string {
  return `${SITE_API}/member/logout`;
}

export function favoriteAddUrl(): string {
  return `${SITE_API}/member/comment/favorite`;
}

export function favoriteDeleteUrl(): string {
  return `${SITE_API}/member/comment/favorite/delete`;
}

export function favoriteListUrl(page: number): string {
  return `${SITE_API}/member/comment/favorites?page=${page}`;
}

/** 新鲜事列表（WP REST via rest_route） */
export function newsListUrl(page: number, perPage: number = 10): string {
  return `${WP_BASE}/posts&per_page=${perPage}&page=${page}` +
    `&_fields=id,date,link,title,excerpt,content,author,featured_media`;
}

/** 新鲜事详情 */
export function newsDetailUrl(postId: number): string {
  return `${WP_BASE}/posts/${postId}` +
    `&_fields=id,date,link,title,excerpt,content,author,featured_media`;
}
