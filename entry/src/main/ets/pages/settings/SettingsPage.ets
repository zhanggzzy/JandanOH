import router from '@ohos.router';
import { bundleManager, common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AppPreferences,
  STORAGE_ACCOUNT_ENABLED,
  STORAGE_HOME_TABS,
  STORAGE_NSFW_ENABLED,
  STORAGE_STATUS_BAR_PX
} from '../../services/AppPreferences';
import {
  AccountSession,
  STORAGE_ACCOUNT_ERROR_MSG,
  STORAGE_ACCOUNT_NICKNAME,
  STORAGE_ACCOUNT_STATUS,
  STORAGE_ACCOUNT_USER_ID
} from '../../services/AccountSession';
import {
  ACCOUNT_ENABLE_DIALOG_MESSAGE,
  ACCOUNT_ENABLE_DIALOG_TITLE
} from '../../services/AccountPolicy';
import { STORAGE_ACCOUNT_LOG_LINES } from '../../services/AccountTransport';
import {
  allSelectableHomeTabs,
  HOME_TAB_BEAUTY,
  HOME_TAB_MAX,
  HOME_TAB_MIN,
  HomeTabMeta,
  homeTabTitle,
  moveHomeTab,
  parseHomeTabsJson
} from '../../constants/HomeTabConfig';

/**
 * 设置：账号功能开关（默认关闭、开启前明示官方授权提示）/ NSFW / 首页底部标签（勾选 + ↑↓ 排序）
 */
@Entry
@Component
struct SettingsPage {
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;
  @StorageLink(STORAGE_HOME_TABS) homeTabsJson: string = '[]';
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;
  @StorageProp(STORAGE_ACCOUNT_ENABLED) accountEnabled: boolean = false;
  @StorageProp(STORAGE_ACCOUNT_STATUS) accountStatus: string = 'disabled';
  @StorageProp(STORAGE_ACCOUNT_USER_ID) accountUserId: number = 0;
  @StorageProp(STORAGE_ACCOUNT_NICKNAME) accountNickname: string = '';
  @StorageProp(STORAGE_ACCOUNT_ERROR_MSG) accountErrorMsg: string = '';
  @StorageProp(STORAGE_ACCOUNT_LOG_LINES) accountLogLinesJson: string = '[]';

  /** 拒绝超限 / 取消确认时强制重建 Toggle */
  @State private tabToggleEpoch: number = 0;
  @State private accountToggleEpoch: number = 0;
  @State private showAccountLogs: boolean = false;
  @State private topInsetVp: number = 0;
  /** 来自 bundle 的 versionName（AppScope/app.json5） */
  @State private appVersionName: string = '';

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).catch(() => {});
    this.syncTopInset();
    this.loadAppVersion();
  }

  private loadAppVersion(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT
      );
      this.appVersionName = info.versionName ?? '';
    } catch (_e) {
      this.appVersionName = '';
    }
  }

  aboutToUpdate(): void {
    this.syncTopInset();
  }

  private syncTopInset(): void {
    try {
      const vp = this.getUIContext().px2vp(this.statusBarPx);
      this.topInsetVp = vp > 0 ? vp : 0;
    } catch (_e) {
      this.topInsetVp = 0;
    }
  }

  private enabledKeys(): string[] {
    return parseHomeTabsJson(this.homeTabsJson);
  }

  private isTabOn(key: string): boolean {
    const keys = this.enabledKeys();
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] === key) {
        return true;
      }
    }
    return false;
  }

  private parsedAccountLogs(): string[] {
    try {
      const arr = JSON.parse(this.accountLogLinesJson) as string[];
      return Array.isArray(arr) ? arr : [];
    } catch (_e) {
      return [];
    }
  }

  private showToastSafe(message: string): void {
    try {
      promptAction.showToast({ message: message, duration: 2200 });
    } catch (_e) {
      // ignore
    }
  }

  private onAccountToggleChange(wantOn: boolean): void {
    if (wantOn === this.accountEnabled) {
      return;
    }
    if (wantOn) {
      // Toggle 已视觉打开：先回滚，用户阅读并确认官方授权提示后再真正写入生效
      this.accountToggleEpoch = this.accountToggleEpoch + 1;
      try {
        AlertDialog.show({
          title: ACCOUNT_ENABLE_DIALOG_TITLE,
          message: ACCOUNT_ENABLE_DIALOG_MESSAGE,
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '取消',
            action: () => {
              // accountToggleEpoch 已回滚，保持关闭且不展示登录入口
            }
          },
          secondaryButton: {
            value: '确认开启',
            fontColor: $r('app.color.accent'),
            action: () => {
              this.confirmEnableAccount();
            }
          }
        });
      } catch (_e) {
        this.showToastSafe('安全提示对话框不可用，账号功能保持关闭');
      }
      return;
    }
    // 关闭：立即撤销账号访问并清除本机会话，再落盘关闭态
    this.performDisableAccount();
  }

  private async confirmEnableAccount(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AccountSession.enableAccountFeature();
      this.showToastSafe('已开启账号功能，请点击「登录煎蛋」前往官方页登录');
    } catch (_e) {
      this.accountToggleEpoch = this.accountToggleEpoch + 1;
      this.showToastSafe('保存账号开关失败，仍保持关闭');
    }
  }

  private async performDisableAccount(): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AccountSession.disableAccountFeature();
      this.showToastSafe('已关闭账号功能并清除本机会话');
    } catch (_e) {
      this.accountToggleEpoch = this.accountToggleEpoch + 1;
      this.showToastSafe('关闭账号开关保存失败，请重试');
    }
  }

  private confirmLogout(): void {
    try {
      AlertDialog.show({
        title: '退出登录',
        message: '确定退出当前煎蛋账号并清除本机会话吗？账号开关将保持开启。',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: '取消',
          action: () => {}
        },
        secondaryButton: {
          value: '确认退出',
          fontColor: $r('app.color.accent'),
          action: () => {
            this.performLogout();
          }
        }
      });
    } catch (_e) {
      this.performLogout();
    }
  }

  private async performLogout(): Promise<void> {
    await AccountSession.logout();
    this.showToastSafe('已退出登录');
  }

  private async persistTabs(next: string[]): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      // setHomeTabs 会同步 show_beauty（底栏是否含女装）
      await AppPreferences.setHomeTabs(next);
    } catch (_e) {
      AppStorage.setOrCreate(STORAGE_HOME_TABS, this.homeTabsJson);
    }
  }

  private async onNsfwChange(isOn: boolean): Promise<void> {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      await AppPreferences.ensureInit(ctx);
      await AppPreferences.setNsfwEnabled(isOn);
    } catch (_e) {
      this.nsfwEnabled = !isOn;
    }
  }

  private async applyHomeTabToggle(key: string, wantOn: boolean): Promise<void> {
    const current = this.enabledKeys();
    let next: string[] = [];
    if (wantOn) {
      if (current.length >= HOME_TAB_MAX) {
        this.showToastSafe(`最多选 ${HOME_TAB_MAX} 个`);
        this.tabToggleEpoch = this.tabToggleEpoch + 1;
        return;
      }
      next = current.slice();
      next.push(key);
    } else {
      if (current.length <= HOME_TAB_MIN) {
        this.showToastSafe(`至少保留 ${HOME_TAB_MIN} 个标签`);
        this.tabToggleEpoch = this.tabToggleEpoch + 1;
        return;
      }
      for (let i = 0; i < current.length; i++) {
        if (current[i] !== key) {
          next.push(current[i]);
        }
      }
    }
    await this.persistTabs(next);
  }

  private onHomeTabToggle(key: string, wantOn: boolean): void {
    if (wantOn && key === HOME_TAB_BEAUTY) {
      // Toggle 已视觉打开：先回滚，确认后再真正写入
      this.tabToggleEpoch = this.tabToggleEpoch + 1;
      try {
        AlertDialog.show({
          title: '开启「女装」板块？',
          message: '该板块含大量成人向内容，仅限成年人使用。未成年人请勿开启。确认后将加入底部导航。',
          autoCancel: true,
          alignment: DialogAlignment.Center,
          primaryButton: {
            value: '取消',
            action: () => {
              // epoch 已回滚 Toggle
            }
          },
          secondaryButton: {
            value: '确认开启',
            fontColor: $r('app.color.accent'),
            action: () => {
              this.applyHomeTabToggle(HOME_TAB_BEAUTY, true);
            }
          }
        });
      } catch (_e) {
        // 对话框不可用时不开启
      }
      return;
    }
    this.applyHomeTabToggle(key, wantOn);
  }

  private async onReorder(from: number, to: number): Promise<void> {
    const next = moveHomeTab(this.enabledKeys(), from, to);
    await this.persistTabs(next);
  }

  @Builder
  AccountSection() {
    Column({ space: 0 }) {
      ForEach([this.accountToggleEpoch], (_ep: number) => {
        Row() {
          Column() {
            Text('启用账号功能')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.primary_text'))
            Text('默认关闭。开启前需确认 jandan.net/app 授权客户端提示；关闭将立即清除本机会话并隐藏账号入口。')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.accountEnabled })
            .selectedColor($r('app.color.accent'))
            .onChange((isOn: boolean) => {
              this.onAccountToggleChange(isOn);
            })
        }
        .width('100%')
        .padding(16)
      }, (ep: number) => `account-switch-${ep}-${this.accountEnabled}`)

      if (this.accountEnabled) {
        Divider().color($r('app.color.divider'))

        if (this.accountStatus === 'logged_in' && this.accountUserId > 0) {
          Column({ space: 0 }) {
            Row() {
              Column() {
                Text(this.accountNickname.length > 0 ? this.accountNickname : `煎蛋用户 #${this.accountUserId}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.primary_text'))
                Text(`已通过官方会话验证（UID: ${this.accountUserId}）`)
                  .fontSize(12)
                  .fontColor($r('app.color.secondary_text'))
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('刷新状态')
                .fontSize(13)
                .fontColor($r('app.color.accent'))
                .padding({ left: 8, top: 6, bottom: 6 })
                .onClick(() => {
                  AccountSession.verifySession().catch(() => {});
                })
            }
            .width('100%')
            .padding(16)

            Divider().color($r('app.color.divider'))

            Row() {
              Text('我的收藏')
                .fontSize(15)
                .fontColor($r('app.color.primary_text'))
                .layoutWeight(1)
              Text('查看 ›')
                .fontSize(13)
                .fontColor($r('app.color.secondary_text'))
            }
            .width('100%')
            .padding(16)
            .onClick(() => {
              router.pushUrl({ url: 'pages/account/AccountFavoritesPage' });
            })

            Divider().color($r('app.color.divider'))

            Row() {
              Text('退出登录')
                .fontSize(15)
                .fontColor($r('app.color.accent'))
                .layoutWeight(1)
              Text('清除本机会话')
                .fontSize(12)
                .fontColor($r('app.color.secondary_text'))
            }
            .width('100%')
            .padding(16)
            .onClick(() => {
              this.confirmLogout();
            })
          }
          .width('100%')
        } else {
          Column({ space: 0 }) {
            Row() {
              Column() {
                Text('登录煎蛋（官方网页）')
                  .fontSize(15)
                  .fontColor($r('app.color.accent'))
                if (this.accountStatus === 'checking') {
                  Text('正在通过受保护接口核对登录状态…')
                    .fontSize(12)
                    .fontColor($r('app.color.secondary_text'))
                    .margin({ top: 2 })
                } else if (this.accountStatus === 'error' && this.accountErrorMsg.length > 0) {
                  Text(this.accountErrorMsg)
                    .fontSize(12)
                    .fontColor($r('app.color.accent'))
                    .margin({ top: 2 })
                } else {
                  Text('当前未登录，点击前往 https://jandan.net/member/login')
                    .fontSize(12)
                    .fontColor($r('app.color.secondary_text'))
                    .margin({ top: 2 })
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('前往 ›')
                .fontSize(13)
                .fontColor($r('app.color.secondary_text'))
            }
            .width('100%')
            .padding(16)
            .onClick(() => {
              router.pushUrl({ url: 'pages/account/AccountLoginPage' });
            })

            if (this.accountStatus === 'error') {
              Divider().color($r('app.color.divider'))
              Row() {
                Text('重试校验登录状态')
                  .fontSize(13)
                  .fontColor($r('app.color.accent'))
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .onClick(() => {
                AccountSession.verifySession().catch(() => {});
              })
            }
          }
          .width('100%')
        }
      }

      Divider().color($r('app.color.divider'))

      Column({ space: 6 }) {
        Row() {
          Text(`账号请求脱敏摘要（共 ${this.parsedAccountLogs().length} 条）`)
            .fontSize(12)
            .fontColor($r('app.color.secondary_text'))
            .layoutWeight(1)
          Text(this.showAccountLogs ? '收起' : '展开')
            .fontSize(12)
            .fontColor($r('app.color.accent'))
        }
        .width('100%')
        .onClick(() => {
          this.showAccountLogs = !this.showAccountLogs;
        })

        if (this.showAccountLogs) {
          if (this.parsedAccountLogs().length === 0) {
            Text('暂无账号网络请求（0 次）')
              .fontSize(11)
              .fontColor($r('app.color.secondary_text'))
              .width('100%')
          } else {
            ForEach(this.parsedAccountLogs(), (line: string, idx: number) => {
              Text(line)
                .fontSize(11)
                .fontColor($r('app.color.secondary_text'))
                .width('100%')
            }, (line: string, idx: number) => `acct-log-${idx}-${line}`)
          }
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor($r('app.color.accent'))
          .onClick(() => router.back())
        Blank()
        Text('设置')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
        Blank()
        Text('  ')
          .fontSize(16)
      }
      .width('100%')
      .height(56 + this.topInsetVp)
      .padding({ left: 16, right: 16, top: this.topInsetVp })
      .backgroundColor($r('app.color.card_background'))

      Scroll() {
        Column({ space: 0 }) {
          this.AccountSection()

          Divider().color($r('app.color.divider'))

          Row() {
            Column() {
              Text('显示 NSFW 内容')
                .fontSize(15)
                .fontColor($r('app.color.primary_text'))
              Text('关闭时，女装等 NSFW 列表图片将模糊遮罩。默认关闭。')
                .fontSize(12)
                .fontColor($r('app.color.secondary_text'))
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.nsfwEnabled })
              .selectedColor($r('app.color.accent'))
              .onChange((isOn: boolean) => {
                this.onNsfwChange(isOn);
              })
          }
          .width('100%')
          .padding(16)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('首页底部标签')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.primary_text'))
            Text(`勾选显示在底部毛玻璃导航上的板块（${HOME_TAB_MIN}–${HOME_TAB_MAX} 个）。「女装」开启前会确认成人内容提示。下方「底栏顺序」可用 ↑↓ 调整。恰好 1 个时隐藏底栏。默认：热榜、无聊图、新鲜事、段子。`)
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 8 })
          .alignItems(HorizontalAlign.Start)

          ForEach(allSelectableHomeTabs(), (meta: HomeTabMeta) => {
            Column() {
              Divider().color($r('app.color.divider'))
              Row() {
                Column() {
                  Text(meta.title)
                    .fontSize(15)
                    .fontColor($r('app.color.primary_text'))
                  if (meta.key === HOME_TAB_BEAUTY) {
                    Text('成人向 · 开启前需确认')
                      .fontSize(11)
                      .fontColor($r('app.color.secondary_text'))
                      .margin({ top: 2 })
                  }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Toggle({ type: ToggleType.Switch, isOn: this.isTabOn(meta.key) })
                  .selectedColor($r('app.color.accent'))
                  .onChange((isOn: boolean) => {
                    this.onHomeTabToggle(meta.key, isOn);
                  })
              }
              .width('100%')
              .padding(16)
            }
          }, (meta: HomeTabMeta) => `home-tab-${meta.key}-${this.tabToggleEpoch}-${this.homeTabsJson}`)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('底栏顺序')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.primary_text'))
            Text('用 ↑↓ 调整底部导航从左到右的顺序。')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 8 })
          .alignItems(HorizontalAlign.Start)

          ForEach(this.enabledKeys(), (key: string, index: number) => {
            Column() {
              Divider().color($r('app.color.divider'))
              Row({ space: 8 }) {
                Text(homeTabTitle(key))
                  .fontSize(15)
                  .fontColor($r('app.color.primary_text'))
                  .layoutWeight(1)
                Text('↑')
                  .fontSize(16)
                  .fontColor(index === 0 ? $r('app.color.divider') : $r('app.color.accent'))
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .onClick(() => {
                    if (index > 0) {
                      this.onReorder(index, index - 1);
                    }
                  })
                Text('↓')
                  .fontSize(16)
                  .fontColor(index >= this.enabledKeys().length - 1 ? $r('app.color.divider') : $r('app.color.accent'))
                  .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                  .onClick(() => {
                    if (index < this.enabledKeys().length - 1) {
                      this.onReorder(index, index + 1);
                    }
                  })
              }
              .width('100%')
              .padding(16)
            }
          }, (key: string, index: number) => `order-${key}-${index}-${this.homeTabsJson}`)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('CDN 线路')
              .fontSize(15)
              .fontColor($r('app.color.primary_text'))
            Text('使用接口返回的绝对图床 URL（img.wangmoyu.com），无需切换')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)

          Divider().color($r('app.color.divider'))

          Column() {
            Text('关于')
              .fontSize(15)
              .fontColor($r('app.color.primary_text'))
            if (this.appVersionName.length > 0) {
              Text(`版本 ${this.appVersionName}`)
                .fontSize(13)
                .fontColor($r('app.color.primary_text'))
                .margin({ top: 6 })
            }
            Text('煎蛋 HarmonyOS NEXT 客户端\n顶栏设置 · 毛玻璃底栏 · 左右滑动切 Tab · 热榜筛选粘性条 · OO/XX 投票 · 账号收藏 · NSFW\n数据来自 api.jandan.net / jandan.net / WP REST\n请勿使用已失效的 oxwlxoj 接口')
              .fontSize(12)
              .fontColor($r('app.color.secondary_text'))
              .margin({ top: 4 })
              .lineHeight(18)
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .margin({ top: 12, bottom: 24 })
        .backgroundColor($r('app.color.card_background'))
        .borderRadius(8)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
