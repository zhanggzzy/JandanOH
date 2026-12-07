export class MemberInfo {
  id: number = 0;
  nickname: string = '';
  membership: number = 0;

  static fromJson(obj: object): MemberInfo {
    const member = new MemberInfo();
    const data = obj as Record<string, Object>;
    const id = Number(data['id']);
    const membership = Number(data['membership']);
    member.id = Number.isSafeInteger(id) && id > 0 ? id : 0;
    member.nickname = typeof data['nickname'] === 'string' ? data['nickname'] as string : '';
    member.membership = Number.isFinite(membership) ? membership : 0;
    return member;
  }
}
