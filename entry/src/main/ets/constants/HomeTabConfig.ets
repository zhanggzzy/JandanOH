/**
 * 首页底部标签配置
 * 默认顺序：无聊图 → 新鲜事 → 更多（图流优先，新闻次之，更多收纳其余）
 * 底部栏最多 4 个；女装不进主栏，仍走「更多」+ showBeauty
 */

export const HOME_TAB_NEWS: string = 'news';
export const HOME_TAB_PIC: string = 'pic';
export const HOME_TAB_DUAN: string = 'duan';
export const HOME_TAB_TREEHOLE: string = 'treehole';
export const HOME_TAB_MORE: string = 'more';
export const HOME_TAB_OOXX: string = 'ooxx';
export const HOME_TAB_QA: string = 'qa';

export const HOME_TAB_MAX: number = 4;

/** 默认启用（≤4）：无聊图、新鲜事、更多 */
export const DEFAULT_HOME_TABS: string[] = [HOME_TAB_PIC, HOME_TAB_NEWS, HOME_TAB_MORE];

export interface HomeTabMeta {
  key: string;
  title: string;
  /** sys.symbol 资源名（用于 SymbolGlyph） */
  symbol: Resource;
}

/** 设置页可选项（含可选进主栏的随手拍/问答） */
export function allSelectableHomeTabs(): HomeTabMeta[] {
  return [
    { key: HOME_TAB_PIC, title: '无聊图', symbol: $r('sys.symbol.picture') },
    { key: HOME_TAB_NEWS, title: '新鲜事', symbol: $r('sys.symbol.doc_text_fill') },
    { key: HOME_TAB_DUAN, title: '段子', symbol: $r('sys.symbol.square_and_pencil') },
    { key: HOME_TAB_TREEHOLE, title: '树洞', symbol: $r('sys.symbol.ellipsis_message') },
    { key: HOME_TAB_OOXX, title: '随手拍', symbol: $r('sys.symbol.camera') },
    { key: HOME_TAB_QA, title: '问答', symbol: $r('sys.symbol.questionmark_circle') },
    { key: HOME_TAB_MORE, title: '更多', symbol: $r('sys.symbol.more') },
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
  return $r('sys.symbol.more');
}

/** 校验并规范化：去重、仅允许已知 key、至少保留 more、最多 HOME_TAB_MAX */
export function normalizeHomeTabs(raw: string[]): string[] {
  const allowed: string[] = [
    HOME_TAB_NEWS, HOME_TAB_PIC, HOME_TAB_DUAN, HOME_TAB_TREEHOLE,
    HOME_TAB_MORE, HOME_TAB_OOXX, HOME_TAB_QA
  ];
  const out: string[] = [];
  for (let i = 0; i < raw.length; i++) {
    const k = raw[i];
    let ok = false;
    for (let j = 0; j < allowed.length; j++) {
      if (allowed[j] === k) {
        ok = true;
        break;
      }
    }
    if (!ok) {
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
  // 若关掉了 more 且数量仍够，允许；但若一个都没有有效 tab 已处理。
  // 保证至少有一个 tab（上面已保证）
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
