import http from '@ohos.net.http';
import { DEFAULT_UA, SITE_REFERER } from '../constants/Endpoints';

export class HttpError extends Error {
  statusCode: number;

  constructor(message: string, statusCode: number = -1) {
    super(message);
    this.statusCode = statusCode;
  }
}

/**
 * @ohos.net.http 轻量封装：统一 UA + Referer + HTTPS JSON GET/POST
 */
export class HttpClient {
  private static readonly TIMEOUT_MS: number = 15000;

  static async getJson(url: string): Promise<object> {
    const text = await HttpClient.getText(url);
    try {
      return JSON.parse(text) as object;
    } catch (e) {
      throw new HttpError(`JSON 解析失败: ${url}`, -1);
    }
  }

  static async getText(url: string): Promise<string> {
    const request = http.createHttp();
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'User-Agent': DEFAULT_UA,
          'Referer': SITE_REFERER,
          'Accept': 'application/json, text/plain, */*',
        },
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: HttpClient.TIMEOUT_MS,
        readTimeout: HttpClient.TIMEOUT_MS,
      });

      const code = response.responseCode;
      if (code < 200 || code >= 300) {
        throw new HttpError(`HTTP ${code}: ${url}`, code);
      }

      const result = response.result;
      if (typeof result === 'string') {
        return result;
      }
      return String(result);
    } finally {
      request.destroy();
    }
  }

  static async postJson(url: string, body: object): Promise<object> {
    const request = http.createHttp();
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.POST,
        header: {
          'User-Agent': DEFAULT_UA,
          'Referer': SITE_REFERER,
          'Accept': 'application/json, text/plain, */*',
          'Content-Type': 'application/json',
        },
        extraData: JSON.stringify(body),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: HttpClient.TIMEOUT_MS,
        readTimeout: HttpClient.TIMEOUT_MS,
      });

      const code = response.responseCode;
      if (code < 200 || code >= 300) {
        throw new HttpError(`HTTP ${code}: ${url}`, code);
      }

      const result = response.result;
      const text = typeof result === 'string' ? result : String(result);
      try {
        return JSON.parse(text) as object;
      } catch (e) {
        throw new HttpError(`JSON 解析失败: ${url}`, -1);
      }
    } finally {
      request.destroy();
    }
  }
}
