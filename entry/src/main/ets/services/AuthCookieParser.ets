const SESSION_COOKIE_NAMES: string[] = ['egg_auth', 'egg_data', 'egg_login_uid', 'egg_login_nickname'];
const COOKIE_VALUE: RegExp = /^[!-~]+$/;

export function parseSessionCookies(rawCookie: string): Record<string, string> {
  const cookies: Record<string, string> = {};
  for (const part of rawCookie.split(';')) {
    const separator = part.indexOf('=');
    if (separator < 1) {
      continue;
    }
    const key = part.slice(0, separator).trim();
    const value = part.slice(separator + 1).trim();
    if (SESSION_COOKIE_NAMES.includes(key) && COOKIE_VALUE.test(value)) {
      cookies[key] = value;
    }
  }
  return cookies;
}

export function buildCookieHeader(cookies: Record<string, string>): string {
  const parts: string[] = [];
  for (const name of SESSION_COOKIE_NAMES) {
    const value = cookies[name];
    if (value && COOKIE_VALUE.test(value) && !value.includes(';')) {
      parts.push(`${name}=${value}`);
    }
  }
  return parts.join('; ');
}

export function isJandanCookieDomain(url: string): boolean {
  return /^https:\/\/jandan\.net(?:[/?#]|$)/i.test(url) && !/[\\\x00-\x20\x7f]/.test(url);
}

export function redactSecrets(text: string): string {
  return text
    .replace(/\bCookie[ \t]*:[^\r\n]*(?:\r?\n[ \t]+[^\r\n]*)*/gi, 'Cookie: [REDACTED]')
    .replace(/\b(egg_auth|egg_data|egg_login_uid|egg_login_nickname)\s*=\s*[^;\r\n]*/gi, '$1=[REDACTED]');
}
