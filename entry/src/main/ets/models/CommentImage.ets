/**
 * 社区流图片（api.jandan.net v1 images[]）
 */
export class CommentImage {
  url: string = '';
  full_url: string = '';
  host: string = '';
  thumb_size: string = '';
  ext: string = '';
  file_name: string = '';

  /** 列表缩略图优先 url，缺省回退 full_url */
  getThumbUrl(): string {
    return this.url.length > 0 ? this.url : this.full_url;
  }

  /** 大图 / GIF 优先 full_url */
  getFullUrl(): string {
    return this.full_url.length > 0 ? this.full_url : this.url;
  }

  static fromJson(obj: object): CommentImage {
    const img = new CommentImage();
    const o = obj as Record<string, Object>;
    img.url = (o['url'] as string) ?? '';
    img.full_url = (o['full_url'] as string) ?? '';
    img.host = (o['host'] as string) ?? '';
    img.thumb_size = (o['thumb_size'] as string) ?? '';
    img.ext = (o['ext'] as string) ?? '';
    img.file_name = (o['file_name'] as string) ?? '';
    return img;
  }
}
