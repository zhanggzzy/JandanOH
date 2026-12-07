import http from '@ohos.net.http';
import { DEFAULT_UA, SITE_ORIGIN, SITE_REFERER } from '../constants/Endpoints';
import { isJandanCookieDomain, redactSecrets } from './AuthCookieParser';
import { AuthSession } from './AuthSession';

export class HttpError extends Error {
  statusCode: number;

  constructor(message: string, statusCode: number = -1) {
    super(message);
    this.statusCode = statusCode;
  }
}

export class AuthRequiredError extends HttpError {
  constructor(message: string) {
    super(message, 403);
  }
}

interface ResponseBody {
  text: string;
  json: Record<string, Object> | null;
}

/** @ohos.net.http 轻量封装，统一处理站点会话与响应。 */
export class HttpClient {
  private static readonly TIMEOUT_MS: number = 15000;

  static async getJson(url: string): Promise<object> {
    const response = await HttpClient.request(url, http.RequestMethod.GET);
    return response.json ?? HttpClient.parseJson(response.text);
  }

  static async getText(url: string): Promise<string> {
    return (await HttpClient.request(url, http.RequestMethod.GET)).text;
  }

  static async postJson(url: string, body: object): Promise<object> {
    const response = await HttpClient.request(url, http.RequestMethod.POST, body);
    return response.json ?? HttpClient.parseJson(response.text);
  }

  private static parseJson(text: string): object {
    try {
      return JSON.parse(text) as object;
    } catch (_e) {
      throw new HttpError('JSON 解析失败');
    }
  }

  private static async request(url: string, method: http.RequestMethod, body?: object): Promise<ResponseBody> {
    if (!AuthSession.canRequest(url)) {
      throw new AuthRequiredError('账号功能未开启');
    }
    const header: Record<string, string> = {
      'User-Agent': DEFAULT_UA,
      'Referer': SITE_REFERER,
      'Accept': 'application/json, text/plain, */*',
    };
    const sameOrigin = isJandanCookieDomain(url);
    if (sameOrigin) {
      header['Origin'] = SITE_ORIGIN;
      header['X-Requested-With'] = 'XMLHttpRequest';
    }
    const revision = AuthSession.getRevision();
    const cookie = AuthSession.getCookieHeaderForUrl(url);
    if (cookie.length > 0) {
      header['Cookie'] = cookie;
    }
    const options: http.HttpRequestOptions = {
      method: method,
      header: header,
      usingCache: !sameOrigin,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: HttpClient.TIMEOUT_MS,
      readTimeout: HttpClient.TIMEOUT_MS,
    };
    if (body !== undefined) {
      header['Content-Type'] = 'application/json';
      options.extraData = JSON.stringify(body);
    }

    try {
      const request = http.createHttp();
      try {
        const response = await request.request(url, options);
        const status = response.responseCode;
        const text = typeof response.result === 'string' ? response.result : String(response.result);
        let data: Record<string, Object> | null = null;
        if (text.trimStart().startsWith('{')) {
          try {
            data = JSON.parse(text) as Record<string, Object>;
          } catch (_e) {
            // getText also supports responses that are not JSON.
          }
        }
        const msg = data?.['msg'];
        const safeMessage = typeof msg === 'string' ? HttpClient.safeServerMessage(msg, cookie) : '';
        if (status === 403 || data?.['code'] === 403) {
          await AuthSession.handleUnauthorized(revision, cookie.length > 0);
          throw new AuthRequiredError(safeMessage || '请登录煎蛋账号');
        }
        if (status < 200 || status >= 300) {
          throw new HttpError(`HTTP ${status}`, status);
        }
        if (data !== null && typeof msg === 'string' && msg !== safeMessage) {
          data['msg'] = safeMessage;
          return { text: JSON.stringify(data), json: data };
        }
        return { text: text, json: data };
      } finally {
        request.destroy();
      }
    } catch (e) {
      if (e instanceof HttpError) {
        throw e;
      }
      // Platform errors can include the request details.
      throw new HttpError('网络请求失败，请重试');
    }
  }

  private static safeServerMessage(message: string, cookie: string): string {
    let sanitized = redactSecrets(message);
    for (const part of cookie.split('; ')) {
      const separator = part.indexOf('=');
      const name = part.slice(0, separator);
      const value = part.slice(separator + 1);
      if ((name === 'egg_auth' || name === 'egg_data') && value.length > 0) {
        sanitized = sanitized.split(value).join('[REDACTED]');
      }
    }
    return sanitized;
  }
}
