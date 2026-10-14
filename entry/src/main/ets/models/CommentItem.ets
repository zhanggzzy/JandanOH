import { CommentImage } from './CommentImage';

/**
 * 社区流条目（无聊图 / 段子 / 树洞 等）
 * 对应 GET /api/v1/comment/list/{post_id}
 */
export class CommentItem {
  id: number = 0;
  post_id: number = 0;
  author: string = '';
  author_type: number = 0;
  date: string = '';
  date_unix: number = 0;
  post_title: string = '';
  content: string = '';
  user_id: number = 0;
  vote_positive: number = 0;
  vote_negative: number = 0;
  images: CommentImage[] = [];
  sub_comment_count: number = 0;
  ip_location: string = '';
  avatar_ref: string = '';
  avatar_type: number = 0;
  primary_badge_id: number = 0;

  static fromJson(obj: object): CommentItem {
    const item = new CommentItem();
    const o = obj as Record<string, Object>;
    item.id = Number(o['id'] ?? 0);
    item.post_id = Number(o['post_id'] ?? 0);
    item.author = (o['author'] as string) ?? '';
    item.author_type = Number(o['author_type'] ?? 0);
    item.date = (o['date'] as string) ?? '';
    item.date_unix = Number(o['date_unix'] ?? 0);
    item.post_title = (o['post_title'] as string) ?? '';
    item.content = (o['content'] as string) ?? '';
    item.user_id = Number(o['user_id'] ?? 0);
    item.vote_positive = Number(o['vote_positive'] ?? 0);
    item.vote_negative = Number(o['vote_negative'] ?? 0);
    item.sub_comment_count = Number(o['sub_comment_count'] ?? 0);
    item.ip_location = (o['ip_location'] as string) ?? '';
    item.avatar_ref = (o['avatar_ref'] as string) ?? '';
    item.avatar_type = Number(o['avatar_type'] ?? 0);
    item.primary_badge_id = Number(o['primary_badge_id'] ?? 0);

    const imgs = o['images'];
    if (imgs !== undefined && imgs !== null && Array.isArray(imgs)) {
      const arr = imgs as object[];
      item.images = arr.map((raw: object) => CommentImage.fromJson(raw));
    }
    return item;
  }

  static fromJsonArray(arr: object[]): CommentItem[] {
    return arr.map((raw: object) => CommentItem.fromJson(raw));
  }
}
