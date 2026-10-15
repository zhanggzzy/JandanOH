import { NewsListPage } from '../pages/news/NewsListPage';
import { FeedListPage } from '../pages/feed/FeedListPage';
import { HotTabPage } from '../pages/more/HotTabPage';
import { CategoryIds } from '../services/CategoryIds';
import {
  HOME_TAB_BEAUTY,
  HOME_TAB_DUAN,
  HOME_TAB_HOT,
  HOME_TAB_NEWS,
  HOME_TAB_OOXX,
  HOME_TAB_PIC,
  HOME_TAB_QA,
  HOME_TAB_TREEHOLE
} from '../constants/HomeTabConfig';
import { STORAGE_NSFW_ENABLED } from '../services/AppPreferences';

/**
 * 按 tab key 挂载对应列表（供 Swiper 子页复用）
 */
@Component
export struct TabPageHost {
  @Prop tabKey: string = HOME_TAB_PIC;
  @StorageProp(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;

  build() {
    Column() {
      if (this.tabKey === HOME_TAB_HOT) {
        HotTabPage()
      } else if (this.tabKey === HOME_TAB_NEWS) {
        NewsListPage()
      } else if (this.tabKey === HOME_TAB_PIC) {
        FeedListPage({ postId: CategoryIds.PIC })
      } else if (this.tabKey === HOME_TAB_DUAN) {
        FeedListPage({ postId: CategoryIds.DUAN })
      } else if (this.tabKey === HOME_TAB_TREEHOLE) {
        FeedListPage({ postId: CategoryIds.TREEHOLE })
      } else if (this.tabKey === HOME_TAB_OOXX) {
        FeedListPage({ postId: CategoryIds.OOXX })
      } else if (this.tabKey === HOME_TAB_QA) {
        FeedListPage({ postId: CategoryIds.QA })
      } else if (this.tabKey === HOME_TAB_BEAUTY) {
        FeedListPage({ postId: CategoryIds.BEAUTY, maskNsfw: !this.nsfwEnabled })
      } else {
        FeedListPage({ postId: CategoryIds.PIC })
      }
    }
    .width('100%')
    .height('100%')
  }
}
