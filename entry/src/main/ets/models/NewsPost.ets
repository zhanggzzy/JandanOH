/**
 * WordPress REST 新鲜事
 * GET https://jandan.net/?rest_route=/wp/v2/posts
 */
export class RenderedField {
  rendered: string = '';
}

export class NewsPost {
  id: number = 0;
  date: string = '';
  link: string = '';
  title: RenderedField = new RenderedField();
  excerpt: RenderedField = new RenderedField();
  content: RenderedField = new RenderedField();
  author: number = 0;
  featured_media: number = 0;

  /** 从 excerpt / content HTML 中取第一张图 URL（可选缩略） */
  thumbnailUrl: string = '';

  static fromJson(obj: object): NewsPost {
    const post = new NewsPost();
    const o = obj as Record<string, Object>;
    post.id = Number(o['id'] ?? 0);
    post.date = (o['date'] as string) ?? '';
    post.link = (o['link'] as string) ?? '';
    post.author = Number(o['author'] ?? 0);
    post.featured_media = Number(o['featured_media'] ?? 0);

    const titleObj = o['title'] as Record<string, Object> | undefined;
    if (titleObj) {
      post.title.rendered = (titleObj['rendered'] as string) ?? '';
    }
    const excerptObj = o['excerpt'] as Record<string, Object> | undefined;
    if (excerptObj) {
      post.excerpt.rendered = (excerptObj['rendered'] as string) ?? '';
    }
    const contentObj = o['content'] as Record<string, Object> | undefined;
    if (contentObj) {
      post.content.rendered = (contentObj['rendered'] as string) ?? '';
    }

    post.thumbnailUrl = NewsPost.extractFirstImg(post.content.rendered)
      || NewsPost.extractFirstImg(post.excerpt.rendered);
    return post;
  }

  static fromJsonArray(arr: object[]): NewsPost[] {
    return arr.map((raw: object) => NewsPost.fromJson(raw));
  }

  private static extractFirstImg(html: string): string {
    if (!html || html.length === 0) {
      return '';
    }
    const match = html.match(/<img[^>]+src=["']([^"']+)["']/i);
    return match && match.length > 1 ? match[1] : '';
  }

  /** 去 HTML 后的纯文本摘要 */
  plainExcerpt(): string {
    return (this.excerpt.rendered || '')
      .replace(/<[^>]+>/g, '')
      .replace(/&nbsp;/g, ' ')
      .replace(/&amp;/g, '&')
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&#?\w+;/g, '')
      .trim();
  }

  plainTitle(): string {
    return (this.title.rendered || '')
      .replace(/<[^>]+>/g, '')
      .replace(/&amp;/g, '&')
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .trim();
  }
}
