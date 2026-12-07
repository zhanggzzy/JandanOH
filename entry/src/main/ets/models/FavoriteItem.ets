export class FavoriteItem {
  id: number = 0;
  comment_id: number = 0;
  comment_author: string = '';
  post_title: string = '';
  comment_date: string = '';
  comment_content: string = '';

  static fromJson(obj: object): FavoriteItem {
    const item = new FavoriteItem();
    const data = obj as Record<string, Object>;
    const id = Number(data['id']);
    const commentId = Number(data['comment_id']);
    item.id = Number.isSafeInteger(id) && id > 0 ? id : 0;
    item.comment_id = Number.isSafeInteger(commentId) && commentId > 0 ? commentId : 0;
    item.comment_author = FavoriteItem.text(data['comment_author']);
    item.post_title = FavoriteItem.text(data['post_title']);
    item.comment_date = FavoriteItem.text(data['comment_date']);
    item.comment_content = FavoriteItem.text(data['comment_content']);
    return item;
  }

  static fromJsonArray(arr: object[]): FavoriteItem[] {
    return arr
      .filter((raw: object) => raw !== null && typeof raw === 'object')
      .map((raw: object) => FavoriteItem.fromJson(raw))
      .filter((item: FavoriteItem) => item.id > 0);
  }

  private static text(value: Object | undefined): string {
    return typeof value === 'string' ? value : '';
  }
}
