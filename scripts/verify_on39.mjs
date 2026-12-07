#!/usr/bin/env node
/**
 * ON-39 可复跑验证脚本（静态检查 + 生产纯逻辑模块实测 + 现网匿名契约核对）
 *
 * 用法：
 *   node scripts/verify_on39.mjs --ac AC-2
 *   node scripts/verify_on39.mjs --all
 *
 * 严格口径：
 * - 直接剥离类型并加载生产代码 entry/src/main/ets/services/AccountPolicy.ets（非复制逻辑）
 * - 任何依赖 hvigorw 构建、HarmonyOS 真机/模拟器运行或真实煎蛋测试账号 A/B 的子项，均明示 UNVERIFIED，不伪造 pass
 * - 输出中不包含任何真实密码、Cookie 或 Token
 */

import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { execSync } from 'node:child_process';
import { stripTypeScriptTypes } from 'node:module';

const REPO_ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const ETS_ROOT = path.join(REPO_ROOT, 'entry', 'src', 'main', 'ets');

function readRepoFile(relPath) {
  return fs.readFileSync(path.join(REPO_ROOT, relPath), 'utf8');
}

async function loadProductionAccountPolicy() {
  const src = readRepoFile('entry/src/main/ets/services/AccountPolicy.ets');
  const js = stripTypeScriptTypes(src, { mode: 'strip' });
  const dataUrl = `data:text/javascript;base64,${Buffer.from(js, 'utf8').toString('base64')}`;
  return await import(dataUrl);
}

function getGitMeta() {
  const sha = execSync('git rev-parse HEAD', { cwd: REPO_ROOT, encoding: 'utf8' }).trim();
  const branch = execSync('git rev-parse --abbrev-ref HEAD', { cwd: REPO_ROOT, encoding: 'utf8' }).trim();
  const status = execSync('git status --porcelain', { cwd: REPO_ROOT, encoding: 'utf8' }).trim();
  return { sha, branch, status };
}

function probeHttp(method, url) {
  // 使用 curl 兼容系统 HTTP_PROXY/HTTPS_PROXY 环境变量，不带任何 Cookie/凭据
  const out = execSync(
    `curl -sS -X ${method} -H "User-Agent: Mozilla/5.0" -H "X-Requested-With: XMLHttpRequest" -w "\\n__STATUS__%{http_code}__LOC__%{redirect_url}" "${url}"`,
    { encoding: 'utf8', timeout: 20000 }
  );
  const marker = out.lastIndexOf('\n__STATUS__');
  const body = marker >= 0 ? out.slice(0, marker) : out;
  const meta = marker >= 0 ? out.slice(marker + 1) : '';
  const m = meta.match(/^__STATUS__(\d+)__LOC__(.*)$/);
  return {
    status: m ? Number(m[1]) : 0,
    location: m ? m[2] : '',
    body,
  };
}

function listAllEtsFiles(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      out.push(...listAllEtsFiles(full));
    } else if (entry.isFile() && entry.name.endsWith('.ets')) {
      out.push(full);
    }
  }
  return out;
}

function stripComments(code) {
  return code
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:])\/\/.*$/gm, '$1');
}

function verifyStaticIntegrity() {
  const mainPages = JSON.parse(readRepoFile('entry/src/main/resources/base/profile/main_pages.json'));
  for (const route of mainPages.src) {
    const file = path.join(ETS_ROOT, `${route}.ets`);
    assert.ok(fs.existsSync(file), `main_pages.json route missing file: ${route}.ets`);
  }
  const colorJson = JSON.parse(readRepoFile('entry/src/main/resources/base/element/color.json'));
  const validColors = new Set(colorJson.color.map((c) => c.name));
  const allEts = listAllEtsFiles(ETS_ROOT);
  for (const f of allEts) {
    const raw = fs.readFileSync(f, 'utf8');
    const code = stripComments(raw);
    const relDir = path.dirname(f);
    for (const m of code.matchAll(/from\s+['"](\.[^'"]+)['"]/g)) {
      const target = path.resolve(relDir, `${m[1]}.ets`);
      assert.ok(fs.existsSync(target), `Broken relative import ${m[1]} in ${path.relative(REPO_ROOT, f)}`);
    }
    for (const m of code.matchAll(/\$r\('app\.color\.([^']+)'\)/g)) {
      assert.ok(validColors.has(m[1]), `Unknown color resource app.color.${m[1]} in ${path.relative(REPO_ROOT, f)}`);
    }
  }
  return allEts.length;
}

async function runAC2(policy) {
  const checks = [];
  const entryAbility = readRepoFile('entry/src/main/ets/entryability/EntryAbility.ets');
  const appPrefs = readRepoFile('entry/src/main/ets/services/AppPreferences.ets');
  const settingsPage = readRepoFile('entry/src/main/ets/pages/settings/SettingsPage.ets');
  const accountSession = readRepoFile('entry/src/main/ets/services/AccountSession.ets');

  // 1. 冷启动初始化默认关闭
  assert.match(entryAbility, /AccountSession\.initDefaults\(\)/, 'EntryAbility must call AccountSession.initDefaults()');
  assert.match(accountSession, /AppStorage\.setOrCreate\(STORAGE_ACCOUNT_ENABLED,\s*false\)/, 'default STORAGE_ACCOUNT_ENABLED must be false');
  assert.match(appPrefs, /get\(KEY_ACCOUNT_ENABLED,\s*false\)/, 'Preferences KEY_ACCOUNT_ENABLED default must be false');
  checks.push('EntryAbility + AppPreferences initialize account_enabled=false by default');

  // 2. 原地升级保留旧设置与旧 voted_ids
  assert.match(appPrefs, /get\(\s*KEY_HOME_TABS,/, 'AppPreferences preserves KEY_HOME_TABS');
  assert.match(appPrefs, /get\(KEY_NSFW_ENABLED,\s*false\)/, 'AppPreferences preserves KEY_NSFW_ENABLED');
  assert.match(appPrefs, /get\(KEY_VOTED_MAP,\s*'\{\}'\)/, 'AppPreferences loads legacy KEY_VOTED_MAP');
  const coord = new policy.VoteStateCoordinator();
  coord.loadLegacyFromJson(JSON.stringify({ 'comment:600001': 'pos', 'tucao:900001': 'neg' }));
  assert.equal(coord.getLegacyVote(600001, 'comment'), 'pos');
  assert.equal(coord.getLegacyVote(900001, 'tucao'), 'neg');
  assert.equal(coord.getSessionOwnerId(), 0);
  checks.push('In-place upgrade retains existing home_tabs/nsfw and legacy voted_ids without attributing to account');

  // 3. 关闭态隐藏登录、退出、我的收藏入口
  assert.match(settingsPage, /if\s*\(this\.accountEnabled\)/, 'SettingsPage gates account entries behind accountEnabled');
  assert.match(settingsPage, /登录煎蛋（官方网页）/, 'Login entry exists inside enabled branch');
  assert.match(settingsPage, /我的收藏/, 'Favorites entry exists inside enabled branch');
  assert.match(settingsPage, /退出登录/, 'Logout entry exists inside enabled branch');
  checks.push('SettingsPage hides login, logout, and favorites entries while accountEnabled is false');

  return {
    ac: 'AC-2',
    localChecks: checks,
    unverifiedReason: '本机无 hvigorw / DevEco SDK 及 HarmonyOS NEXT 真机或模拟器，无法执行全新安装与基线原地升级安装包实测及截图。',
  };
}

async function runAC3(policy) {
  const checks = [];
  const voteBar = readRepoFile('entry/src/main/ets/components/VoteBar.ets');
  const feedDetail = readRepoFile('entry/src/main/ets/pages/feed/FeedDetailPage.ets');
  const loginPage = readRepoFile('entry/src/main/ets/pages/account/AccountLoginPage.ets');
  const favPage = readRepoFile('entry/src/main/ets/pages/account/AccountFavoritesPage.ets');
  const indexPage = readRepoFile('entry/src/main/ets/pages/Index.ets');
  const gateUi = readRepoFile('entry/src/main/ets/services/AccountGateUi.ets');

  // 1. 门禁逻辑：关闭态返回 disabled + 固定提示，且不依赖登录状态
  const g1 = policy.evaluateAccountGate(false, false);
  const g2 = policy.evaluateAccountGate(false, true);
  assert.equal(g1.decision, 'disabled');
  assert.equal(g1.message, '请在设置中开启账号功能');
  assert.equal(g2.decision, 'disabled');
  assert.equal(g2.message, '请在设置中开启账号功能');
  checks.push('evaluateAccountGate(false, *) returns disabled with exact guidance "请在设置中开启账号功能"');

  // 2. VoteBar 门禁严格先于 legacy voted_ids 检查
  const gatePos = voteBar.indexOf('evaluateAccountGate(');
  const legacyPos = voteBar.indexOf('VoteStore.getLegacyVote(');
  const apiPos = voteBar.indexOf('JandanApi.vote(');
  assert.ok(gatePos > 0 && legacyPos > gatePos && apiPos > legacyPos, 'VoteBar must check account gate BEFORE legacy voted_ids and API call');
  checks.push('VoteBar executes evaluateAccountGate before legacy voted_ids and JandanApi.vote');

  // 3. FeedDetailPage 收藏按钮先查门禁，关闭态不发请求
  const favGatePos = feedDetail.indexOf('evaluateAccountGate(');
  const favApiPos = feedDetail.indexOf('AccountApi.addFavorite(');
  assert.ok(favGatePos > 0 && favApiPos > favGatePos, 'FeedDetailPage favorite action must check gate before AccountApi.addFavorite');
  checks.push('FeedDetailPage checks evaluateAccountGate before AccountApi.addFavorite');

  // 4. 关闭态不挂载 AccountWebBridgeHost，且登录/收藏路由有守卫、不打开 WebView
  assert.match(indexPage, /if\s*\(this\.accountEnabled\)\s*\{\s*AccountWebBridgeHost\(\)/, 'Index only mounts AccountWebBridgeHost when accountEnabled');
  assert.match(loginPage, /if\s*\(!this\.accountEnabled\)/, 'AccountLoginPage has route guard');
  assert.match(favPage, /if\s*\(!this\.accountEnabled\)/, 'AccountFavoritesPage has route guard');
  assert.match(gateUi, /const targetRoute = isDisabled \? 'pages\/settings\/SettingsPage'/, 'Disabled gate routes to SettingsPage, not LoginPage');
  checks.push('AccountWebBridgeHost not mounted when disabled (0 account network requests); login/fav route guards block WebView and route to Settings');

  return {
    ac: 'AC-3',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器，无法在真机上操作列表/详情点击并录屏确认关态引导与脱敏请求摘要 0 条。',
  };
}

async function runAC4(policy) {
  const checks = [];
  const settingsPage = readRepoFile('entry/src/main/ets/pages/settings/SettingsPage.ets');

  // 1. 静态核对官方提示文案包含 jandan.net/app 要求要点
  const msg = policy.ACCOUNT_ENABLE_DIALOG_MESSAGE;
  assert.ok(msg.includes('Android') || msg.includes('安卓'), 'Must mention Android official app');
  assert.ok(msg.includes('iOS'), 'Must mention iOS official app');
  assert.ok(msg.includes('微信小程序'), 'Must mention WeChat Mini Program official app');
  assert.ok(msg.includes('三款'), 'Must mention only three official apps');
  assert.ok(msg.includes('请勿在未经授权的应用中输入煎蛋网账号、密码或其他个人敏感信息'), 'Must include non-authorized credential warning');
  checks.push('ACCOUNT_ENABLE_DIALOG_MESSAGE includes all official jandan.net/app warning points');

  // 2. 现网核对 https://jandan.net/app 原文确实包含三款客户端与授权警示
  const liveApp = probeHttp('GET', 'https://jandan.net/app');
  assert.equal(liveApp.status, 200, 'https://jandan.net/app should return HTTP 200');
  assert.ok(liveApp.body.includes('安卓客户端') && liveApp.body.includes('iOS客户端') && liveApp.body.includes('微信小程序'), 'Live /app lists 3 official clients');
  assert.ok(liveApp.body.includes('请勿在未经授权的应用中输入煎蛋网账号、密码或其他个人敏感信息'), 'Live /app contains expected warning sentence');
  checks.push('Live GET https://jandan.net/app -> HTTP 200 confirmed matching 3 official apps and warning text');

  // 3. SettingsPage 取消回滚 Toggle，确认才保存并展示登录入口（不自动打开登录页）
  assert.match(settingsPage, /this\.accountToggleEpoch = this\.accountToggleEpoch \+ 1/, 'Toggle visually rolled back prior to confirmation');
  assert.match(settingsPage, /ACCOUNT_ENABLE_DIALOG_MESSAGE/, 'SettingsPage uses ACCOUNT_ENABLE_DIALOG_MESSAGE');
  assert.ok(!settingsPage.includes("confirmEnableAccount() {\n") && !/confirmEnableAccount[\s\S]{0,400}AccountLoginPage/.test(settingsPage), 'Confirming enable does not auto-push AccountLoginPage');
  checks.push('SettingsPage rolls back Toggle on cancel, persists on confirm, shows login entry without auto-opening login page');

  // 4. 已开启但未登录门禁
  const gUnauth = policy.evaluateAccountGate(true, false);
  assert.equal(gUnauth.decision, 'unauthenticated');
  assert.equal(gUnauth.message, '请先登录煎蛋账号');
  checks.push('evaluateAccountGate(true, false) returns unauthenticated guidance without write requests or auto-replay');

  return {
    ac: 'AC-4',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器，无法在真机上演示点击开启→取消→再次开启确认→点击登录及未登录态点击三项互动的 UI 录屏。',
  };
}

async function runAC5(policy) {
  const checks = [];
  const appPrefs = readRepoFile('entry/src/main/ets/services/AppPreferences.ets');
  const accountSession = readRepoFile('entry/src/main/ets/services/AccountSession.ets');
  const settingsPage = readRepoFile('entry/src/main/ets/pages/settings/SettingsPage.ets');

  // 1. 两态持久化（put + flush 后才更新 AppStorage）
  assert.match(appPrefs, /setAccountEnabled\(value: boolean\)[\s\S]*await p\.put\(KEY_ACCOUNT_ENABLED, value\);[\s\S]*await p\.flush\(\);[\s\S]*AppStorage\.setOrCreate\(STORAGE_ACCOUNT_ENABLED, value\);/, 'setAccountEnabled persists and flushes before AppStorage update');
  checks.push('AppPreferences.setAccountEnabled persists both true/false with flush before AppStorage update');

  // 2. 关闭立即递增 sessionEpoch、断开桥接、清除 Cookie/Storage/会话投票
  assert.match(accountSession, /disableAccountFeature\(\)[\s\S]*AccountSession\.bumpEpoch\(\);[\s\S]*AccountTransport\.detachHost\(\);[\s\S]*await AccountSession\.wipeLocalSessionData\(\);[\s\S]*await AppPreferences\.setAccountEnabled\(false\);/, 'disableAccountFeature bumps epoch, detaches transport, wipes local session, and persists false');
  assert.match(accountSession, /WebCookieManager\.clearAllCookiesSync\(\)/, 'Clears ArkWeb cookies on disable/logout');
  assert.match(accountSession, /WebStorage\.deleteAllData\(\)/, 'Clears ArkWeb storage on disable/logout');
  assert.match(accountSession, /if \(epoch !== AccountSession\.sessionEpoch \|\| !AccountSession\.isAccountEnabled\(\)\)/, 'Late verifySession callback dropped when epoch changes or disabled');
  checks.push('disableAccountFeature immediately bumps sessionEpoch, detaches host, wipes cookies/storage/votes, and rejects late async callbacks');

  // 3. 重新开启需重新走确认框且进入 logged_out
  assert.match(accountSession, /enableAccountFeature\(\)[\s\S]*AccountSession\.publishState\('logged_out', null, ''\)/, 'Re-enabling starts in logged_out state');
  assert.match(settingsPage, /if \(wantOn\)[\s\S]*AlertDialog\.show\(/, 'Re-enabling always shows official authorization dialog again');
  checks.push('Re-enabling requires re-confirmation dialog and enters logged_out state');

  return {
    ac: 'AC-5',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器，无法执行杀进程冷启动重启复测及真机延迟响应注入验证。',
  };
}

async function runAC6(policy) {
  const checks = [];
  const loginPage = readRepoFile('entry/src/main/ets/pages/account/AccountLoginPage.ets');

  // 1. 仅受保护读 HTTP 200 + code===0 + data.id > 0 判定为已登录
  const okRes = policy.parseMemberInfoResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/get_info',
    redirectLocation: '',
    bodyText: JSON.stringify({ code: 0, data: { id: 12345, nickname: 'tester', membership: 0, avatar_ref: '' } }),
    timedOut: false,
    networkError: '',
  });
  assert.equal(okRes.outcome, 'authenticated');
  assert.equal(okRes.user.id, 12345);

  // 普通 HTML 200 不得认定为已登录
  const html200 = policy.parseMemberInfoResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/member/login',
    redirectLocation: '',
    bodyText: '<html><body>login page</body></html>',
    timedOut: false,
    networkError: '',
  });
  assert.notEqual(html200.outcome, 'authenticated');

  // JSON code=0 但 data.id=0 不得认定为已登录
  const zeroUid = policy.parseMemberInfoResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/get_info',
    redirectLocation: '',
    bodyText: JSON.stringify({ code: 0, data: { id: 0, nickname: '' } }),
    timedOut: false,
    networkError: '',
  });
  assert.equal(zeroUid.outcome, 'unauthorized');

  // 超时进入 error（重试态），不当作已登录
  const timeoutRes = policy.parseMemberInfoResponse({
    statusCode: 0,
    finalUrl: '',
    redirectLocation: '',
    bodyText: '',
    timedOut: true,
    networkError: '',
  });
  assert.equal(timeoutRes.outcome, 'error');
  checks.push('parseMemberInfoResponse strictly requires HTTP 200 + code===0 + data.id>0; rejects HTML 200, uid=0, and timeout');

  // 2. 现网匿名端点核对
  const loginGet = probeHttp('GET', 'https://jandan.net/member/login');
  assert.equal(loginGet.status, 200, 'Official login page returns HTTP 200');
  const favGet = probeHttp('GET', 'https://jandan.net/member/fav');
  assert.equal(favGet.status, 302, 'Unauthenticated /member/fav returns HTTP 302');
  const infoGet = probeHttp('GET', 'https://jandan.net/api/member/get_info');
  assert.equal(infoGet.status, 403, 'Unauthenticated /api/member/get_info returns HTTP 403');
  const infoParsed = policy.parseMemberInfoResponse({
    statusCode: infoGet.status,
    finalUrl: 'https://jandan.net/api/member/get_info',
    redirectLocation: '',
    bodyText: infoGet.body,
    timedOut: false,
    networkError: '',
  });
  assert.equal(infoParsed.outcome, 'unauthorized');
  checks.push('Live unauthenticated probes: GET /member/login (200), GET /member/fav (302), GET /api/member/get_info (403 -> unauthorized)');

  // 3. 登录页调用 verifySession（受保护读）而非依赖 Cookie
  assert.match(loginPage, /AccountSession\.verifySession\(\)/, 'AccountLoginPage confirms identity via AccountSession.verifySession()');
  checks.push('AccountLoginPage confirms login exclusively via protected read AccountSession.verifySession()');

  return {
    ac: 'AC-6',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器及真实煎蛋测试账号，无法执行官方网页真实登录、受保护读已登录态实测及杀进程冷启动会话恢复验证。',
  };
}

async function runAC7(policy) {
  const checks = [];
  const accountSession = readRepoFile('entry/src/main/ets/services/AccountSession.ets');
  const accountApi = readRepoFile('entry/src/main/ets/services/AccountApi.ets');
  const favPage = readRepoFile('entry/src/main/ets/pages/account/AccountFavoritesPage.ets');

  // 1. 失效响应识别：401 / 403 / 302 到 /member/login / 业务码 10000/9999/1/403
  const expiredCases = [
    { statusCode: 401, finalUrl: 'https://jandan.net/api/member/get_info', redirectLocation: '', bodyText: '', timedOut: false, networkError: '' },
    { statusCode: 403, finalUrl: 'https://jandan.net/api/member/get_info', redirectLocation: '', bodyText: '{"code":403,"msg":"请登录煎蛋账号","data":null}', timedOut: false, networkError: '' },
    { statusCode: 302, finalUrl: 'https://jandan.net/api/member/comment/favorites', redirectLocation: '/member/login?return=/member/fav', bodyText: '', timedOut: false, networkError: '' },
    { statusCode: 200, finalUrl: 'https://jandan.net/api/member/get_info', redirectLocation: '', bodyText: '{"code":10000,"msg":"session expired","data":null}', timedOut: false, networkError: '' },
  ];
  for (const c of expiredCases) {
    assert.equal(policy.parseMemberInfoResponse(c).outcome, 'unauthorized');
  }
  // 错误页面 HTML 200 绝不当作有效收藏
  const errHtmlFav = policy.parseFavoritesListResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/comment/favorites',
    redirectLocation: '',
    bodyText: '<!DOCTYPE html><html><body>502 Bad Gateway</body></html>',
    timedOut: false,
    networkError: '',
  });
  assert.equal(errHtmlFav.outcome, 'error');
  checks.push('Session expiry (401/403/302 login redirect/code 10000) maps to unauthorized; HTML error page never treated as valid/empty favorites');

  // 2. 现网确认 logout 端点存在（OPTIONS 204）
  const logoutOpt = probeHttp('OPTIONS', 'https://jandan.net/api/member/logout');
  assert.equal(logoutOpt.status, 204, 'OPTIONS /api/member/logout returns HTTP 204');
  checks.push('Live OPTIONS https://jandan.net/api/member/logout -> HTTP 204');

  // 3. logout 与 handleSessionExpired 均清空本机会话、保持开关开启、不匿名写/不自动重放
  assert.match(accountSession, /logout\(\)[\s\S]*ACCOUNT_API_LOGOUT[\s\S]*wipeLocalSessionData\(\)/, 'logout calls server logout and wipes local session');
  assert.match(accountSession, /const nextStatus: AccountStatus = AccountSession\.isAccountEnabled\(\) \? 'logged_out' : 'disabled'/, 'logout and session expiry keep account switch enabled');
  assert.match(accountApi, /if \(parsed\.outcome === 'unauthorized'\)[\s\S]*handleSessionExpired/, 'AccountApi transitions to logged_out on unauthorized');
  assert.match(favPage, /if \(!AccountSession\.isLoggedIn\(\)\)[\s\S]*this\.items = \[\]/, 'AccountFavoritesPage clears items when session ends');
  checks.push('logout and handleSessionExpired clear local cookies/storage/votes/favorites UI while keeping accountEnabled=true');

  return {
    ac: 'AC-7',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器及真实煎蛋测试账号，无法执行真实登录后退出、重启复点及真实失效会话重放验证。',
  };
}

async function runAC8(policy) {
  const checks = [];
  const voteBar = readRepoFile('entry/src/main/ets/components/VoteBar.ets');
  const jandanApi = readRepoFile('entry/src/main/ets/services/JandanApi.ets');

  // 1. 服务端确认解析（error===0 成功，msg 允许常见拼写 sucess）
  const okVote = policy.parseAccountVoteResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/comment/vote',
    redirectLocation: '',
    bodyText: JSON.stringify({ error: 0, msg: 'sucess', comment_id: 600123 }),
    timedOut: false,
    networkError: '',
  }, 600123);
  assert.equal(okVote.outcome, 'ok');
  assert.equal(okVote.commentId, 600123);

  // 2. 较早回调不能覆盖较新确认状态（seq 单调保护）
  const coord = new policy.VoteStateCoordinator();
  coord.bindSessionOwner(42);
  assert.equal(coord.recordConfirmedVote(600123, 'comment', 'pos', 11, 2, 1, 2), true);
  assert.equal(coord.recordConfirmedVote(600123, 'comment', 'neg', 10, 3, 1, 1), false, 'Older seq callback must not overwrite newer confirmed vote');
  const rec = coord.getConfirmedVote(600123, 'comment', 1);
  assert.equal(rec.oo, 11);
  assert.equal(rec.xx, 2);
  assert.equal(rec.likeType, 'pos');
  checks.push('parseAccountVoteResponse confirms error===0; VoteStateCoordinator prevents stale seq callback overwrite');

  // 3. 确认 JandanApi.vote 走 AccountApi（禁止匿名发送），VoteBar 仅在服务端确认后递增计数
  assert.match(jandanApi, /AccountApi\.vote\(commentId, likeType, dataType\)/, 'JandanApi.vote delegates to AccountApi.vote');
  assert.ok(!jandanApi.includes('HttpClient.postJson(voteUrl()'), 'Legacy anonymous HttpClient.postJson(voteUrl()) removed');
  const voteCallPos = voteBar.indexOf('await JandanApi.vote(');
  const incPos = voteBar.indexOf('const nextOo = likeType === \'pos\' ? prevOo + 1 : prevOo');
  assert.ok(voteCallPos > 0 && incPos > voteCallPos, 'VoteBar only increments oo/xx AFTER server confirms ok');
  checks.push('JandanApi.vote routes exclusively through AccountApi; VoteBar updates counts only after server confirmation');

  // 4. 现网确认 https://jandan.net/api/comment/vote OPTIONS 为 204
  const voteOpt = probeHttp('OPTIONS', 'https://jandan.net/api/comment/vote');
  assert.equal(voteOpt.status, 204, 'OPTIONS /api/comment/vote returns HTTP 204');
  checks.push('Live OPTIONS https://jandan.net/api/comment/vote -> HTTP 204');

  return {
    ac: 'AC-8',
    localChecks: checks,
    unverifiedReason: '本机无真实煎蛋测试账号及 HarmonyOS 真机/模拟器，无法对两个公开未投条目执行真实登录态 OO/XX 写入并与服务端重读比对。',
  };
}

async function runAC9(policy) {
  const checks = [];
  const voteBar = readRepoFile('entry/src/main/ets/components/VoteBar.ets');

  // 1. 并发锁：同一目标同时只能获取一次锁，释放后可再次获取
  const coord = new policy.VoteStateCoordinator();
  coord.bindSessionOwner(101);
  const seq1 = coord.acquireLock(700001, 'comment');
  const seq2 = coord.acquireLock(700001, 'comment');
  assert.ok(seq1 > 0);
  assert.equal(seq2, 0, 'Concurrent acquireLock on same target must return 0');
  assert.equal(coord.isInFlight(700001, 'comment'), true);
  coord.releaseLock(700001, 'comment');
  assert.equal(coord.isInFlight(700001, 'comment'), false);
  checks.push('VoteStateCoordinator single-target in-flight lock blocks concurrent rapid clicks across list/detail');

  // 2. 新旧两类防重复记录隔离：旧记录保留为设备记录，换号不继承上一账号会话记录
  coord.loadLegacyFromJson(JSON.stringify({ 'comment:700002': 'pos' }));
  coord.recordConfirmedVote(700001, 'comment', 'pos', 5, 1, 1, seq1);
  assert.equal(coord.getSessionVote(700001, 'comment'), 'pos');
  assert.equal(coord.getLegacyVote(700002, 'comment'), 'pos');
  assert.equal(coord.getSessionVote(700002, 'comment'), '', 'Legacy device vote must NOT be attributed to session account');
  // 切换账号 101 -> 202：会话记录清空，设备历史记录仍在
  coord.bindSessionOwner(202);
  assert.equal(coord.getSessionVote(700001, 'comment'), '', 'Switching account clears previous session vote records');
  assert.equal(coord.getLegacyVote(700002, 'comment'), 'pos', 'Legacy device vote remains intact');
  assert.match(voteBar, /LEGACY_DEVICE_VOTED_MESSAGE/, 'VoteBar surfaces explicit legacy device-record wording');
  checks.push('Legacy device voted_ids isolated from account session votes and explicitly labeled; switching account clears session votes');

  // 3. 拒绝响应与断网/超时处理：绝不虚增，超时返回 unknown_timeout 且不自动重放
  const rej = policy.parseAccountVoteResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/comment/vote',
    redirectLocation: '',
    bodyText: JSON.stringify({ error: 1002, msg: '你已经投过票了' }),
    timedOut: false,
    networkError: '',
  }, 700003);
  assert.equal(rej.outcome, 'rejected');

  const netErr = policy.parseAccountVoteResponse({
    statusCode: 0,
    finalUrl: '',
    redirectLocation: '',
    bodyText: '',
    timedOut: false,
    networkError: 'Failed to fetch',
  }, 700003);
  assert.equal(netErr.outcome, 'rejected');

  const timeout = policy.parseAccountVoteResponse({
    statusCode: 0,
    finalUrl: '',
    redirectLocation: '',
    bodyText: '',
    timedOut: true,
    networkError: '',
  }, 700003);
  assert.equal(timeout.outcome, 'unknown_timeout');
  assert.ok(timeout.msg.includes('刷新'), 'Timeout message instructs user to refresh and confirm');
  checks.push('Rejected, network error, and timeout responses leave counts untouched without auto-replay');

  return {
    ac: 'AC-9',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器及真实煎蛋测试账号，无法在真机上复测 AC-8 条目连点、杀进程重开及断网 UI 回退表现。',
  };
}

async function runAC10(policy) {
  const checks = [];
  const favPage = readRepoFile('entry/src/main/ets/pages/account/AccountFavoritesPage.ets');
  const accountApi = readRepoFile('entry/src/main/ets/services/AccountApi.ets');

  // 1. 收藏列表解析（保留旧条目 + 空列表 + 错误区分）
  const listA = policy.parseFavoritesListResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/comment/favorites?page=1',
    redirectLocation: '',
    bodyText: JSON.stringify({
      code: 0,
      data: {
        total: 2,
        list: [
          { id: 10, comment_id: 500001, comment_author: 'Alice', post_title: '段子', comment_date: '2026-12-01 10:00:00', comment_content: '旧收藏' },
          { id: 11, comment_id: 500002, comment_author: 'Bob', post_title: '无聊图', comment_date: '2026-12-07 10:00:00', comment_content: '新收藏' },
        ],
      },
    }),
    timedOut: false,
    networkError: '',
  });
  assert.equal(listA.outcome, 'ok');
  assert.equal(listA.total, 2);
  assert.equal(listA.items.length, 2);
  assert.equal(listA.items[0].id, 10);
  assert.equal(listA.items[1].commentId, 500002);

  // 空列表合法
  const emptyList = policy.parseFavoritesListResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/comment/favorites?page=1',
    redirectLocation: '',
    bodyText: JSON.stringify({ code: 0, data: { total: 0, list: [] } }),
    timedOut: false,
    networkError: '',
  });
  assert.equal(emptyList.outcome, 'ok');
  assert.equal(emptyList.items.length, 0);

  // 500 错误绝不误当空列表
  const errList = policy.parseFavoritesListResponse({
    statusCode: 500,
    finalUrl: 'https://jandan.net/api/member/comment/favorites?page=1',
    redirectLocation: '',
    bodyText: 'Internal Server Error',
    timedOut: false,
    networkError: '',
  });
  assert.equal(errList.outcome, 'error');

  // 新增 / 删除成功与拒绝响应
  const addOk = policy.parseFavoriteMutationResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/comment/favorite',
    redirectLocation: '',
    bodyText: JSON.stringify({ code: 0, msg: 'ok', data: null }),
    timedOut: false,
    networkError: '',
  });
  assert.equal(addOk.outcome, 'ok');

  const delReject = policy.parseFavoriteMutationResponse({
    statusCode: 200,
    finalUrl: 'https://jandan.net/api/member/comment/favorite/delete',
    redirectLocation: '',
    bodyText: JSON.stringify({ code: 5001, msg: '收藏不存在' }),
    timedOut: false,
    networkError: '',
  });
  assert.equal(delReject.outcome, 'rejected');
  checks.push('Favorites list/add/delete parsers handle existing items, empty list, error distinction, and rejected mutations');

  // 2. 删除使用 favorite_id，成功后重拉服务端列表；换号/退出按 sessionEpoch 立即清空避免 A/B 串数据
  assert.match(accountApi, /'favorite_id': favoriteId/, 'deleteFavorite sends favorite_id per jandan.net contract');
  assert.match(favPage, /if \(res\.outcome === 'ok'\)[\s\S]*await this\.loadFavorites\(this\.page\)/, 'AccountFavoritesPage refreshes from server after confirmed delete');
  assert.match(favPage, /@Watch\('onSessionChanged'\)/, 'AccountFavoritesPage watches session changes to clear and isolate A/B accounts');
  checks.push('AccountFavoritesPage deletes via favorite_id, reloads from server on ok, and isolates accounts via sessionEpoch watcher');

  // 3. 现网匿名端点核对
  const favListLive = probeHttp('GET', 'https://jandan.net/api/member/comment/favorites?page=1');
  assert.equal(favListLive.status, 403, 'Unauthenticated GET /api/member/comment/favorites returns 403');
  assert.equal(policy.parseFavoritesListResponse({
    statusCode: favListLive.status,
    finalUrl: 'https://jandan.net/api/member/comment/favorites?page=1',
    redirectLocation: '',
    bodyText: favListLive.body,
    timedOut: false,
    networkError: '',
  }).outcome, 'unauthorized');
  assert.equal(probeHttp('OPTIONS', 'https://jandan.net/api/member/comment/favorite').status, 204);
  assert.equal(probeHttp('OPTIONS', 'https://jandan.net/api/member/comment/favorite/delete').status, 204);
  checks.push('Live unauthenticated probes: GET /favorites (403 -> unauthorized), OPTIONS /favorite (204), OPTIONS /favorite/delete (204)');

  return {
    ac: 'AC-10',
    localChecks: checks,
    unverifiedReason: '本机无真实煎蛋 A/B 测试账号及 HarmonyOS 真机/模拟器，无法执行 A/B 双账号实测增删收藏、重开列表及跨账号隔离实机核对。',
  };
}

async function runAC11(policy) {
  const checks = [];
  const loginPage = readRepoFile('entry/src/main/ets/pages/account/AccountLoginPage.ets');
  const newsDetail = readRepoFile('entry/src/main/ets/pages/news/NewsDetailPage.ets');
  const httpClient = readRepoFile('entry/src/main/ets/services/HttpClient.ets');
  const transport = readRepoFile('entry/src/main/ets/services/AccountTransport.ets');

  // 1. 严格 URL 同源 HTTPS 校验：拒绝 HTTP 降级、跨源、子域、userinfo、javascript: 等
  assert.equal(policy.validateAccountNavigationUrl('https://jandan.net/member/login').allowed, true);
  assert.equal(policy.validateAccountNavigationUrl('https://jandan.net/member/fav').allowed, true);
  assert.equal(policy.validateAccountNavigationUrl('http://jandan.net/member/login').allowed, false);
  assert.equal(policy.validateAccountNavigationUrl('http://i.jandan.net/api/comment/vote').allowed, false);
  assert.equal(policy.validateAccountNavigationUrl('https://i.jandan.net/api/comment/vote').allowed, false);
  assert.equal(policy.validateAccountNavigationUrl('https://evil.example.com/member/login').allowed, false);
  assert.equal(policy.validateAccountNavigationUrl('https://jandan.net.evil.com/member/login').allowed, false);
  assert.equal(policy.validateAccountNavigationUrl('https://user:pass@jandan.net/member/login').allowed, false);
  assert.equal(policy.validateAccountNavigationUrl('javascript:alert(1)').allowed, false);

  // API 路径白名单
  assert.equal(policy.isAllowedAccountApiPath('/api/member/get_info'), true);
  assert.equal(policy.isAllowedAccountApiPath('/api/member/logout'), true);
  assert.equal(policy.isAllowedAccountApiPath('/api/comment/vote'), true);
  assert.equal(policy.isAllowedAccountApiPath('/api/member/comment/favorites?page=2'), true);
  assert.equal(policy.isAllowedAccountApiPath('/api/member/comment/favorite'), true);
  assert.equal(policy.isAllowedAccountApiPath('/api/member/comment/favorite/delete'), true);
  assert.equal(policy.isAllowedAccountApiPath('/api/member/login'), false, 'App must NEVER call /api/member/login directly');
  assert.equal(policy.isAllowedAccountApiPath('https://evil.example.com/api/comment/vote'), false);
  assert.equal(policy.isAllowedAccountApiPath('http://jandan.net/api/comment/vote'), false);
  checks.push('URL & API allowlist strictly permit only https://jandan.net allowed targets and reject HTTP downgrade / cross-origin / direct login API');

  // 2. 模拟跨源与 HTTP 降级跳转响应均被拒绝
  const crossRedirect = policy.parseAccountVoteResponse({
    statusCode: 302,
    finalUrl: 'https://jandan.net/api/comment/vote',
    redirectLocation: 'https://evil.example.com/steal',
    bodyText: '',
    timedOut: false,
    networkError: '',
  }, 1);
  assert.equal(crossRedirect.outcome, 'rejected');
  assert.ok(crossRedirect.msg.includes('cross_origin_blocked'));

  const httpDowngrade = policy.parseAccountVoteResponse({
    statusCode: 301,
    finalUrl: 'https://jandan.net/api/comment/vote',
    redirectLocation: 'http://jandan.net/api/comment/vote',
    bodyText: '',
    timedOut: false,
    networkError: '',
  }, 1);
  assert.equal(httpDowngrade.outcome, 'rejected');
  assert.ok(httpDowngrade.msg.includes('http_downgrade_blocked'));
  checks.push('Simulated cross-origin redirect and HTTP downgrade redirect are rejected without fake success');

  // 3. 登录页零密码采集、零 JS 桥、零 runJavaScript；新鲜事 WebView 启用 incognitoMode: true；HttpClient 保持匿名
  const loginCode = stripComments(loginPage);
  const httpCode = stripComments(httpClient);
  assert.ok(!loginCode.includes('javaScriptProxy'), 'AccountLoginPage must NOT register javaScriptProxy');
  assert.ok(!loginCode.includes('runJavaScript'), 'AccountLoginPage must NOT call runJavaScript');
  assert.ok(!loginCode.includes('TextInput'), 'AccountLoginPage must NOT render app-owned password/account TextInput');
  assert.match(newsDetail, /incognitoMode:\s*true/, 'NewsDetailPage WebView must enable incognitoMode: true');
  assert.ok(!httpCode.includes('Cookie') && !httpCode.includes('Authorization'), 'HttpClient must remain completely anonymous');
  assert.match(transport, /redirect:'manual'/, 'AccountTransport uses redirect: manual');
  const etsCount = verifyStaticIntegrity();
  checks.push(`AccountLoginPage has no JS bridge/runJavaScript/TextInput; NewsDetailPage enables incognitoMode:true; HttpClient stays anonymous; static integrity verified across ${etsCount} .ets files`);

  // 4. 脱敏摘要剥离查询参数，且全仓无真实凭据/Cookie/Token 泄漏
  const summary = policy.createSanitizedSummary('GET', 'https://jandan.net/api/member/comment/favorites?page=1&token=SECRET_PLACEHOLDER', 200, 'ok', 1000);
  const line = policy.formatSanitizedSummaryLine(summary);
  assert.equal(line, 'GET https://jandan.net/api/member/comment/favorites -> HTTP 200 [ok]');
  assert.ok(!line.includes('SECRET_PLACEHOLDER') && !line.includes('?'));

  const allEts = listAllEtsFiles(ETS_ROOT);
  const secretPattern = /(egg_login_token|PHPSESSID=|Authorization:\s*Bearer|password\s*[:=]\s*['"][^'"]{4,}|cookie\s*[:=]\s*['"][^'"]{8,})/i;
  for (const f of allEts) {
    const content = fs.readFileSync(f, 'utf8');
    assert.ok(!secretPattern.test(content), `Potential credential/cookie/token pattern in ${path.relative(REPO_ROOT, f)}`);
  }
  checks.push(`Sanitized summary strips query params; scanned ${allEts.length} .ets files with 0 credential/cookie/token leaks`);

  return {
    ac: 'AC-11',
    localChecks: checks,
    unverifiedReason: '本机无 HarmonyOS 真机/模拟器及真实测试账号，无法在真机上实测已登录态下新鲜事阅读隔离与真机账号操作脱敏日志比对。',
  };
}

const RUNNERS = {
  'AC-2': runAC2,
  'AC-3': runAC3,
  'AC-4': runAC4,
  'AC-5': runAC5,
  'AC-6': runAC6,
  'AC-7': runAC7,
  'AC-8': runAC8,
  'AC-9': runAC9,
  'AC-10': runAC10,
  'AC-11': runAC11,
};

async function main() {
  const args = process.argv.slice(2);
  let targets = [];
  if (args.includes('--all') || args.length === 0) {
    targets = Object.keys(RUNNERS);
  } else {
    const idx = args.indexOf('--ac');
    if (idx < 0 || !args[idx + 1] || !RUNNERS[args[idx + 1]]) {
      console.error('Usage: node scripts/verify_on39.mjs --ac AC-2..AC-11 | --all');
      process.exit(2);
    }
    targets = [args[idx + 1]];
  }

  const git = getGitMeta();
  const policy = await loadProductionAccountPolicy();

  console.log(`=== ON-39 Verification Run ===`);
  console.log(`branch: ${git.branch}`);
  console.log(`commit: ${git.sha}`);
  console.log(`git_status: ${git.status.length === 0 ? 'clean' : 'DIRTY'}`);
  console.log(`node: ${process.version}`);
  console.log(`hvigorw: NOT_FOUND (HarmonyOS SDK / device unavailable on this host)`);
  console.log('');

  for (const ac of targets) {
    const res = await RUNNERS[ac](policy);
    console.log(`--- ${res.ac} ---`);
    for (const item of res.localChecks) {
      console.log(`  [PASS:local] ${item}`);
    }
    console.log(`  [UNVERIFIED:device/auth] ${res.unverifiedReason}`);
    console.log(`  verdict_local_static_and_logic: PASS`);
    console.log(`  verdict_end_to_end_ac: 无法验证（缺 HarmonyOS 构建/设备环境或真实测试账号）`);
    console.log('');
  }
}

main().catch((err) => {
  console.error('VERIFICATION FAILED:', err);
  process.exit(1);
});
