/**
 * 新鲜事 HTML 简易处理（MVP：去标签 / 包一层完整文档给 Web）
 */
export class HtmlUtil {
  static stripTags(html: string): string {
    return (html ?? '')
      .replace(/<script[\s\S]*?<\/script>/gi, '')
      .replace(/<style[\s\S]*?<\/style>/gi, '')
      .replace(/<[^>]+>/g, '')
      .replace(/&nbsp;/g, ' ')
      .replace(/&amp;/g, '&')
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"')
      .replace(/&#39;/g, "'")
      .replace(/\s+/g, ' ')
      .trim();
  }

  /** 给 Web 组件用的移动端可读 HTML 壳 */
  static wrapArticle(title: string, bodyHtml: string, dark: boolean = false): string {
    const bg = dark ? '#121212' : '#FFFFFF';
    const fg = dark ? '#EDEDED' : '#222222';
    const safeTitle = HtmlUtil.escape(title);
    return `<!DOCTYPE html><html><head><meta charset="utf-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=2"/>
<style>
body{margin:16px;font-family:-apple-system,BlinkMacSystemFont,"PingFang SC",sans-serif;
background:${bg};color:${fg};line-height:1.7;font-size:16px;word-break:break-word;}
img{max-width:100%;height:auto;border-radius:6px;display:block;margin:12px 0;}
h1{font-size:22px;line-height:1.35;margin:0 0 12px;}
blockquote{margin:12px 0;padding:8px 12px;border-left:3px solid #E74C3C;opacity:0.9;}
a{color:#2980B9;}
p{margin:0 0 12px;}
</style></head><body>
<h1>${safeTitle}</h1>
${bodyHtml ?? ''}
</body></html>`;
  }

  static escape(text: string): string {
    return (text ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }
}
