import { webview } from '@kit.ArkWeb';
import {
  ACCOUNT_ORIGIN,
  AccountTransportRawResponse,
  createSanitizedSummary,
  formatSanitizedSummaryLine,
  isAllowedAccountApiPath,
  SanitizedRequestSummary
} from './AccountPolicy';

export const STORAGE_ACCOUNT_LOG_LINES: string = 'account_sanitized_log_lines';

interface PendingBridgeRequest {
  resolve: (raw: AccountTransportRawResponse) => void;
  timerId: number;
}

/**
 * 账号同源 HTTPS 传输层（基于独立隐藏 ArkWeb 上下文）
 *
 * 安全约束：
 * - 仅接受白名单内的 https://jandan.net 同源 API 路径
 * - 请求由浏览器内核携带同源会话（credentials: 'include'），应用代码不读取、不存储 Cookie / Token
 * - redirect: 'manual'，不自动跟随跨源或 HTTP 降级跳转
 * - 仅记录脱敏请求摘要（method、host、无查询参数 path、statusCode、outcome）
 */
export class AccountTransport {
  private static readonly REQUEST_TIMEOUT_MS: number = 15000;
  private static readonly MAX_LOG_ENTRIES: number = 40;

  private static controller: webview.WebviewController | null = null;
  private static bridgeReady: boolean = false;
  private static readyWaiters: Array<() => void> = [];
  private static pending: Map<string, PendingBridgeRequest> = new Map();
  private static reqCounter: number = 0;
  private static sanitizedLogs: SanitizedRequestSummary[] = [];

  static attachHost(controller: webview.WebviewController): void {
    AccountTransport.controller = controller;
    AccountTransport.bridgeReady = false;
  }

  static markHostReady(originUrl: string): void {
    if (!originUrl.startsWith(ACCOUNT_ORIGIN)) {
      AccountTransport.bridgeReady = false;
      return;
    }
    AccountTransport.bridgeReady = true;
    const waiters = AccountTransport.readyWaiters.slice();
    AccountTransport.readyWaiters = [];
    for (let i = 0; i < waiters.length; i++) {
      waiters[i]();
    }
  }

  static detachHost(): void {
    AccountTransport.controller = null;
    AccountTransport.bridgeReady = false;
    AccountTransport.abortAllPending('账号传输上下文已关闭');
  }

  static abortAllPending(reason: string): void {
    AccountTransport.pending.forEach((entry: PendingBridgeRequest, reqId: string) => {
      clearTimeout(entry.timerId);
      entry.resolve({
        statusCode: 0,
        finalUrl: '',
        redirectLocation: '',
        bodyText: '',
        timedOut: false,
        networkError: reason,
      });
      AccountTransport.pending.delete(reqId);
    });
  }

  /**
   * 仅供隐藏账号桥接 WebView 的受限 JS Proxy 回调结果，不开放任何读写本地存储/凭据能力
   */
  static handleBridgeCallback(requestId: string, payloadJson: string): void {
    const entry = AccountTransport.pending.get(requestId);
    if (entry === undefined) {
      return;
    }
    clearTimeout(entry.timerId);
    AccountTransport.pending.delete(requestId);
    try {
      const obj = JSON.parse(payloadJson) as Record<string, Object>;
      entry.resolve({
        statusCode: Number(obj['statusCode'] ?? 0),
        finalUrl: String(obj['finalUrl'] ?? ''),
        redirectLocation: String(obj['redirectLocation'] ?? ''),
        bodyText: String(obj['bodyText'] ?? ''),
        timedOut: obj['timedOut'] === true,
        networkError: String(obj['networkError'] ?? ''),
      });
    } catch (_e) {
      entry.resolve({
        statusCode: 0,
        finalUrl: '',
        redirectLocation: '',
        bodyText: '',
        timedOut: false,
        networkError: '桥接响应格式异常',
      });
    }
  }

  static recordSanitizedSummary(
    method: string,
    pathOrUrl: string,
    statusCode: number,
    outcome: string
  ): void {
    const item = createSanitizedSummary(method, pathOrUrl, statusCode, outcome);
    AccountTransport.sanitizedLogs.unshift(item);
    if (AccountTransport.sanitizedLogs.length > AccountTransport.MAX_LOG_ENTRIES) {
      AccountTransport.sanitizedLogs = AccountTransport.sanitizedLogs.slice(
        0,
        AccountTransport.MAX_LOG_ENTRIES
      );
    }
    AccountTransport.publishLogLines();
  }

  static getSanitizedLogs(): SanitizedRequestSummary[] {
    return AccountTransport.sanitizedLogs.slice();
  }

  static getRequestCount(): number {
    return AccountTransport.sanitizedLogs.length;
  }

  static clearSanitizedLogs(): void {
    AccountTransport.sanitizedLogs = [];
    AccountTransport.publishLogLines();
  }

  private static publishLogLines(): void {
    const lines: string[] = [];
    for (let i = 0; i < AccountTransport.sanitizedLogs.length; i++) {
      lines.push(formatSanitizedSummaryLine(AccountTransport.sanitizedLogs[i]));
    }
    try {
      AppStorage.setOrCreate(STORAGE_ACCOUNT_LOG_LINES, JSON.stringify(lines));
    } catch (_e) {
      // ignore outside UI
    }
  }

  private static waitForReady(timeoutMs: number): Promise<boolean> {
    if (AccountTransport.bridgeReady && AccountTransport.controller !== null) {
      return Promise.resolve(true);
    }
    return new Promise<boolean>((resolve: (v: boolean) => void) => {
      let settled = false;
      const timer = setTimeout(() => {
        if (!settled) {
          settled = true;
          resolve(false);
        }
      }, timeoutMs);
      AccountTransport.readyWaiters.push(() => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          resolve(AccountTransport.bridgeReady && AccountTransport.controller !== null);
        }
      });
    });
  }

  static async request(
    method: string,
    apiPath: string,
    body?: Record<string, Object>
  ): Promise<AccountTransportRawResponse> {
    const upperMethod = method.toUpperCase();
    if (!isAllowedAccountApiPath(apiPath)) {
      const blocked: AccountTransportRawResponse = {
        statusCode: 0,
        finalUrl: '',
        redirectLocation: '',
        bodyText: '',
        timedOut: false,
        networkError: '拒绝访问非白名单账号路径',
      };
      AccountTransport.recordSanitizedSummary(upperMethod, apiPath, 0, 'blocked_path');
      return blocked;
    }

    const ready = await AccountTransport.waitForReady(5000);
    if (!ready || AccountTransport.controller === null) {
      return {
        statusCode: 0,
        finalUrl: '',
        redirectLocation: '',
        bodyText: '',
        timedOut: false,
        networkError: '账号网络上下文尚未就绪，请稍后重试',
      };
    }

    AccountTransport.reqCounter = AccountTransport.reqCounter + 1;
    const reqId = `jd_req_${AccountTransport.reqCounter}_${Date.now()}`;
    const serializedBody = body !== undefined ? JSON.stringify(body) : '';

    const rawPromise = new Promise<AccountTransportRawResponse>(
      (resolve: (raw: AccountTransportRawResponse) => void) => {
        const timerId = setTimeout(() => {
          AccountTransport.pending.delete(reqId);
          resolve({
            statusCode: 0,
            finalUrl: '',
            redirectLocation: '',
            bodyText: '',
            timedOut: true,
            networkError: '',
          });
        }, AccountTransport.REQUEST_TIMEOUT_MS);
        AccountTransport.pending.set(reqId, { resolve: resolve, timerId: timerId });
      }
    );

    const js = AccountTransport.buildFetchScript(reqId, upperMethod, apiPath, serializedBody);
    try {
      AccountTransport.controller.runJavaScript(js).catch((_e: Error) => {
        AccountTransport.handleBridgeCallback(
          reqId,
          JSON.stringify({
            statusCode: 0,
            finalUrl: '',
            redirectLocation: '',
            bodyText: '',
            timedOut: false,
            networkError: '账号同源执行失败',
          })
        );
      });
    } catch (_e) {
      AccountTransport.handleBridgeCallback(
        reqId,
        JSON.stringify({
          statusCode: 0,
          finalUrl: '',
          redirectLocation: '',
          bodyText: '',
          timedOut: false,
          networkError: '账号同源上下文不可用',
        })
      );
    }

    return await rawPromise;
  }

  private static buildFetchScript(
    reqId: string,
    method: string,
    apiPath: string,
    serializedBody: string
  ): string {
    const reqIdLit = JSON.stringify(reqId);
    const methodLit = JSON.stringify(method);
    const pathLit = JSON.stringify(apiPath);
    const bodyLit = JSON.stringify(serializedBody);
    const originLit = JSON.stringify(ACCOUNT_ORIGIN);
    return `(function(){` +
      `var id=${reqIdLit};` +
      `function send(obj){try{if(window.__jandanBridge&&window.__jandanBridge.onResult){window.__jandanBridge.onResult(id,JSON.stringify(obj));}}catch(e){}}` +
      `if(window.location.origin!==${originLit}){send({statusCode:0,finalUrl:window.location.href||'',redirectLocation:'',bodyText:'',timedOut:false,networkError:'origin_mismatch'});return;}` +
      `var opts={method:${methodLit},credentials:'include',redirect:'manual',headers:{'X-Requested-With':'XMLHttpRequest','Accept':'application/json, text/plain, */*'}};` +
      `var rawBody=${bodyLit};` +
      `if(rawBody&&rawBody.length>0){opts.headers['Content-Type']='application/json';opts.body=rawBody;}` +
      `fetch(${pathLit},opts).then(function(res){` +
      `if(res.type==='opaqueredirect'||(res.status>=300&&res.status<400)){` +
      `var loc='';try{loc=res.headers.get('location')||'';}catch(e){}` +
      `send({statusCode:res.status||302,finalUrl:res.url||'',redirectLocation:loc,bodyText:'',timedOut:false,networkError:''});return;` +
      `}` +
      `return res.text().then(function(t){send({statusCode:res.status,finalUrl:res.url||'',redirectLocation:'',bodyText:t,timedOut:false,networkError:''});});` +
      `}).catch(function(err){send({statusCode:0,finalUrl:'',redirectLocation:'',bodyText:'',timedOut:false,networkError:(err&&err.message)?String(err.message):'网络请求失败'});});` +
      `})();`;
  }
}
