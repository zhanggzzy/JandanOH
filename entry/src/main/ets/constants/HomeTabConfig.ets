import { CategoryIds } from '../services/CategoryIds';

/**
 * 首页底部标签配置
 * 默认顺序：热榜 → 无聊图 → 新鲜事 → 段子
 * 底部栏 1–5 个；恰好 1 个时隐藏底栏；设置页勾选 + ↑↓ 排序
 * 「更多」已移除；女装可进主栏（设置勾选，开启前成人内容确认）
 */

export const HOME_TAB_HOT: string = 'hot';
export const HOME_TAB_NEWS: string = 'news';
export const HOME_TAB_PIC: string = 'pic';
export const HOME_TAB_DUAN: string = 'duan';
export const HOME_TAB_TREEHOLE: string = 'treehole';
export const HOME_TAB_OOXX: string = 'ooxx';
export const HOME_TAB_QA: string = 'qa';
/** 女装（NSFW）；默认不在 DEFAULT_HOME_TABS */
export const HOME_TAB_BEAUTY: string = 'beauty';
/** @deprecated 已移除主栏；normalize 时剔除 */
export const HOME_TAB_MORE: string = 'more';

export const HOME_TAB_MIN: number = 1;
export const HOME_TAB_MAX: number = 5;

/** 默认启用：热榜、无聊图、新鲜事、段子 */
export const DEFAULT_HOME_TABS: string[] = [
  HOME_TAB_HOT, HOME_TAB_PIC, HOME_TAB_NEWS, HOME_TAB_DUAN
];

export interface HomeTabMeta {
  key: string;
  title: string;
  /** sys.symbol 资源名（用于 SymbolGlyph） */
  symbol: Resource;
}

/** 设置页可选项（可进主栏的全部板块；不含「更多」；含女装） */
export function allSelectableHomeTabs(): HomeTabMeta[] {
  return [
    { key: HOME_TAB_HOT, title: '热榜', symbol: $r('sys.symbol.star_fill') },
    { key: HOME_TAB_PIC, title: '无聊图', symbol: $r('sys.symbol.picture') },
    { key: HOME_TAB_NEWS, title: '新鲜事', symbol: $r('sys.symbol.doc_text_fill') },
    { key: HOME_TAB_DUAN, title: '段子', symbol: $r('sys.symbol.square_and_pencil') },
    { key: HOME_TAB_TREEHOLE, title: '树洞', symbol: $r('sys.symbol.ellipsis_message') },
    { key: HOME_TAB_OOXX, title: '随手拍', symbol: $r('sys.symbol.camera') },
    { key: HOME_TAB_QA, title: '问答', symbol: $r('sys.symbol.questionmark_circle') },
    { key: HOME_TAB_BEAUTY, title: '女装', symbol: $r('sys.symbol.person') },
  ];
}

export function homeTabTitle(key: string): string {
  const list = allSelectableHomeTabs();
  for (let i = 0; i < list.length; i++) {
    if (list[i].key === key) {
      return list[i].title;
    }
  }
  return key;
}

export function homeTabSymbol(key: string): Resource {
  const list = allSelectableHomeTabs();
  for (let i = 0; i < list.length; i++) {
    if (list[i].key === key) {
      return list[i].symbol;
    }
  }
  return $r('sys.symbol.picture');
}

/** 板块 key → post_id；热榜 / 新鲜事 返回 0 */
export function homeTabPostId(key: string): number {
  if (key === HOME_TAB_PIC) {
    return CategoryIds.PIC;
  }
  if (key === HOME_TAB_DUAN) {
    return CategoryIds.DUAN;
  }
  if (key === HOME_TAB_TREEHOLE) {
    return CategoryIds.TREEHOLE;
  }
  if (key === HOME_TAB_OOXX) {
    return CategoryIds.OOXX;
  }
  if (key === HOME_TAB_QA) {
    return CategoryIds.QA;
  }
  if (key === HOME_TAB_BEAUTY) {
    return CategoryIds.BEAUTY;
  }
  return 0;
}

function isAllowedTab(key: string): boolean {
  const allowed: string[] = [
    HOME_TAB_HOT, HOME_TAB_NEWS, HOME_TAB_PIC, HOME_TAB_DUAN,
    HOME_TAB_TREEHOLE, HOME_TAB_OOXX, HOME_TAB_QA, HOME_TAB_BEAUTY
  ];
  for (let i = 0; i < allowed.length; i++) {
    if (allowed[i] === key) {
      return true;
    }
  }
  return false;
}

/** 校验并规范化：去重、剔除 more、仅允许已知 key、1–HOME_TAB_MAX */
export function normalizeHomeTabs(raw: string[]): string[] {
  const out: string[] = [];
  for (let i = 0; i < raw.length; i++) {
    const k = raw[i];
    if (k === HOME_TAB_MORE) {
      continue;
    }
    if (!isAllowedTab(k)) {
      continue;
    }
    let dup = false;
    for (let j = 0; j < out.length; j++) {
      if (out[j] === k) {
        dup = true;
        break;
      }
    }
    if (!dup) {
      out.push(k);
    }
    if (out.length >= HOME_TAB_MAX) {
      break;
    }
  }
  if (out.length === 0) {
    return DEFAULT_HOME_TABS.slice();
  }
  return out;
}

export function parseHomeTabsJson(json: string): string[] {
  try {
    const arr = JSON.parse(json) as Object[];
    if (!Array.isArray(arr)) {
      return DEFAULT_HOME_TABS.slice();
    }
    const raw: string[] = [];
    for (let i = 0; i < arr.length; i++) {
      const v = arr[i];
      if (typeof v === 'string') {
        raw.push(v);
      }
    }
    return normalizeHomeTabs(raw);
  } catch (_e) {
    return DEFAULT_HOME_TABS.slice();
  }
}

export function homeTabsToJson(tabs: string[]): string {
  return JSON.stringify(normalizeHomeTabs(tabs));
}

/** 在已选列表中移动一项（设置页拖拽） */
export function moveHomeTab(tabs: string[], from: number, to: number): string[] {
  const list = normalizeHomeTabs(tabs);
  if (from < 0 || from >= list.length || to < 0 || to >= list.length || from === to) {
    return list;
  }
  const item = list[from];
  list.splice(from, 1);
  list.splice(to, 0, item);
  return normalizeHomeTabs(list);
}
