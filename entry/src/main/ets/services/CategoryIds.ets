/**
 * 板块 post_id（现网实测，见 docs/research.md）
 * 女装 BEAUTY 默认不在底栏；设置「首页底部标签」勾选后进主栏（开启前确认）
 */
export class CategoryIds {
  static readonly PIC: number = 26402;       // 无聊图
  static readonly OOXX: number = 21183;      // 随手拍（旧「妹子图」API 名）
  static readonly BEAUTY: number = 108629;   // 女装（NSFW，默认隐藏）
  static readonly TREEHOLE: number = 102312; // 树洞
  static readonly DUAN: number = 55592;      // 段子
  static readonly QA: number = 88399;        // 问答
  static readonly ZHOUBIAN: number = 80713;  // 周边

  static displayName(postId: number): string {
    switch (postId) {
      case CategoryIds.PIC:
        return '无聊图';
      case CategoryIds.OOXX:
        return '随手拍';
      case CategoryIds.BEAUTY:
        return '女装';
      case CategoryIds.TREEHOLE:
        return '树洞';
      case CategoryIds.DUAN:
        return '段子';
      case CategoryIds.QA:
        return '问答';
      case CategoryIds.ZHOUBIAN:
        return '周边';
      default:
        return `板块 ${postId}`;
    }
  }
}

/** 兼容常量对象写法（显式接口，符合 ArkTS） */
export interface CategoryMap {
  PIC: number;
  OOXX: number;
  BEAUTY: number;
  TREEHOLE: number;
  DUAN: number;
  QA: number;
  ZHOUBIAN: number;
}

export const Category: CategoryMap = {
  PIC: 26402,
  OOXX: 21183,
  BEAUTY: 108629,
  TREEHOLE: 102312,
  DUAN: 55592,
  QA: 88399,
  ZHOUBIAN: 80713,
};
