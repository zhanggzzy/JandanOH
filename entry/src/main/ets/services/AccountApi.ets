import {
  ACCOUNT_API_FAVORITE_ADD,
  ACCOUNT_API_FAVORITE_DELETE,
  ACCOUNT_API_FAVORITES_LIST,
  ACCOUNT_API_VOTE,
  AccountVoteParseResult,
  evaluateAccountGate,
  FavoriteMutationParseResult,
  FavoritesListParseResult,
  parseAccountVoteResponse,
  parseFavoriteMutationResponse,
  parseFavoritesListResponse
} from './AccountPolicy';
import { AccountSession } from './AccountSession';
import { AccountTransport } from './AccountTransport';

/**
 * 账号态写操作与受保护读 API 封装：
 * 所有调用均经共用门禁 + 同源 ArkWeb 会话传输 + epoch 防串会话 + 失效自动回退未登录
 */
export class AccountApi {
  static async vote(
    commentId: number,
    likeType: string,
    dataType: string = 'comment'
  ): Promise<AccountVoteParseResult> {
    const gate = evaluateAccountGate(AccountSession.isAccountEnabled(), AccountSession.isLoggedIn());
    if (gate.decision !== 'allowed') {
      return {
        outcome: gate.decision === 'unauthenticated' ? 'unauthorized' : 'rejected',
        error: -10,
        msg: gate.message,
        commentId: commentId,
      };
    }

    const epoch = AccountSession.getSessionEpoch();
    const body: Record<string, Object> = {
      'comment_id': commentId,
      'like_type': likeType,
      'data_type': dataType,
    };
    const raw = await AccountTransport.request('POST', ACCOUNT_API_VOTE, body);
    const parsed = parseAccountVoteResponse(raw, commentId);
    AccountTransport.recordSanitizedSummary('POST', ACCOUNT_API_VOTE, raw.statusCode, parsed.outcome);

    if (epoch !== AccountSession.getSessionEpoch() || !AccountSession.isAccountEnabled()) {
      return {
        outcome: 'rejected',
        error: -11,
        msg: '会话已变更，操作结果已丢弃',
        commentId: commentId,
      };
    }

    if (parsed.outcome === 'unauthorized') {
      await AccountSession.handleSessionExpired(epoch, parsed.msg);
    }
    return parsed;
  }

  static async fetchFavorites(page: number = 1): Promise<FavoritesListParseResult> {
    const gate = evaluateAccountGate(AccountSession.isAccountEnabled(), AccountSession.isLoggedIn());
    if (gate.decision !== 'allowed') {
      return {
        outcome: gate.decision === 'unauthenticated' ? 'unauthorized' : 'error',
        items: [],
        total: 0,
        message: gate.message,
        errorCode: -10,
      };
    }

    const safePage = page > 0 ? Math.floor(page) : 1;
    const epoch = AccountSession.getSessionEpoch();
    const path = `${ACCOUNT_API_FAVORITES_LIST}?page=${safePage}`;
    const raw = await AccountTransport.request('GET', path);
    const parsed = parseFavoritesListResponse(raw);
    AccountTransport.recordSanitizedSummary('GET', ACCOUNT_API_FAVORITES_LIST, raw.statusCode, parsed.outcome);

    if (epoch !== AccountSession.getSessionEpoch() || !AccountSession.isAccountEnabled()) {
      return {
        outcome: 'error',
        items: [],
        total: 0,
        message: '会话已变更',
        errorCode: -11,
      };
    }

    if (parsed.outcome === 'unauthorized') {
      await AccountSession.handleSessionExpired(epoch, parsed.message);
    }
    return parsed;
  }

  static async addFavorite(commentId: number): Promise<FavoriteMutationParseResult> {
    const gate = evaluateAccountGate(AccountSession.isAccountEnabled(), AccountSession.isLoggedIn());
    if (gate.decision !== 'allowed') {
      return {
        outcome: gate.decision === 'unauthenticated' ? 'unauthorized' : 'rejected',
        message: gate.message,
        errorCode: -10,
      };
    }

    const epoch = AccountSession.getSessionEpoch();
    const body: Record<string, Object> = {
      'comment_id': commentId,
    };
    const raw = await AccountTransport.request('POST', ACCOUNT_API_FAVORITE_ADD, body);
    const parsed = parseFavoriteMutationResponse(raw);
    AccountTransport.recordSanitizedSummary('POST', ACCOUNT_API_FAVORITE_ADD, raw.statusCode, parsed.outcome);

    if (epoch !== AccountSession.getSessionEpoch() || !AccountSession.isAccountEnabled()) {
      return {
        outcome: 'rejected',
        message: '会话已变更，操作结果已丢弃',
        errorCode: -11,
      };
    }

    if (parsed.outcome === 'unauthorized') {
      await AccountSession.handleSessionExpired(epoch, parsed.message);
      return parsed;
    }

    if (parsed.outcome === 'ok') {
      AccountSession.markCommentFavoritedInSession(commentId, epoch);
    }
    return parsed;
  }

  static async deleteFavorite(favoriteId: number, commentId: number = 0): Promise<FavoriteMutationParseResult> {
    const gate = evaluateAccountGate(AccountSession.isAccountEnabled(), AccountSession.isLoggedIn());
    if (gate.decision !== 'allowed') {
      return {
        outcome: gate.decision === 'unauthenticated' ? 'unauthorized' : 'rejected',
        message: gate.message,
        errorCode: -10,
      };
    }

    const epoch = AccountSession.getSessionEpoch();
    const body: Record<string, Object> = {
      'favorite_id': favoriteId,
    };
    const raw = await AccountTransport.request('POST', ACCOUNT_API_FAVORITE_DELETE, body);
    const parsed = parseFavoriteMutationResponse(raw);
    AccountTransport.recordSanitizedSummary(
      'POST',
      ACCOUNT_API_FAVORITE_DELETE,
      raw.statusCode,
      parsed.outcome
    );

    if (epoch !== AccountSession.getSessionEpoch() || !AccountSession.isAccountEnabled()) {
      return {
        outcome: 'rejected',
        message: '会话已变更，操作结果已丢弃',
        errorCode: -11,
      };
    }

    if (parsed.outcome === 'unauthorized') {
      await AccountSession.handleSessionExpired(epoch, parsed.message);
      return parsed;
    }

    if (parsed.outcome === 'ok' && commentId > 0) {
      AccountSession.unmarkCommentFavoritedInSession(commentId, epoch);
    }
    return parsed;
  }
}
