/**
 * 账号功能纯逻辑与安全策略模块（无 HarmonyOS 运行时依赖，支持独立脚本复跑验证）
 *
 * 覆盖：
 * - 官方授权提示文案与 URL 常量（依据 https://jandan.net/app）
 * - 同源 HTTPS 路由与 API 白名单校验（拒绝跨源、HTTP 降级、非允许路径）
 * - 脱敏请求摘要（仅保留 method、host、无查询参数 path、statusCode、outcome，杜绝凭据泄漏）
 * - 开关 / 登录门禁（关态门禁先于历史投票记录）
 * - 受保护读 / 投票 / 收藏响应解析与失效识别
 * - 账号会话级投票去重与设备历史 voted_ids 隔离协调器
 */

export const ACCOUNT_ORIGIN: string = 'https://jandan.net';
export const ACCOUNT_HOST: string = 'jandan.net';
export const ACCOUNT_LOGIN_URL: string = 'https://jandan.net/member/login';
export const ACCOUNT_FAV_URL: string = 'https://jandan.net/member/fav';
export const ACCOUNT_BRIDGE_URL: string = 'https://jandan.net/app';
export const ACCOUNT_APP_NOTICE_URL: string = 'https://jandan.net/app';

export const ACCOUNT_API_GET_INFO: string = '/api/member/get_info';
export const ACCOUNT_API_LOGOUT: string = '/api/member/logout';
export const ACCOUNT_API_VOTE: string = '/api/comment/vote';
export const ACCOUNT_API_FAVORITES_LIST: string = '/api/member/comment/favorites';
export const ACCOUNT_API_FAVORITE_ADD: string = '/api/member/comment/favorite';
export const ACCOUNT_API_FAVORITE_DELETE: string = '/api/member/comment/favorite/delete';

export const GATE_DISABLED_MESSAGE: string = '请在设置中开启账号功能';
export const GATE_LOGIN_REQUIRED_MESSAGE: string = '请先登录煎蛋账号';
export const SESSION_EXPIRED_MESSAGE: string = '登录状态已失效，请重新登录';
export const LEGACY_DEVICE_VOTED_MESSAGE: string = '本设备此前已投过票（历史记录，未归属当前账号）';
export const SESSION_ALREADY_VOTED_MESSAGE: string = '当前会话已投过票';
export const VOTE_TIMEOUT_UNKNOWN_MESSAGE: string = '网络超时，投票结果未知，请刷新页面确认状态';

export const ACCOUNT_ENABLE_DIALOG_TITLE: string = '开启账号功能前的安全提示';
export const ACCOUNT_ENABLE_DIALOG_MESSAGE: string =
  '煎蛋网官方授权的移动端应用只有三款：Android（安卓）客户端、iOS 客户端、微信小程序（详见 jandan.net/app）。\n\n' +
  '本应用属于未经官方授权的第三方客户端。请勿在未经授权的应用中输入煎蛋网账号、密码或其他个人敏感信息。\n\n' +
  '开启后仅通过煎蛋官方网页登录，本应用不收集、不存储您的账号或密码。是否继续开启由您自行决定。';

export type AccountGateDecision = 'disabled' | 'unauthenticated' | 'allowed';

export interface AccountGateResult {
  decision: AccountGateDecision;
  message: string;
}

export interface UrlValidationResult {
  allowed: boolean;
  reason: string;
  normalizedHost: string;
  normalizedPath: string;
}

export interface SanitizedRequestSummary {
  timestamp: number;
  method: string;
  host: string;
  path: string;
  statusCode: number;
  outcome: string;
}

export interface MemberUserInfo {
  id: number;
  nickname: string;
  membership: number;
  avatarRef: string;
}

export type MemberInfoOutcome = 'authenticated' | 'unauthorized' | 'error';

export interface MemberInfoParseResult {
  outcome: MemberInfoOutcome;
  user: MemberUserInfo | null;
  message: string;
  errorCode: number;
}

export type VoteOutcome = 'ok' | 'unauthorized' | 'rejected' | 'unknown_timeout';

export interface AccountVoteParseResult {
  outcome: VoteOutcome;
  error: number;
  msg: string;
  commentId: number;
}

export interface FavoriteCommentItem {
  id: number;
  commentId: number;
  commentAuthor: string;
  postTitle: string;
  commentDate: string;
  commentContent: string;
}

export type FavoritesListOutcome = 'ok' | 'unauthorized' | 'error';

export interface FavoritesListParseResult {
  outcome: FavoritesListOutcome;
  items: FavoriteCommentItem[];
  total: number;
  message: string;
  errorCode: number;
}

export type FavoriteMutationOutcome = 'ok' | 'unauthorized' | 'rejected' | 'unknown_timeout';

export interface FavoriteMutationParseResult {
  outcome: FavoriteMutationOutcome;
  message: string;
  errorCode: number;
}

export interface AccountTransportRawResponse {
  statusCode: number;
  finalUrl: string;
  redirectLocation: string;
  bodyText: string;
  timedOut: boolean;
  networkError: string;
}

const UNAUTHORIZED_API_CODES: number[] = [401, 403, 1, 9999, 10000];

const ALLOWED_API_PATHS: string[] = [
  ACCOUNT_API_GET_INFO,
  ACCOUNT_API_LOGOUT,
  ACCOUNT_API_VOTE,
  ACCOUNT_API_FAVORITES_LIST,
  ACCOUNT_API_FAVORITE_ADD,
  ACCOUNT_API_FAVORITE_DELETE,
];

function isUnauthorizedBusinessCode(code: number): boolean {
  for (let i = 0; i < UNAUTHORIZED_API_CODES.length; i++) {
    if (UNAUTHORIZED_API_CODES[i] === code) {
      return true;
    }
  }
  return false;
}

/**
 * 统一账号门禁：先查开关（必须先于历史 voted_ids），再查已验证会话
 */
export function evaluateAccountGate(accountEnabled: boolean, loggedIn: boolean): AccountGateResult {
  if (!accountEnabled) {
    return {
      decision: 'disabled',
      message: GATE_DISABLED_MESSAGE,
    };
  }
  if (!loggedIn) {
    return {
      decision: 'unauthenticated',
      message: GATE_LOGIN_REQUIRED_MESSAGE,
    };
  }
  return {
    decision: 'allowed',
    message: '',
  };
}

/**
 * 解析 URL 的 scheme / host / path（纯字符串解析，兼容 ArkTS 无 Node URL 模块限制）
 */
export function parseBasicUrl(rawUrl: string): UrlValidationResult {
  const trimmed = rawUrl.trim();
  if (trimmed.length === 0) {
    return { allowed: false, reason: 'empty_url', normalizedHost: '', normalizedPath: '' };
  }
  const lower = trimmed.toLowerCase();
  if (lower.startsWith('http://')) {
    return { allowed: false, reason: 'http_downgrade_blocked', normalizedHost: '', normalizedPath: '' };
  }
  if (!lower.startsWith('https://')) {
    return { allowed: false, reason: 'non_https_scheme_blocked', normalizedHost: '', normalizedPath: '' };
  }
  const afterScheme = trimmed.substring(8);
  const slashIdx = afterScheme.indexOf('/');
  const queryIdx = afterScheme.indexOf('?');
  const hashIdx = afterScheme.indexOf('#');
  let authorityEnd = afterScheme.length;
  if (slashIdx >= 0 && slashIdx < authorityEnd) {
    authorityEnd = slashIdx;
  }
  if (queryIdx >= 0 && queryIdx < authorityEnd) {
    authorityEnd = queryIdx;
  }
  if (hashIdx >= 0 && hashIdx < authorityEnd) {
    authorityEnd = hashIdx;
  }
  const authority = afterScheme.substring(0, authorityEnd);
  if (authority.indexOf('@') >= 0) {
    return { allowed: false, reason: 'userinfo_in_url_blocked', normalizedHost: '', normalizedPath: '' };
  }
  const hostLower = authority.toLowerCase();
  if (hostLower !== ACCOUNT_HOST && hostLower !== `${ACCOUNT_HOST}:443`) {
    return { allowed: false, reason: 'cross_origin_blocked', normalizedHost: hostLower, normalizedPath: '' };
  }
  let pathPart = '/';
  if (slashIdx >= 0) {
    let pathEnd = afterScheme.length;
    if (queryIdx >= 0 && queryIdx < pathEnd) {
      pathEnd = queryIdx;
    }
    if (hashIdx >= 0 && hashIdx < pathEnd) {
      pathEnd = hashIdx;
    }
    pathPart = afterScheme.substring(slashIdx, pathEnd);
    if (pathPart.length === 0) {
      pathPart = '/';
    }
  }
  return {
    allowed: true,
    reason: 'ok',
    normalizedHost: ACCOUNT_HOST,
    normalizedPath: pathPart,
  };
}

/**
 * 校验账号页面主帧导航目标：只允许 https://jandan.net 同源导航，拒绝 HTTP 降级与跨源跳转
 */
export function validateAccountNavigationUrl(rawUrl: string): UrlValidationResult {
  const parsed = parseBasicUrl(rawUrl);
  if (!parsed.allowed) {
    return parsed;
  }
  if (parsed.normalizedPath.indexOf('..') >= 0) {
    return {
      allowed: false,
      reason: 'path_traversal_blocked',
      normalizedHost: parsed.normalizedHost,
      normalizedPath: parsed.normalizedPath,
    };
  }
  return parsed;
}

/**
 * 校验账号 API 相对路径或同源 HTTPS URL 是否命中固定白名单
 */
export function isAllowedAccountApiPath(pathOrUrl: string): boolean {
  const trimmed = pathOrUrl.trim();
  if (trimmed.length === 0) {
    return false;
  }
  let pathOnly = trimmed;
  if (trimmed.indexOf('://') >= 0) {
    const parsed = parseBasicUrl(trimmed);
    if (!parsed.allowed) {
      return false;
    }
    pathOnly = parsed.normalizedPath;
  } else {
    if (!trimmed.startsWith('/')) {
      return false;
    }
    const qIdx = trimmed.indexOf('?');
    const hIdx = trimmed.indexOf('#');
    let end = trimmed.length;
    if (qIdx >= 0 && qIdx < end) {
      end = qIdx;
    }
    if (hIdx >= 0 && hIdx < end) {
      end = hIdx;
    }
    pathOnly = trimmed.substring(0, end);
  }
  for (let i = 0; i < ALLOWED_API_PATHS.length; i++) {
    if (ALLOWED_API_PATHS[i] === pathOnly) {
      return true;
    }
  }
  return false;
}

/**
 * 判断 URL 或跳转 Location 是否指向煎蛋登录页
 */
export function isLoginRedirectTarget(urlOrPath: string): boolean {
  const trimmed = urlOrPath.trim();
  if (trimmed.length === 0) {
    return false;
  }
  const lower = trimmed.toLowerCase();
  if (lower.startsWith('/member/login')) {
    return true;
  }
  const parsed = parseBasicUrl(trimmed);
  if (parsed.allowed && parsed.normalizedPath.toLowerCase().startsWith('/member/login')) {
    return true;
  }
  return false;
}

/**
 * 生成脱敏请求摘要：只保留方法、主机、不含查询参数的路径、状态码和业务结论
 */
export function createSanitizedSummary(
  method: string,
  pathOrUrl: string,
  statusCode: number,
  outcome: string,
  timestamp: number = Date.now()
): SanitizedRequestSummary {
  let host = ACCOUNT_HOST;
  let cleanPath = '/';
  const trimmed = pathOrUrl.trim();
  if (trimmed.indexOf('://') >= 0) {
    const parsed = parseBasicUrl(trimmed);
    host = parsed.normalizedHost.length > 0 ? parsed.normalizedHost : 'blocked-origin';
    cleanPath = parsed.normalizedPath.length > 0 ? parsed.normalizedPath : '/';
  } else if (trimmed.startsWith('/')) {
    const qIdx = trimmed.indexOf('?');
    const hIdx = trimmed.indexOf('#');
    let end = trimmed.length;
    if (qIdx >= 0 && qIdx < end) {
      end = qIdx;
    }
    if (hIdx >= 0 && hIdx < end) {
      end = hIdx;
    }
    cleanPath = trimmed.substring(0, end);
  }
  return {
    timestamp: timestamp,
    method: method.toUpperCase(),
    host: host,
    path: cleanPath,
    statusCode: statusCode,
    outcome: outcome,
  };
}

export function formatSanitizedSummaryLine(item: SanitizedRequestSummary): string {
  return `${item.method} https://${item.host}${item.path} -> HTTP ${item.statusCode} [${item.outcome}]`;
}

/**
 * 检查原始响应是否存在跨源或 HTTP 降级跳转（拒绝跟随）
 */
export function checkRedirectSafety(raw: AccountTransportRawResponse): string {
  if (raw.redirectLocation.length > 0) {
    if (isLoginRedirectTarget(raw.redirectLocation)) {
      return 'login_redirect';
    }
    if (raw.redirectLocation.startsWith('/')) {
      return 'same_origin_redirect';
    }
    const v = validateAccountNavigationUrl(raw.redirectLocation);
    if (!v.allowed) {
      return v.reason;
    }
  }
  if (raw.finalUrl.length > 0) {
    const v = validateAccountNavigationUrl(raw.finalUrl);
    if (!v.allowed) {
      return v.reason;
    }
  }
  return 'ok';
}

/**
 * 解析受保护读 GET /api/member/get_info：
 * 只有 HTTP 200 且 code === 0 且 data.id > 0 才认定为已登录
 */
export function parseMemberInfoResponse(raw: AccountTransportRawResponse): MemberInfoParseResult {
  if (raw.timedOut) {
    return {
      outcome: 'error',
      user: null,
      message: '校验登录状态超时，请重试',
      errorCode: -2,
    };
  }
  if (raw.networkError.length > 0) {
    return {
      outcome: 'error',
      user: null,
      message: raw.networkError,
      errorCode: -1,
    };
  }
  const safety = checkRedirectSafety(raw);
  if (safety === 'login_redirect' || isLoginRedirectTarget(raw.finalUrl)) {
    return {
      outcome: 'unauthorized',
      user: null,
      message: SESSION_EXPIRED_MESSAGE,
      errorCode: 302,
    };
  }
  if (safety !== 'ok' && safety !== 'same_origin_redirect') {
    return {
      outcome: 'error',
      user: null,
      message: `拒绝不安全跳转(${safety})`,
      errorCode: -3,
    };
  }
  if (raw.statusCode === 401 || raw.statusCode === 403 || raw.statusCode === 302) {
    return {
      outcome: 'unauthorized',
      user: null,
      message: SESSION_EXPIRED_MESSAGE,
      errorCode: raw.statusCode,
    };
  }
  if (raw.statusCode < 200 || raw.statusCode >= 300) {
    return {
      outcome: 'error',
      user: null,
      message: `登录态校验失败(HTTP ${raw.statusCode})`,
      errorCode: raw.statusCode,
    };
  }
  try {
    const parsed = JSON.parse(raw.bodyText) as Record<string, Object>;
    const codeVal = parsed['code'];
    if (typeof codeVal !== 'number') {
      return {
        outcome: 'error',
        user: null,
        message: '无效的账号接口响应',
        errorCode: -1,
      };
    }
    if (codeVal !== 0) {
      const msg = String(parsed['msg'] ?? '');
      if (isUnauthorizedBusinessCode(codeVal)) {
        return {
          outcome: 'unauthorized',
          user: null,
          message: msg.length > 0 ? msg : SESSION_EXPIRED_MESSAGE,
          errorCode: codeVal,
        };
      }
      return {
        outcome: 'error',
        user: null,
        message: msg.length > 0 ? msg : `登录态校验失败(${codeVal})`,
        errorCode: codeVal,
      };
    }
    const dataObj = parsed['data'] as Record<string, Object> | null | undefined;
    if (dataObj === null || dataObj === undefined || typeof dataObj !== 'object') {
      return {
        outcome: 'unauthorized',
        user: null,
        message: SESSION_EXPIRED_MESSAGE,
        errorCode: 403,
      };
    }
    const uid = Number(dataObj['id'] ?? 0);
    if (!Number.isFinite(uid) || uid <= 0) {
      return {
        outcome: 'unauthorized',
        user: null,
        message: SESSION_EXPIRED_MESSAGE,
        errorCode: 403,
      };
    }
    const user: MemberUserInfo = {
      id: uid,
      nickname: String(dataObj['nickname'] ?? ''),
      membership: Number(dataObj['membership'] ?? 0),
      avatarRef: String(dataObj['avatar_ref'] ?? ''),
    };
    return {
      outcome: 'authenticated',
      user: user,
      message: 'ok',
      errorCode: 0,
    };
  } catch (_e) {
    return {
      outcome: 'error',
      user: null,
      message: '账号响应非 JSON，已拒绝判定登录',
      errorCode: -1,
    };
  }
}

/**
 * 解析 POST /api/comment/vote 响应：
 * 仅在 error === 0 时确认投票成功；超时返回 unknown_timeout，禁止自动重发
 */
export function parseAccountVoteResponse(
  raw: AccountTransportRawResponse,
  fallbackCommentId: number
): AccountVoteParseResult {
  if (raw.timedOut) {
    return {
      outcome: 'unknown_timeout',
      error: -2,
      msg: VOTE_TIMEOUT_UNKNOWN_MESSAGE,
      commentId: fallbackCommentId,
    };
  }
  if (raw.networkError.length > 0) {
    return {
      outcome: 'rejected',
      error: -1,
      msg: raw.networkError,
      commentId: fallbackCommentId,
    };
  }
  const safety = checkRedirectSafety(raw);
  if (safety === 'login_redirect' || isLoginRedirectTarget(raw.finalUrl)) {
    return {
      outcome: 'unauthorized',
      error: 302,
      msg: SESSION_EXPIRED_MESSAGE,
      commentId: fallbackCommentId,
    };
  }
  if (safety !== 'ok' && safety !== 'same_origin_redirect') {
    return {
      outcome: 'rejected',
      error: -3,
      msg: `拒绝不安全跳转(${safety})`,
      commentId: fallbackCommentId,
    };
  }
  if (raw.statusCode === 401 || raw.statusCode === 403 || raw.statusCode === 302) {
    return {
      outcome: 'unauthorized',
      error: raw.statusCode,
      msg: SESSION_EXPIRED_MESSAGE,
      commentId: fallbackCommentId,
    };
  }
  if (raw.statusCode < 200 || raw.statusCode >= 300) {
    return {
      outcome: 'rejected',
      error: raw.statusCode,
      msg: `投票请求失败(HTTP ${raw.statusCode})`,
      commentId: fallbackCommentId,
    };
  }
  try {
    const parsed = JSON.parse(raw.bodyText) as Record<string, Object>;
    const hasError = typeof parsed['error'] === 'number';
    const hasCode = typeof parsed['code'] === 'number';
    if (!hasError && !hasCode) {
      return {
        outcome: 'rejected',
        error: -1,
        msg: '投票响应格式无效',
        commentId: fallbackCommentId,
      };
    }
    const errNum = hasError ? Number(parsed['error']) : Number(parsed['code']);
    const msg = String(parsed['msg'] ?? '');
    if (errNum === 0) {
      return {
        outcome: 'ok',
        error: 0,
        msg: msg.length > 0 ? msg : 'sucess',
        commentId: Number(parsed['comment_id'] ?? fallbackCommentId),
      };
    }
    if (isUnauthorizedBusinessCode(errNum)) {
      return {
        outcome: 'unauthorized',
        error: errNum,
        msg: msg.length > 0 ? msg : SESSION_EXPIRED_MESSAGE,
        commentId: fallbackCommentId,
      };
    }
    return {
      outcome: 'rejected',
      error: errNum,
      msg: msg.length > 0 ? msg : `投票失败(${errNum})`,
      commentId: fallbackCommentId,
    };
  } catch (_e) {
    return {
      outcome: 'rejected',
      error: -1,
      msg: '投票响应解析失败',
      commentId: fallbackCommentId,
    };
  }
}

/**
 * 解析 GET /api/member/comment/favorites 响应：
 * 严格区分错误页/未登录/空列表，错误页面绝不被当成空收藏列表
 */
export function parseFavoritesListResponse(raw: AccountTransportRawResponse): FavoritesListParseResult {
  if (raw.timedOut) {
    return {
      outcome: 'error',
      items: [],
      total: 0,
      message: '加载收藏超时，请重试',
      errorCode: -2,
    };
  }
  if (raw.networkError.length > 0) {
    return {
      outcome: 'error',
      items: [],
      total: 0,
      message: raw.networkError,
      errorCode: -1,
    };
  }
  const safety = checkRedirectSafety(raw);
  if (safety === 'login_redirect' || isLoginRedirectTarget(raw.finalUrl)) {
    return {
      outcome: 'unauthorized',
      items: [],
      total: 0,
      message: SESSION_EXPIRED_MESSAGE,
      errorCode: 302,
    };
  }
  if (safety !== 'ok' && safety !== 'same_origin_redirect') {
    return {
      outcome: 'error',
      items: [],
      total: 0,
      message: `拒绝不安全跳转(${safety})`,
      errorCode: -3,
    };
  }
  if (raw.statusCode === 401 || raw.statusCode === 403 || raw.statusCode === 302) {
    return {
      outcome: 'unauthorized',
      items: [],
      total: 0,
      message: SESSION_EXPIRED_MESSAGE,
      errorCode: raw.statusCode,
    };
  }
  if (raw.statusCode < 200 || raw.statusCode >= 300) {
    return {
      outcome: 'error',
      items: [],
      total: 0,
      message: `加载收藏失败(HTTP ${raw.statusCode})`,
      errorCode: raw.statusCode,
    };
  }
  try {
    const parsed = JSON.parse(raw.bodyText) as Record<string, Object>;
    const codeVal = parsed['code'];
    if (typeof codeVal !== 'number') {
      return {
        outcome: 'error',
        items: [],
        total: 0,
        message: '收藏接口返回异常，非有效 JSON 结构',
        errorCode: -1,
      };
    }
    if (codeVal !== 0) {
      const msg = String(parsed['msg'] ?? '');
      if (isUnauthorizedBusinessCode(codeVal)) {
        return {
          outcome: 'unauthorized',
          items: [],
          total: 0,
          message: msg.length > 0 ? msg : SESSION_EXPIRED_MESSAGE,
          errorCode: codeVal,
        };
      }
      return {
        outcome: 'error',
        items: [],
        total: 0,
        message: msg.length > 0 ? msg : `加载收藏失败(${codeVal})`,
        errorCode: codeVal,
      };
    }
    const dataObj = parsed['data'] as Record<string, Object> | null | undefined;
    if (dataObj === null || dataObj === undefined || typeof dataObj !== 'object') {
      return {
        outcome: 'error',
        items: [],
        total: 0,
        message: '收藏数据缺失',
        errorCode: -1,
      };
    }
    const listRaw = dataObj['list'];
    if (!Array.isArray(listRaw)) {
      return {
        outcome: 'error',
        items: [],
        total: 0,
        message: '收藏列表字段格式异常',
        errorCode: -1,
      };
    }
    const items: FavoriteCommentItem[] = [];
    for (let i = 0; i < listRaw.length; i++) {
      const entry = listRaw[i] as Record<string, Object>;
      items.push({
        id: Number(entry['id'] ?? 0),
        commentId: Number(entry['comment_id'] ?? 0),
        commentAuthor: String(entry['comment_author'] ?? ''),
        postTitle: String(entry['post_title'] ?? ''),
        commentDate: String(entry['comment_date'] ?? ''),
        commentContent: String(entry['comment_content'] ?? ''),
      });
    }
    const total = Number(dataObj['total'] ?? items.length);
    return {
      outcome: 'ok',
      items: items,
      total: Number.isFinite(total) ? total : items.length,
      message: 'ok',
      errorCode: 0,
    };
  } catch (_e) {
    return {
      outcome: 'error',
      items: [],
      total: 0,
      message: '收藏页面返回非 JSON 内容，已拒绝当作空列表',
      errorCode: -1,
    };
  }
}

/**
 * 解析新增 / 删除收藏响应
 */
export function parseFavoriteMutationResponse(raw: AccountTransportRawResponse): FavoriteMutationParseResult {
  if (raw.timedOut) {
    return {
      outcome: 'unknown_timeout',
      message: '收藏操作超时，请刷新「我的收藏」确认结果',
      errorCode: -2,
    };
  }
  if (raw.networkError.length > 0) {
    return {
      outcome: 'rejected',
      message: raw.networkError,
      errorCode: -1,
    };
  }
  const safety = checkRedirectSafety(raw);
  if (safety === 'login_redirect' || isLoginRedirectTarget(raw.finalUrl)) {
    return {
      outcome: 'unauthorized',
      message: SESSION_EXPIRED_MESSAGE,
      errorCode: 302,
    };
  }
  if (safety !== 'ok' && safety !== 'same_origin_redirect') {
    return {
      outcome: 'rejected',
      message: `拒绝不安全跳转(${safety})`,
      errorCode: -3,
    };
  }
  if (raw.statusCode === 401 || raw.statusCode === 403 || raw.statusCode === 302) {
    return {
      outcome: 'unauthorized',
      message: SESSION_EXPIRED_MESSAGE,
      errorCode: raw.statusCode,
    };
  }
  if (raw.statusCode < 200 || raw.statusCode >= 300) {
    return {
      outcome: 'rejected',
      message: `收藏操作失败(HTTP ${raw.statusCode})`,
      errorCode: raw.statusCode,
    };
  }
  try {
    const parsed = JSON.parse(raw.bodyText) as Record<string, Object>;
    const codeVal = parsed['code'];
    if (typeof codeVal !== 'number') {
      return {
        outcome: 'rejected',
        message: '收藏响应格式无效',
        errorCode: -1,
      };
    }
    const msg = String(parsed['msg'] ?? '');
    if (codeVal === 0) {
      return {
        outcome: 'ok',
        message: msg.length > 0 ? msg : 'ok',
        errorCode: 0,
      };
    }
    if (isUnauthorizedBusinessCode(codeVal)) {
      return {
        outcome: 'unauthorized',
        message: msg.length > 0 ? msg : SESSION_EXPIRED_MESSAGE,
        errorCode: codeVal,
      };
    }
    return {
      outcome: 'rejected',
      message: msg.length > 0 ? msg : `收藏操作失败(${codeVal})`,
      errorCode: codeVal,
    };
  } catch (_e) {
    return {
      outcome: 'rejected',
      message: '收藏响应解析失败',
      errorCode: -1,
    };
  }
}

export interface ConfirmedVoteRecord {
  likeType: string;
  oo: number;
  xx: number;
  sessionEpoch: number;
  seq: number;
}

/**
 * 纯逻辑投票状态协调器（由 VoteStore 持有并对外暴露，可直接独立单元测试）
 * - legacyMap：基线升级保留的设备级 voted_ids，永不归属账号
 * - sessionMap：当前有效账号会话的已投记录（按 sessionOwnerId 绑定，退出/关闭/换号即清）
 * - inFlight：列表与详情共用的单目标并发锁
 * - confirmed：服务端确认后的计数快照（按 seq 防较早回调覆盖）
 */
export class VoteStateCoordinator {
  private legacyMap: Map<string, string> = new Map();
  private sessionOwnerId: number = 0;
  private sessionMap: Map<string, string> = new Map();
  private inFlight: Set<string> = new Set();
  private confirmed: Map<string, ConfirmedVoteRecord> = new Map();
  private nextSeq: number = 1;

  static makeKey(commentId: number, dataType: string): string {
    return `${dataType}:${commentId}`;
  }

  loadLegacyFromJson(raw: string): void {
    this.legacyMap.clear();
    try {
      const obj = JSON.parse(raw) as Record<string, string>;
      const keys = Object.keys(obj);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const v = obj[k];
        if (v === 'pos' || v === 'neg') {
          this.legacyMap.set(k, v);
        }
      }
    } catch (_e) {
      this.legacyMap.clear();
    }
  }

  legacyToJson(): string {
    const obj: Record<string, string> = {};
    this.legacyMap.forEach((v: string, k: string) => {
      obj[k] = v;
    });
    return JSON.stringify(obj);
  }

  loadSessionFromJson(ownerId: number, raw: string): void {
    this.sessionOwnerId = ownerId > 0 ? ownerId : 0;
    this.sessionMap.clear();
    if (this.sessionOwnerId <= 0) {
      return;
    }
    try {
      const obj = JSON.parse(raw) as Record<string, string>;
      const keys = Object.keys(obj);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const v = obj[k];
        if (v === 'pos' || v === 'neg') {
          this.sessionMap.set(k, v);
        }
      }
    } catch (_e) {
      this.sessionMap.clear();
    }
  }

  sessionToJson(): string {
    const obj: Record<string, string> = {};
    this.sessionMap.forEach((v: string, k: string) => {
      obj[k] = v;
    });
    return JSON.stringify(obj);
  }

  getSessionOwnerId(): number {
    return this.sessionOwnerId;
  }

  bindSessionOwner(ownerId: number): boolean {
    if (ownerId <= 0) {
      this.clearSessionState();
      return true;
    }
    if (this.sessionOwnerId !== ownerId) {
      this.sessionOwnerId = ownerId;
      this.sessionMap.clear();
      this.confirmed.clear();
      return true;
    }
    return false;
  }

  clearSessionState(): void {
    this.sessionOwnerId = 0;
    this.sessionMap.clear();
    this.inFlight.clear();
    this.confirmed.clear();
  }

  getLegacyVote(commentId: number, dataType: string): string {
    return this.legacyMap.get(VoteStateCoordinator.makeKey(commentId, dataType)) ?? '';
  }

  getSessionVote(commentId: number, dataType: string): string {
    return this.sessionMap.get(VoteStateCoordinator.makeKey(commentId, dataType)) ?? '';
  }

  acquireLock(commentId: number, dataType: string): number {
    const key = VoteStateCoordinator.makeKey(commentId, dataType);
    if (this.inFlight.has(key)) {
      return 0;
    }
    this.inFlight.add(key);
    const seq = this.nextSeq;
    this.nextSeq = this.nextSeq + 1;
    return seq;
  }

  releaseLock(commentId: number, dataType: string): void {
    this.inFlight.delete(VoteStateCoordinator.makeKey(commentId, dataType));
  }

  isInFlight(commentId: number, dataType: string): boolean {
    return this.inFlight.has(VoteStateCoordinator.makeKey(commentId, dataType));
  }

  recordConfirmedVote(
    commentId: number,
    dataType: string,
    likeType: string,
    oo: number,
    xx: number,
    sessionEpoch: number,
    seq: number
  ): boolean {
    if (likeType !== 'pos' && likeType !== 'neg') {
      return false;
    }
    const key = VoteStateCoordinator.makeKey(commentId, dataType);
    const existing = this.confirmed.get(key);
    if (existing !== undefined && existing.seq > seq) {
      return false;
    }
    this.sessionMap.set(key, likeType);
    this.confirmed.set(key, {
      likeType: likeType,
      oo: oo,
      xx: xx,
      sessionEpoch: sessionEpoch,
      seq: seq,
    });
    return true;
  }

  getConfirmedVote(commentId: number, dataType: string, sessionEpoch: number): ConfirmedVoteRecord | null {
    const rec = this.confirmed.get(VoteStateCoordinator.makeKey(commentId, dataType));
    if (rec === undefined || rec.sessionEpoch !== sessionEpoch) {
      return null;
    }
    return rec;
  }
}
