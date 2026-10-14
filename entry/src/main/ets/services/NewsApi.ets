import { newsListUrl, newsDetailUrl } from '../constants/Endpoints';
import { HttpClient } from './HttpClient';
import { NewsPost } from '../models/NewsPost';

/**
 * 新鲜事：WordPress REST（?rest_route=/wp/v2/posts）
 * 注意：勿用已失效的 oxwlxoj get_recent_posts
 */
export class NewsApi {
  static async fetchPosts(page: number = 1, perPage: number = 10): Promise<NewsPost[]> {
    const url = newsListUrl(page, perPage);
    const raw = await HttpClient.getJson(url);
    if (!Array.isArray(raw)) {
      throw new Error('新鲜事响应不是数组');
    }
    return NewsPost.fromJsonArray(raw as object[]);
  }

  static async fetchPost(postId: number): Promise<NewsPost> {
    const url = newsDetailUrl(postId);
    const raw = await HttpClient.getJson(url);
    return NewsPost.fromJson(raw as object);
  }
}
