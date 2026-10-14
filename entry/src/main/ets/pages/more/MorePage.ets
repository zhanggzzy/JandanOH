import { CategoryIds } from '../../services/CategoryIds';
import {
  STORAGE_NSFW_ENABLED,
  STORAGE_SHOW_BEAUTY
} from '../../services/AppPreferences';
import router from '@ohos.router';

interface MoreEntry {
  title: string;
  subtitle: string;
  kind: string; // hot | feed
  postId: number;
  nsfw: boolean;
}

/**
 * 「更多」Tab：热榜 / 随手拍 / 问答 /（可选）女装
 */
@Component
export struct MorePage {
  @StorageLink(STORAGE_SHOW_BEAUTY) showBeauty: boolean = false;
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;

  private baseEntries(): MoreEntry[] {
    return [
      {
        title: '热榜',
        subtitle: '4 小时 / 3 日图 / 7 日图',
        kind: 'hot',
        postId: 0,
        nsfw: false,
      },
      {
        title: '随手拍',
        subtitle: `post_id ${CategoryIds.OOXX}（原 ooxx）`,
        kind: 'feed',
        postId: CategoryIds.OOXX,
        nsfw: false,
      },
      {
        title: '问答',
        subtitle: `post_id ${CategoryIds.QA}`,
        kind: 'feed',
        postId: CategoryIds.QA,
        nsfw: false,
      },
    ];
  }

  private entries(): MoreEntry[] {
    const list = this.baseEntries();
    if (this.showBeauty) {
      list.push({
        title: '女装',
        subtitle: `post_id ${CategoryIds.BEAUTY} · NSFW，设置中开启`,
        kind: 'feed',
        postId: CategoryIds.BEAUTY,
        nsfw: true,
      });
    }
    return list;
  }

  private openEntry(entry: MoreEntry): void {
    if (entry.kind === 'hot') {
      router.pushUrl({ url: 'pages/more/HotListPage' });
      return;
    }
    router.pushUrl({
      url: 'pages/feed/FeedSectionPage',
      params: {
        postId: entry.postId,
        title: entry.title,
        maskNsfw: entry.nsfw && !this.nsfwEnabled,
      }
    });
  }

  build() {
    Column() {
      Text('更多板块')
        .fontSize(13)
        .fontColor($r('app.color.secondary_text'))
        .margin({ left: 16, top: 12, bottom: 8 })
        .alignSelf(ItemAlign.Start)

      List({ space: 0 }) {
        ForEach(this.entries(), (entry: MoreEntry) => {
          ListItem() {
            Row() {
              Column() {
                Row({ space: 8 }) {
                  Text(entry.title)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.primary_text'))
                  if (entry.nsfw) {
                    Text('NSFW')
                      .fontSize(10)
                      .fontColor(Color.White)
                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                      .backgroundColor($r('app.color.accent'))
                      .borderRadius(4)
                  }
                }
                Text(entry.subtitle)
                  .fontSize(12)
                  .fontColor($r('app.color.secondary_text'))
                  .margin({ top: 4 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              // 女装入口可选模糊提示
              if (entry.nsfw && !this.nsfwEnabled) {
                Text('已遮罩')
                  .fontSize(11)
                  .fontColor($r('app.color.secondary_text'))
                  .margin({ right: 8 })
              }
              Text('›')
                .fontSize(20)
                .fontColor($r('app.color.secondary_text'))
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.card_background'))
            .opacity(entry.nsfw && !this.nsfwEnabled ? 0.85 : 1)
            .onClick(() => {
              this.openEntry(entry);
            })
          }
        }, (entry: MoreEntry) => `more-${entry.title}-${entry.postId}`)
      }
      .width('100%')
      .layoutWeight(1)
      .divider({
        strokeWidth: 0.5,
        color: $r('app.color.divider'),
        startMargin: 16,
        endMargin: 16
      })

      Text('女装默认关闭，可在「设置」中开启。无聊图等亦可能含不适内容。')
        .fontSize(11)
        .fontColor($r('app.color.secondary_text'))
        .margin({ left: 16, right: 16, top: 8, bottom: 16 })
        .alignSelf(ItemAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }
}
