/**
 * 将 content 中的 #img# 占位按 images 顺序拆成文本 / 图片段
 */
export enum ContentSegmentType {
  TEXT = 0,
  IMAGE = 1,
}

export class ContentSegment {
  type: ContentSegmentType = ContentSegmentType.TEXT;
  text: string = '';
  imageUrl: string = '';
  fullImageUrl: string = '';
  imageIndex: number = -1;

  static textOf(text: string): ContentSegment {
    const s = new ContentSegment();
    s.type = ContentSegmentType.TEXT;
    s.text = text;
    return s;
  }

  static imageOf(thumb: string, full: string, index: number): ContentSegment {
    const s = new ContentSegment();
    s.type = ContentSegmentType.IMAGE;
    s.imageUrl = thumb;
    s.fullImageUrl = full;
    s.imageIndex = index;
    return s;
  }
}

export interface ImageLike {
  getThumbUrl(): string;
  getFullUrl(): string;
}

export class ContentParser {
  private static readonly PLACEHOLDER: string = '#img#';

  /**
   * 按 #img# 切分；每个占位消耗 images 中下一张图。
   * 多余图片追加到末尾；多余占位保留为文字。
   */
  static parse(content: string, images: ImageLike[]): ContentSegment[] {
    const segments: ContentSegment[] = [];
    const src = content ?? '';
    let imgIndex = 0;
    let cursor = 0;
    let pos = src.indexOf(ContentParser.PLACEHOLDER);

    while (pos >= 0) {
      if (pos > cursor) {
        const text = src.substring(cursor, pos).trim();
        if (text.length > 0) {
          segments.push(ContentSegment.textOf(text));
        }
      }
      if (imgIndex < images.length) {
        const img = images[imgIndex];
        segments.push(ContentSegment.imageOf(img.getThumbUrl(), img.getFullUrl(), imgIndex));
        imgIndex++;
      } else {
        // 无对应图时保留占位文本，避免丢内容
        segments.push(ContentSegment.textOf(ContentParser.PLACEHOLDER));
      }
      cursor = pos + ContentParser.PLACEHOLDER.length;
      pos = src.indexOf(ContentParser.PLACEHOLDER, cursor);
    }

    if (cursor < src.length) {
      const rest = src.substring(cursor).trim();
      if (rest.length > 0) {
        segments.push(ContentSegment.textOf(rest));
      }
    }

    // 未消费完的图片追加
    while (imgIndex < images.length) {
      const img = images[imgIndex];
      segments.push(ContentSegment.imageOf(img.getThumbUrl(), img.getFullUrl(), imgIndex));
      imgIndex++;
    }

    // 纯文本且无图时，整段作为 TEXT
    if (segments.length === 0 && src.trim().length > 0) {
      segments.push(ContentSegment.textOf(src.trim()));
    }
    return segments;
  }

  /** 去掉 #img# 后的纯文本预览 */
  static plainText(content: string): string {
    return (content ?? '')
      .split(ContentParser.PLACEHOLDER)
      .map((p: string) => p.trim())
      .filter((p: string) => p.length > 0)
      .join('\n');
  }
}
