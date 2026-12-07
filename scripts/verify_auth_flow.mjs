import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { registerHooks, stripTypeScriptTypes } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = new URL('../', import.meta.url);
const ets = new URL('entry/src/main/ets/', root);
const baseline = '95fac682598f1e6d5830810e9a2cca6f85b5804a';
const source = (path) => readFileSync(new URL(path, ets), 'utf8');
const git = (...args) => execFileSync('git', args, { cwd: root, encoding: 'utf8' });
const mock = {};
globalThis.authVerificationMocks = mock;

registerHooks({
  resolve(specifier, context, next) {
    if (specifier.startsWith('@kit.') || specifier.startsWith('@ohos.')) {
      return { url: 'auth-mock:' + specifier, shortCircuit: true };
    }
    if (specifier.startsWith('.') && context.parentURL?.includes('.ets')) {
      const url = new URL(specifier + '.ets', context.parentURL);
      if (existsSync(fileURLToPath(url))) {
        url.search = new URL(context.parentURL).search;
        return { url: url.href, shortCircuit: true };
      }
    }
    return next(specifier, context);
  },
  load(url, context, next) {
    if (url.startsWith('auth-mock:')) {
      const names = {
        '@kit.ArkTS': 'util',
        '@kit.AssetStoreKit': 'asset',
        '@kit.ArkWeb': 'webview',
        '@kit.PerformanceAnalysisKit': 'hilog',
        '@kit.AbilityKit': 'common',
        '@kit.BasicServicesKit': 'BusinessError',
        '@kit.ArkUI': 'promptAction'
      };
      const module = url.slice('auth-mock:'.length);
      const binding = names[module];
      const ref = 'globalThis.authVerificationMocks';
      const code = binding ? 'export const ' + binding + ' = ' + ref + '.' + binding
        : 'export default ' + ref + '[' + JSON.stringify(module) + ']';
      return { format: 'module', source: code, shortCircuit: true };
    }
    if (new URL(url).pathname.endsWith('.ets')) {
      return {
        format: 'module',
        source: stripTypeScriptTypes(readFileSync(new URL(url), 'utf8')),
        shortCircuit: true
      };
    }
    return next(url, context);
  }
});

const state = {};
const mockResponse = (data, responseCode = 200) => ({ responseCode, result: JSON.stringify(data) });
const denied = { code: 403, msg: '请登录煎蛋账号', data: null };
const member = { id: 42, nickname: '验证账号', membership: 1 };
const fixtureCookies = { egg_auth: 'mock-only-auth', egg_data: 'mock-only-data', egg_login_uid: '42' };
const noAsset = () => Object.assign(new Error('mock unavailable'), { code: 24000001 });

function resetMocks() {
  Object.assign(state, {
    app: new Map(), prefs: new Map(), assetValue: undefined, assetUnavailable: false, events: [],
    requests: [], destroyed: 0, dialogs: [], route: '', authStorageOpens: 0, webCookieReads: 0, respond: () => mockResponse({ code: 0, data: member })
  });
  globalThis.AppStorage = {
    setOrCreate(key, value) {
      state.events.push('app:' + key);
      state.app.set(key, value);
    },
    get: (key) => state.app.get(key)
  };
  globalThis.AlertDialog = { show: (dialog) => state.dialogs.push(dialog) };
  Object.assign(mock, {
    asset: {
      Tag: { ALIAS: 1, SECRET: 2, RETURN_TYPE: 3, CONFLICT_RESOLUTION: 4, ACCESSIBILITY: 5 },
      ReturnType: { ALL: 0 }, ConflictResolution: { OVERWRITE: 0 },
      Accessibility: { DEVICE_FIRST_UNLOCKED: 2 }, ErrorCode: { NOT_FOUND: 24000002 },
      async add(attributes) {
        if (state.assetUnavailable) throw noAsset();
        state.assetValue = attributes.get(2);
      },
      async query() {
        if (state.assetUnavailable) throw noAsset();
        return state.assetValue ? [new Map([[2, state.assetValue]])] : [];
      },
      async remove() {
        state.events.push('asset:remove');
        if (state.assetUnavailable) throw noAsset();
        state.assetValue = undefined;
      }
    },
    webview: {
      WebviewController: class {
        static initializeWebEngine() { state.events.push('web:init'); }
      },
      WebCookieManager: {
        clearAllCookiesSync: () => state.events.push('web:clear'),
        fetchCookieSync() {
          state.webCookieReads++;
          return '';
        },
        saveCookieAsync: async () => { state.events.push('web:flush'); }
      }
    },
    util: {
      TextEncoder: class { encodeInto(text) { return new TextEncoder().encode(text); } },
      TextDecoder: { create: () => ({ decodeToString: (bytes) => new TextDecoder().decode(bytes) }) }
    },
    hilog: { warn() {} },
    promptAction: { showToast() {} },
    '@ohos.router': {
      RouterMode: { Single: 1 }, pushUrl: async ({ url }) => { state.route = url; }
    },
    '@ohos.data.preferences': {
      async getPreferences(_context, name) {
        if (name === 'jandan_oh_auth') state.authStorageOpens++;
        if (!state.prefs.has(name)) state.prefs.set(name, new Map());
        const values = state.prefs.get(name);
        return {
          get: async (key, fallback) => values.get(key) ?? fallback,
          put: async (key, value) => {
            if (key === 'account_enabled') state.events.push('prefs:account_enabled:' + value);
            values.set(key, value);
          },
          delete: async (key) => { values.delete(key); },
          flush: async () => { state.events.push('prefs:flush'); }
        };
      }
    },
    '@ohos.net.http': {
      RequestMethod: { GET: 'GET', POST: 'POST' }, HttpDataType: { STRING: 0 },
      createHttp: () => ({
        async request(url, options) {
          const request = {
            url, headers: options.header, method: options.method,
            usingCache: options.usingCache, body: options.extraData && JSON.parse(options.extraData)
          };
          state.requests.push(request);
          return state.respond(request);
        },
        destroy() { state.destroyed++; }
      })
    }
  });
}

let moduleVersion = 0;
function loadProduct(path) {
  return import(new URL(path + '.ets?v=' + moduleVersion, ets));
}

async function sessionFixture(restart = false, enabled = true) {
  if (restart) {
    state.app.clear();
  } else {
    resetMocks();
    if (enabled) state.prefs.set('jandan_oh_prefs', new Map([['account_enabled', true]]));
  }
  moduleVersion++;
  const { AuthSession } = await loadProduct('services/AuthSession');
  const { AppPreferences } = await loadProduct('services/AppPreferences');
  const { AuthRequiredError, HttpClient } = await loadProduct('services/HttpClient');
  const { JandanApi } = await loadProduct('services/JandanApi');
  const { AuthGuard } = await loadProduct('utils/AuthGuard');
  const endpoints = await loadProduct('constants/Endpoints');
  const { buildCookieHeader } = await loadProduct('services/AuthCookieParser');
  const cookie = buildCookieHeader(fixtureCookies);
  await AppPreferences.init({});
  if (AppPreferences.isAccountEnabled()) await AuthSession.init({});
  return {
    AppPreferences, AuthSession, AuthRequiredError, HttpClient, JandanApi, AuthGuard, endpoints, cookie,
    login: () => AuthSession.completeWebLogin(cookie)
  };
}

// Execute the component's real event methods. ArkUI rendering and decorators require the device SDK.
function componentLogic(file, name, globals) {
  let text = source(file).split('struct ' + name + ' {')[1];
  text = text.split(/\n  (?:@Builder|build\(\))/)[0];
  text = text.replace(/@(StorageLink|StorageProp|Watch)\([^)]*\)\s*|@(State|Prop)\s*/g, '');
  const code = stripTypeScriptTypes('(class ' + name + ' {' + text + '})');
  return new Function(...Object.keys(globals), 'return ' + code)(...Object.values(globals));
}

function live(endpoints, method, url, body) {
  const headers = [
    '--user-agent', endpoints.DEFAULT_UA, '--referer', endpoints.SITE_REFERER,
    '--header', 'Accept: application/json'
  ];
  if (url.startsWith(endpoints.SITE_REFERER)) {
    headers.push('--header', 'Origin: ' + endpoints.SITE_ORIGIN, '--header', 'X-Requested-With: XMLHttpRequest');
  }
  const args = ['-q', '--silent', '--show-error', '--max-time', '15', '--request', method, ...headers];
  if (body) args.push('--header', 'Content-Type: application/json', '--data', JSON.stringify(body));
  const raw = execFileSync('curl', [...args, '--write-out', '\n%{http_code}', url], { encoding: 'utf8' });
  const split = raw.lastIndexOf('\n');
  const status = Number(raw.slice(split + 1));
  console.log(method, url, 'HTTP', status);
  // Validate the response without printing headers or untrusted response text.
  const payload = raw.slice(0, split);
  assert.match(payload, /^\s*\{/, 'response must be a JSON object');
  return { status, json: JSON.parse(payload) };
}

function unauthorizedProbe(endpoints, method, url, body) {
  const { json, status } = live(endpoints, method, url, body);
  assert.equal(status, 403);
  assert.equal(json.code, 403);
  console.log('JSON code=403');
}

function assertGuard(file, action, call) {
  const text = source(file);
  const guard = text.indexOf("AuthGuard.requireLogin('" + action + "')");
  assert.ok(guard >= 0 && guard < text.indexOf(call), file + ': guard precedes write');
  assert.match(text, /instanceof AuthRequiredError[\s\S]*?AuthGuard\.promptLoginDialog/);
}

async function ac1() {
  const fixture = await sessionFixture();
  const { AuthSession, HttpClient, AuthRequiredError, AuthGuard, endpoints } = fixture;
  assertGuard('components/VoteBar.ets', 'OO/XX 投票', 'JandanApi.vote(');
  assertGuard('components/FeedCard.ets', '收藏', 'JandanApi.addFavorite(');
  assertGuard('pages/feed/FeedDetailPage.ets', '收藏', 'JandanApi.addFavorite(');
  assert.equal(AuthGuard.requireLogin('收藏'), false);
  assert.equal(state.requests.length, 0);
  assert.equal(state.dialogs[0].title, '需要登录');
  state.dialogs[0].secondaryButton.action();
  assert.equal(state.route, 'pages/account/LoginPage');

  for (const [method, status, body] of [
    ['getText', 403, { msg: denied.msg }],
    ['getJson', 200, denied],
    ['postJson', 200, denied]
  ]) {
    state.respond = () => mockResponse({ code: 0, data: member });
    await fixture.login();
    state.respond = () => mockResponse(body, status);
    await assert.rejects(HttpClient[method](endpoints.favoriteListUrl(1), {}), AuthRequiredError);
    assert.equal(AuthSession.isLoggedIn(), false);
    assert.equal(state.app.get('auth_logged_in'), false);
    assert.equal(AuthSession.getCookieHeaderForUrl(endpoints.favoriteListUrl(1)), '');
    assert.equal(state.assetValue, undefined);
  }
  console.log('PASS login dialog and route, HTTP/JSON 403, typed error, local invalidation');
  unauthorizedProbe(endpoints, 'GET', endpoints.memberInfoUrl());
  unauthorizedProbe(endpoints, 'GET', endpoints.favoriteListUrl(1));
  unauthorizedProbe(endpoints, 'POST', endpoints.favoriteAddUrl(), { comment_id: 1 });
}

async function ac2() {
  const { endpoints, login, HttpClient, JandanApi, cookie } = await sessionFixture();
  assert.equal(endpoints.SITE_API, 'https://jandan.net/api');
  for (const file of git('ls-files', 'entry/src/main/ets').trim().split('\n')) {
    const text = readFileSync(new URL(file, root), 'utf8');
    assert.doesNotMatch(text, /https?:\/\/i\.jandan\.net\/api(?=[/'"`]|$)/, file);
  }
  await login();
  state.respond = () => mockResponse({ error: 0, msg: 'success', comment_id: 1 });
  assert.equal((await JandanApi.vote(1, 'pos')).ok, true);
  const request = state.requests.at(-1);
  assert.equal(request.url, endpoints.voteUrl());
  assert.equal(request.method, 'POST');
  assert.deepEqual(request.body, { comment_id: 1, like_type: 'pos', data_type: 'comment' });
  assert.ok(request.headers.Cookie === cookie);
  assert.equal(request.headers.Origin, 'https://jandan.net');
  assert.equal(request.headers['X-Requested-With'], 'XMLHttpRequest');
  assert.equal(request.usingCache, false);
  for (const url of [
    'https://api.jandan.net/api/v1/top/4hr', 'https://img.wangmoyu.com/file.jpg',
    'https://jandan.net.example.org/', 'https://jandan.net@evil.example/', 'http://jandan.net/',
    'https://jandan.net:444/', 'https://jandan.net\\@evil.example/'
  ]) {
    await HttpClient.getText(url);
    const { headers } = state.requests.at(-1);
    assert.equal('Cookie' in headers, false);
    assert.equal('Origin' in headers, false);
  }
  console.log('PASS HTTPS site write, request headers, cache bypass, third-party and malformed URLs excluded');
  const { json, status } = live(endpoints, 'POST', endpoints.voteUrl(), request.body);
  assert.equal(status, 200);
  assert.equal(typeof json.error, 'number');
  assert.equal(typeof json.msg, 'string');
  assert.equal(typeof json.comment_id, 'number');
  console.log('JSON fields present: error, msg, comment_id');
}

async function ac3() {
  const fixture = await sessionFixture();
  const { AuthGuard, AuthRequiredError, AuthSession, JandanApi, endpoints } = fixture;
  await fixture.login();
  const { VoteStore } = await loadProduct('services/VoteStore');
  const { AppPreferences } = await loadProduct('services/AppPreferences');
  const VoteBar = componentLogic('components/VoteBar.ets', 'VoteBar', {
    AuthGuard, AuthRequiredError, AuthSession, JandanApi, VoteStore, AppPreferences, getContext: () => ({})
  });
  const newBar = (id) => {
    const bar = Object.assign(new VoteBar(), { commentId: id, uid: member.id, oo: 8, xx: 4 });
    bar.aboutToAppear();
    return bar;
  };
  const bar = newBar(301);
  let published;
  bar.onVoted = (...args) => { published = args; };
  state.respond = ({ method }) => method === 'POST'
    ? mockResponse({ error: 0, msg: 'success', comment_id: 301 })
    : mockResponse({ code: 0, data: { id: 301, vote_positive: 17, vote_negative: 5 } });
  await bar.doVote('pos');
  assert.equal(state.requests.at(-1).url, endpoints.commentInfoUrl(301));
  assert.deepEqual([bar.ooLocal, bar.xxLocal], [17, 5]);
  assert.deepEqual(published, ['pos', 17, 5]);

  const rejected = newBar(302);
  state.respond = () => mockResponse({ error: 1, msg: '您已经投过票了', comment_id: 0 });
  await rejected.doVote('neg');
  assert.deepEqual([rejected.ooLocal, rejected.xxLocal, rejected.voted], [8, 4, '']);
  assert.equal(rejected.tip, '您已经投过票了');

  const tucao = newBar(303);
  tucao.dataType = 'tucao';
  tucao.aboutToAppear();
  tucao.onRefreshRequired = async (id) => {
    assert.equal(id, 303);
    return { vote_positive: 8, vote_negative: 9 };
  };
  state.respond = () => mockResponse({ error: 0, msg: 'success', comment_id: 303 });
  await tucao.doVote('neg');
  assert.equal(tucao.xxLocal, 9);
  assert.match(source('pages/feed/FeedDetailPage.ets'),
    /refreshTucao[\s\S]*JandanApi\.fetchTucaoList[\s\S]*onRefreshRequired:[^\n]*this\.refreshTucao/);

  const retry = newBar(304);
  state.respond = ({ method }) => {
    if (method === 'GET') throw new Error('mock timeout');
    return mockResponse({ error: 0, msg: 'success', comment_id: 304 });
  };
  await retry.doVote('pos');
  assert.equal(retry.ooLocal, 8);
  assert.match(retry.tip, /刷新失败/);
  state.respond = () => mockResponse({ code: 0, data: { id: 304, vote_positive: 15, vote_negative: 6 } });
  await retry.doVote('pos');
  assert.equal(state.requests.at(-1).method, 'GET');
  assert.equal(retry.ooLocal, 15);
  console.log('PASS server counts for comment and tucao, rollback with server reason, refresh retry without resubmitting');

  const { CategoryIds } = await loadProduct('services/CategoryIds');
  const feed = live(endpoints, 'GET', endpoints.commentListUrl(CategoryIds.PIC));
  assert.equal(feed.status, 200);
  const latestId = feed.json.data?.[0]?.id;
  assert.ok(Number.isSafeInteger(latestId) && latestId > 0);
  const { json, status } = live(endpoints, 'GET', endpoints.commentInfoUrl(latestId));
  assert.equal(status, 200);
  assert.equal(json.code, 0);
  assert.equal(json.data.id, latestId);
  assert.ok(Number.isFinite(json.data.vote_positive));
  assert.ok(Number.isFinite(json.data.vote_negative));
  console.log('JSON code=0; vote_positive=' + json.data.vote_positive + '; vote_negative=' + json.data.vote_negative);
}

async function ac4() {
  let fixture = await sessionFixture();
  const { endpoints } = fixture;
  const page = source('pages/account/LoginPage.ets');
  assert.equal(endpoints.LOGIN_PAGE_URL, 'https://jandan.net/member/login');
  assert.match(page, /Web\(\{ src: LOGIN_PAGE_URL/);
  assert.match(page, /fetchCookieSync\(SITE_ORIGIN\)/);
  assert.match(page, /AuthSession\.completeWebLogin/);
  assert.doesNotMatch(page, /runJavaScript|addJavaScriptProxy|querySelector|password/);
  assert.match(source('entryability/EntryAbility.ets'), /AuthSession\.init\(this\.context\)/);
  assert.match(source('services/AuthStorage.ets'), /@kit\.AssetStoreKit[\s\S]*'jandan_oh_auth'/);
  assert.doesNotMatch(source('services/HttpClient.ets'), /WebCookieManager/);

  await fixture.login();
  assert.ok(state.assetValue instanceof Uint8Array);
  assert.equal(state.prefs.get('jandan_oh_auth').has('session'), false);
  state.app.clear();
  fixture = await sessionFixture(true);
  assert.equal(fixture.AuthSession.isLoggedIn(), true);
  assert.equal(state.app.get('auth_nickname'), member.nickname);
  assert.equal(state.app.get('auth_uid'), member.id);

  state.respond = ({ url, method }) => {
    assert.equal(url, endpoints.memberLogoutUrl());
    assert.equal(method, 'GET');
    state.events.push('http:logout');
    throw new Error('mock network error');
  };
  state.events.length = 0;
  await fixture.AuthSession.logout();
  assert.deepEqual(state.events, [
    'http:logout', 'web:init', 'web:clear', 'web:flush', 'asset:remove', 'prefs:flush',
    'app:auth_nickname', 'app:auth_uid', 'app:auth_logged_in'
  ]);
  assert.equal(state.assetValue, undefined);
  assert.equal(state.app.get('auth_logged_in'), false);
  assert.equal(state.app.get('auth_nickname'), '');
  assert.equal(state.app.get('auth_uid'), 0);
  assert.equal(fixture.AuthSession.getCookieHeaderForUrl(endpoints.voteUrl()), '');

  fixture = await sessionFixture();
  await fixture.login();
  const inaccessibleAsset = state.assetValue;
  state.assetUnavailable = true;
  await fixture.login();
  assert.ok(state.prefs.get('jandan_oh_auth').has('session'));
  fixture = await sessionFixture(true);
  assert.equal(fixture.AuthSession.isLoggedIn(), true);
  await fixture.AuthSession.logout();
  assert.equal(state.assetValue, inaccessibleAsset);
  state.assetUnavailable = false;
  fixture = await sessionFixture(true);
  assert.equal(fixture.AuthSession.isLoggedIn(), false);
  assert.ok(!state.prefs.get('jandan_oh_auth').get('session').includes(fixtureCookies.egg_auth));

  state.respond = () => mockResponse(denied, 403);
  const hint = 'egg_login_uid' + '=42';
  await assert.rejects(fixture.AuthSession.completeWebLogin(hint), /HttpOnly/);
  assert.equal(fixture.AuthSession.getCookieHeaderForUrl(endpoints.memberInfoUrl()), '');
  fixture = await sessionFixture();
  await fixture.login();
  state.respond = () => mockResponse(denied, 403);
  fixture = await sessionFixture(true);
  await new Promise(setImmediate);
  assert.equal(fixture.AuthSession.isLoggedIn(), false);
  assert.equal(state.assetValue, undefined);
  console.log('PASS both storage tiers, invalid-cache cleanup, ordered logout, and explicit HttpOnly failure');

  const { json, status } = live(endpoints, 'GET', endpoints.memberLogoutUrl());
  assert.equal(status, 200);
  assert.equal(json.code, 0);
  console.log('JSON code=0');
}

async function ac5() {
  const fixture = await sessionFixture();
  const { AuthSession, AuthGuard, AuthRequiredError, JandanApi, endpoints } = fixture;
  await fixture.login();
  const { FavoriteItem } = await loadProduct('models/FavoriteItem');
  const FavoritesPage = componentLogic('pages/account/FavoritesPage.ets', 'FavoritesPage', {
    AuthSession, AuthGuard, AuthRequiredError, JandanApi
  });
  const first = {
    id: 600, comment_id: 125, comment_author: '作者', post_title: '板块',
    comment_date: '2026-01-01', comment_content: '<p>正文</p>'
  };
  const second = { ...first, id: 601, comment_id: 126 };
  assert.deepEqual({ ...FavoriteItem.fromJsonArray([first])[0] }, first);
  let removed = false;
  state.respond = ({ url }) => {
    if (url === endpoints.favoriteListUrl(1)) {
      return mockResponse({ code: 0, data: { total: removed ? 1 : 21, list: [removed ? second : first] } });
    }
    if (url === endpoints.favoriteListUrl(2)) {
      return mockResponse({ code: 0, data: { total: 21, list: [second] } });
    }
    if (url === endpoints.favoriteDeleteUrl()) removed = true;
    return mockResponse({ code: 0 });
  };
  state.requests.length = 0;
  await JandanApi.addFavorite(first.comment_id);
  const page = new FavoritesPage();
  page.visible = true;
  await page.loadNextPage();
  assert.equal(page.more, true);
  await page.loadNextPage();
  assert.deepEqual(page.items.map((item) => item.id), [600, 601]);
  await page.removeFavorite(page.items[0]);
  assert.deepEqual(page.items.map((item) => item.id), [601]);
  assert.deepEqual(state.requests.map(({ method, url, body }) => [method, url, body]), [
    ['POST', endpoints.favoriteAddUrl(), { comment_id: 125 }],
    ['GET', endpoints.favoriteListUrl(1), undefined],
    ['GET', endpoints.favoriteListUrl(2), undefined],
    ['POST', endpoints.favoriteDeleteUrl(), { favorite_id: 600 }],
    ['GET', endpoints.favoriteListUrl(1), undefined]
  ]);

  state.respond = () => mockResponse(denied, 403);
  await page.removeFavorite(page.items[0]);
  assert.equal(state.dialogs.at(-1).title, '需要登录');
  assert.equal(AuthSession.isLoggedIn(), false);
  for (const file of ['components/FeedCard.ets', 'pages/feed/FeedDetailPage.ets']) {
    assert.match(source(file), /\.onClick\(\(\) => this\.addFavorite\(/);
  }
  assert.match(source('pages/settings/SettingsPage.ets'), /router\.pushUrl\(\{ url: 'pages\/account\/FavoritesPage'/);
  assert.match(source('pages/account/FavoritesPage.ets'), /this\.confirmDelete\(item\)/);
  console.log('PASS model parsing, add/list/page/delete/refresh methods, typed 403 and settings/card/detail entries');

  unauthorizedProbe(endpoints, 'POST', endpoints.favoriteAddUrl(), { comment_id: 1 });
  unauthorizedProbe(endpoints, 'POST', endpoints.favoriteDeleteUrl(), { favorite_id: 1 });
  unauthorizedProbe(endpoints, 'GET', endpoints.favoriteListUrl(1));
}

async function ac6() {
  const fixture = await sessionFixture();
  const { parseSessionCookies, buildCookieHeader, redactSecrets } = await loadProduct('services/AuthCookieParser');
  assert.deepEqual(parseSessionCookies(fixture.cookie + '; other=ignored; egg_data=bad\r\nheader'),
    fixtureCookies);
  const authWithPadding = buildCookieHeader({ egg_auth: 'mock-with-padding==' });
  assert.equal(parseSessionCookies(authWithPadding).egg_auth, 'mock-with-padding==');
  assert.equal(buildCookieHeader({ egg_auth: 'mock\r\nheader', unknown: 'ignored' }), '');
  const raw = fixture.cookie + '\nCookie: unknown=mock-only-extra\n other=mock-only-folded';
  const redacted = redactSecrets(raw);
  assert.equal((redacted.match(/\[REDACTED\]/g) ?? []).length, 4);
  assert.ok(!redacted.includes('mock-only'));
  await fixture.login();
  state.respond = () => mockResponse({ error: 1, msg: fixtureCookies.egg_auth, comment_id: 0 });
  assert.equal((await fixture.JandanApi.vote(1, 'pos')).msg, '[REDACTED]');
  state.respond = () => mockResponse({ ...denied, msg: 'Cookie: ' + fixture.cookie }, 403);
  await assert.rejects(fixture.HttpClient.getJson(fixture.endpoints.memberInfoUrl()), {
    message: 'Cookie: [REDACTED]'
  });

  const diff = git('diff', '--no-ext-diff', baseline, '--', 'entry', 'scripts');
  const credential = /(?:(?:egg_auth|egg_data)=[A-Za-z0-9%+/_-]{12,}|(?:password|passwd|token)\s*[:=]\s*['"][^'"]{8,})/i;
  const unsafeLog = /(?:hilog\.\w+|console\.\w+)\([^\n]*(?:\b(?:rawCookieString|cookie|cookies|pendingCookies)\b|\[['"]Cookie['"]\])/i;
  const lines = diff.split('\n').filter((line) => line.startsWith('+') && !line.startsWith('+++'));
  assert.ok(!lines.some((line) => credential.test(line)), 'literal credential pattern in added lines');
  assert.ok(!lines.some((line) => unsafeLog.test(line)), 'raw cookie logging pattern in added lines');
  console.log('PASS whitelist, response redaction and added-line credential/log scan');
}

async function ac7() {
  const routes = JSON.parse(readFileSync(new URL('entry/src/main/resources/base/profile/main_pages.json', root), 'utf8'));
  for (const route of ['pages/account/LoginPage', 'pages/account/FavoritesPage']) {
    assert.ok(routes.src.includes(route));
    assert.ok(existsSync(new URL(route + '.ets', ets)));
  }
  const manifestDiff = git('diff', baseline, '--', 'oh-package.json5', 'entry/oh-package.json5');
  assert.equal(manifestDiff, '');
  assert.notEqual(git('branch', '--show-current').trim(), 'main');
  const changed = git('diff', '--name-only', baseline, '--', 'entry/src/main/ets').trim().split('\n');
  for (const path of changed.filter((name) => name.endsWith('.ets'))) {
    const code = readFileSync(new URL(path, root), 'utf8');
    assert.doesNotMatch(code, /(?:\bas\s+any\b|:\s*any\b|\brequire\()/, path);
  }
  console.log('PASS both routes, unchanged dependency manifests, work branch, basic ArkTS style scan');
}


async function settingsLogic(fixture) {
  const { ACCOUNT_ENABLE_NOTICE_TITLE, ACCOUNT_ENABLE_NOTICE_MESSAGE } = await loadProduct('services/AccountGate');
  const SettingsPage = componentLogic('pages/settings/SettingsPage.ets', 'SettingsPage', {
    AppPreferences: fixture.AppPreferences, AuthSession: fixture.AuthSession,
    ACCOUNT_ENABLE_NOTICE_TITLE, ACCOUNT_ENABLE_NOTICE_MESSAGE,
    getContext: () => ({}), promptAction: mock.promptAction
  });
  return Object.assign(new SettingsPage(), {
    accountReady: true, accountEnabled: fixture.AppPreferences.isAccountEnabled()
  });
}

async function ac8() {
  let fixture = await sessionFixture(false, false);
  const { resolveAccountAction, shouldAttachSessionCookie } = await loadProduct('services/AccountGate');
  const { endpoints } = fixture;
  const vote = endpoints.voteUrl();
  const logout = endpoints.memberLogoutUrl();
  for (const [enabled, loggedIn, expected] of [
    [false, false, 'disabled'], [false, true, 'disabled'],
    [true, false, 'login_required'], [true, true, 'allowed']
  ]) {
    assert.equal(resolveAccountAction(enabled, loggedIn), expected);
    assert.equal(shouldAttachSessionCookie(enabled, loggedIn, '', vote, logout), expected === 'allowed');
  }
  assert.equal(shouldAttachSessionCookie(false, true, 'logout', logout, logout), true);
  assert.equal(shouldAttachSessionCookie(false, true, 'logout', vote, logout), false);
  assert.equal(shouldAttachSessionCookie(false, false, 'login', endpoints.memberInfoUrl(), logout), false);
  assert.equal(fixture.AppPreferences.isAccountEnabled(), false);
  assert.equal(state.authStorageOpens, 0);
  for (const label of ['OO/XX 投票', '收藏']) {
    assert.equal(fixture.AuthGuard.requireLogin(label), false);
    const dialog = state.dialogs.at(-1);
    assert.equal(dialog.title, '账号功能未开启');
    dialog.secondaryButton.action();
    assert.equal(state.route, 'pages/settings/SettingsPage');
  }

  const ability = source('entryability/EntryAbility.ets');
  assert.match(ability, /STORAGE_ACCOUNT_ENABLED, false\)[\s\S]*AppPreferences\.init\(this\.context\)\.then\(\(\) => \{\s*if \(AppPreferences\.isAccountEnabled\(\)\) \{\s*AuthSession\.init/);
  const settingsUI = source('pages/settings/SettingsPage.ets').split('AccountSettings() {')[1].split('  build()')[0];
  assert.match(settingsUI, /Toggle\([\s\S]*if \(this\.accountEnabled\) \{[\s\S]*'我的收藏'[\s\S]*'退出登录'[\s\S]*'登录煎蛋账号'/);
  assert.match(source('pages/account/LoginPage.ets'),
    /if \(!this\.accountEnabled\) \{\s*Text\('账号功能未开启'\)[\s\S]*?AuthGuard\.openSettings\(\)[\s\S]*?else \{[\s\S]*?Web\(\{/);
  assert.match(source('pages/account/FavoritesPage.ets'),
    /if \(!this\.accountEnabled\) \{\s*Text\('账号功能未开启'\)[\s\S]*?AuthGuard\.openSettings\(\)/);

  const oldSession = JSON.stringify({ cookies: fixture.cookie, member });
  state.assetValue = new TextEncoder().encode(oldSession);
  state.prefs.set('jandan_oh_auth', new Map([['session', oldSession]]));
  fixture = await sessionFixture(true);
  await fixture.AuthSession.init({});
  assert.equal(state.authStorageOpens, 0);
  assert.equal(fixture.AuthSession.isLoggedIn(), false);
  assert.equal(fixture.AuthSession.getCookieHeaderForUrl(vote), '');
  await assert.rejects(fixture.login(), /账号功能未开启/);
  await fixture.AuthSession.logout();
  for (const url of [endpoints.memberInfoUrl(), endpoints.favoriteListUrl(1), logout]) {
    await assert.rejects(fixture.HttpClient.getJson(url), fixture.AuthRequiredError);
  }
  await assert.rejects(fixture.JandanApi.addFavorite(1), fixture.AuthRequiredError);

  const LoginPage = componentLogic('pages/account/LoginPage.ets', 'LoginPage', {
    LOGIN_PAGE_URL: endpoints.LOGIN_PAGE_URL, webview: mock.webview, AppPreferences: fixture.AppPreferences
  });
  const loginPage = new LoginPage();
  loginPage.onPageShow();
  await loginPage.checkLogin(true);
  loginPage.onPageHide();
  assert.equal(state.webCookieReads, 0);
  const FavoritesPage = componentLogic('pages/account/FavoritesPage.ets', 'FavoritesPage', {
    AuthSession: fixture.AuthSession
  });
  const favorites = Object.assign(new FavoritesPage(), { loggedIn: true });
  favorites.onPageShow();
  await favorites.loadNextPage();
  assert.equal(state.requests.length, 0);
  console.log('PASS 4-state matrix, default off, disabled settings prompt and direct routes, no storage reads or account network');

  const settings = await settingsLogic(fixture);
  state.events.length = 0;
  settings.onAccountToggle(true);
  await state.dialogs.at(-1).secondaryButton.action();
  assert.deepEqual(state.events, [
    'web:init', 'web:clear', 'web:flush', 'asset:remove', 'prefs:flush',
    'app:auth_nickname', 'app:auth_uid', 'app:auth_logged_in',
    'prefs:account_enabled:true', 'prefs:flush', 'app:pref_account_enabled'
  ]);
  assert.equal(fixture.AppPreferences.isAccountEnabled(), true);
  assert.equal(fixture.AuthSession.isLoggedIn(), false);
  assert.equal(state.assetValue, undefined);
  assert.equal(state.prefs.get('jandan_oh_auth').has('session'), false);
  assert.equal(fixture.AuthSession.getCookieHeaderForUrl(vote), '');
  assert.equal(state.requests.length, 0);
  assert.equal(fixture.AuthGuard.requireLogin('收藏'), false);
  state.dialogs.at(-1).secondaryButton.action();
  assert.equal(state.route, 'pages/account/LoginPage');
  console.log('PASS phase A: enabling clears both stored sessions and web state before saving, stays logged out');

  fixture = await sessionFixture(true);
  assert.equal(fixture.AppPreferences.isAccountEnabled(), true);
  assert.equal(fixture.AuthSession.isLoggedIn(), false);
  assert.equal(fixture.AuthSession.getCookieHeaderForUrl(vote), '');
  assert.equal(state.requests.length, 0);

  const { buildCookieHeader } = await loadProduct('services/AuthCookieParser');
  const newSession = buildCookieHeader({ ...fixtureCookies, egg_auth: 'mock-fresh-session' });
  await fixture.AuthSession.completeWebLogin(newSession);
  fixture = await sessionFixture(true);
  assert.ok(fixture.AuthSession.getCookieHeaderForUrl(vote) === newSession);
  assert.equal(fixture.AuthGuard.requireLogin('收藏'), true);
  assert.equal(state.requests.at(-1).url, endpoints.memberInfoUrl());
  console.log('PASS phase B: cold start stays logged out until a new official login, then restores only the new session');

  const enabledSettings = await settingsLogic(fixture);
  state.requests.length = 0;
  state.events.length = 0;
  enabledSettings.onAccountToggle(false);
  const confirmation = state.dialogs.at(-1);
  assert.equal(confirmation.title, '关闭账号功能？');
  confirmation.primaryButton.action();
  assert.equal(state.requests.length, 0);
  assert.equal(fixture.AppPreferences.isAccountEnabled(), true);
  assert.equal(fixture.AuthSession.isLoggedIn(), true);
  await confirmation.secondaryButton.action();
  assert.deepEqual(state.requests.map(({ url }) => url), [logout]);
  assert.ok(state.requests[0].headers.Cookie === newSession);
  assert.deepEqual(state.events, [
    'web:init', 'web:clear', 'web:flush', 'asset:remove', 'prefs:flush',
    'app:auth_nickname', 'app:auth_uid', 'app:auth_logged_in',
    'prefs:account_enabled:false', 'prefs:flush', 'app:pref_account_enabled'
  ]);
  assert.equal(fixture.AuthSession.getCookieHeaderForUrl(vote), '');
  assert.equal(fixture.AppPreferences.isAccountEnabled(), false);
  assert.equal(state.assetValue, undefined);
  console.log('PASS confirmed signed-in switch-off executes the full logout chain before persisting false');
}

async function ac9() {
  let fixture = await sessionFixture(false, false);
  const settings = await settingsLogic(fixture);
  const prefs = state.prefs.get('jandan_oh_prefs');
  state.events.length = 0;
  settings.onAccountToggle(true);
  const dialog = state.dialogs.at(-1);
  assert.equal(settings.accountToggleEpoch, 1);
  assert.equal(settings.accountEnabled, false);
  assert.equal(prefs.has('account_enabled'), false);
  assert.equal(dialog.title, '开启账号功能？');
  for (const content of [/jandan\.net\/app/, /安卓版、iOS 版和微信小程序/, /第三方客户端/, /不承担相关损失/,
    /不收集、不存储密码/, /煎蛋官方网页/]) {
    assert.match(dialog.message, content);
  }
  dialog.primaryButton.action();
  assert.equal(prefs.has('account_enabled'), false);
  assert.equal(fixture.AppPreferences.isAccountEnabled(), false);
  assert.deepEqual(state.events, []);

  settings.onAccountToggle(true);
  await state.dialogs.at(-1).secondaryButton.action();
  assert.equal(prefs.get('account_enabled'), true);
  fixture = await sessionFixture(true);
  assert.equal(fixture.AppPreferences.isAccountEnabled(), true);
  assert.equal(fixture.AuthSession.isLoggedIn(), false);
  const code = source('pages/settings/SettingsPage.ets');
  assert.match(code, /accountToggleEpoch\+\+[\s\S]*?AlertDialog\.show/);
  assert.match(code, /ForEach\(\[this\.accountToggleEpoch\][\s\S]*Toggle\(/);
  console.log('PASS toggle rolls back for notice, cancellation does not save, confirmation persists across process rebuild');
}

const cases = new Map([['AC-1', ac1], ['AC-2', ac2], ['AC-3', ac3], ['AC-4', ac4],
  ['AC-5', ac5], ['AC-6', ac6], ['AC-7', ac7], ['AC-8', ac8], ['AC-9', ac9]]);
const args = process.argv.slice(2);
let selected;
if (args.length === 1 && args[0] === '--all') {
  selected = [...cases];
} else if (args.length === 2 && args[0] === '--ac' && cases.has(args[1])) {
  selected = [[args[1], cases.get(args[1])]];
} else {
  console.error('Usage: node scripts/verify_auth_flow.mjs --all | --ac AC-1..AC-9');
  process.exit(2);
}

for (const [id, verify] of selected) {
  console.log('[' + id + ']');
  try {
    await verify();
    console.log(id + ' PASS');
  } catch (error) {
    process.exitCode = 1;
    // Omit assert actual/expected payloads to keep credentials and network bodies out of evidence.
    if (error instanceof assert.AssertionError) {
      console.error(id + ' FAIL assertion at ' + (error.stack?.split('\n').find((line) =>
        line.includes('at ') && line.includes('verify_auth_flow.mjs')) ?? 'unknown location').trim());
    } else {
      console.error(id + ' FAIL ' + error.message);
    }
  }
}
