import router from '@ohos.router';
import { bundleManager, common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { AuthSession, STORAGE_AUTH_LOGGED_IN, STORAGE_AUTH_NICKNAME } from '../../services/AuthSession';
import { ACCOUNT_ENABLE_NOTICE_MESSAGE, ACCOUNT_ENABLE_NOTICE_TITLE } from '../../services/AccountGate';
import { AuthGuard } from '../../utils/AuthGuard';
import {
  AppPreferences,
  STORAGE_ACCOUNT_ENABLED,
  STORAGE_HOME_TABS,
  STORAGE_NSFW_ENABLED,
  STORAGE_STATUS_BAR_PX
} from '../../services/AppPreferences';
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
 * 设置：NSFW / 首页底部标签（勾选 + ↑↓ 排序；女装并入标签勾选，开启前确认）
 */
@Entry
@Component
struct SettingsPage {
  @StorageLink(STORAGE_ACCOUNT_ENABLED) accountEnabled: boolean = false;
  @State private accountToggleEpoch: number = 0;
  @State private accountReady: boolean = false;
  @State private accountChanging: boolean = false;
  @StorageProp(STORAGE_AUTH_LOGGED_IN) loggedIn: boolean = false;
  @StorageProp(STORAGE_AUTH_NICKNAME) nickname: string = '';
  @State private signingOut: boolean = false;
  @StorageLink(STORAGE_NSFW_ENABLED) nsfwEnabled: boolean = false;
  @StorageLink(STORAGE_HOME_TABS) homeTabsJson: string = '[]';
  @StorageLink(STORAGE_STATUS_BAR_PX) statusBarPx: number = 0;
  /** 拒绝超限 / 取消确认时强制重建 Toggle */
  @State private tabToggleEpoch: number = 0;
  @State private topInsetVp: number = 0;
  /** 来自 bundle 的 versionName（AppScope/app.json5） */
  @State private appVersionName: string = '';

  aboutToAppear(): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    AppPreferences.ensureInit(ctx).then(() => {
      this.accountReady = true;
    }).catch(() => {
      promptAction.showToast({ message: '无法读取账号功能设置' });
    });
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
        try {
          promptAction.showToast({ message: `最多选 ${HOME_TAB_MAX} 个`, duration: 2000 });
        } catch (_e) {
          // ignore
        }
        this.tabToggleEpoch = this.tabToggleEpoch + 1;
        return;
      }
      next = current.slice();
      next.push(key);
    } else {
      if (current.length <= HOME_TAB_MIN) {
        try {
          promptAction.showToast({ message: `至少保留 ${HOME_TAB_MIN} 个标签`, duration: 2000 });
        } catch (_e) {
          // ignore
        }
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

  private onAccountToggle(enabled: boolean): void {
    if (enabled === this.accountEnabled || !this.accountReady || this.accountChanging || this.signingOut) {
      return;
    }
    this.accountToggleEpoch++;
    if (enabled) {
      AlertDialog.show({
        title: ACCOUNT_ENABLE_NOTICE_TITLE,
        message: ACCOUNT_ENABLE_NOTICE_MESSAGE,
        primaryButton: { value: '取消', action: () => {} },
        secondaryButton: { value: '确认开启', action: () => this.changeAccountEnabled(true, false) }
      });
    } else if (AuthSession.isLoggedIn()) {
      AlertDialog.show({
        title: '关闭账号功能？',
        message: '关闭账号功能将退出当前账号并清除本地登录凭证。',
        primaryButton: { value: '取消', action: () => {} },
        secondaryButton: { value: '退出并关闭', action: () => this.changeAccountEnabled(false, true) }
      });
    } else {
      this.changeAccountEnabled(false, false);
    }
  }

  private async changeAccountEnabled(enabled: boolean, signOut: boolean): Promise<void> {
    if (this.accountChanging || this.signingOut || enabled === AppPreferences.isAccountEnabled()) {
      return;
    }
    this.accountChanging = true;
    try {
      if (signOut) {
        await AuthSession.logout();
      } else {
        await AuthSession.prepareFreshOnEnable(getContext(this) as common.UIAbilityContext);
      }
      await AppPreferences.setAccountEnabled(enabled);
    } catch (_e) {
      promptAction.showToast({ message: enabled ? '开启失败，请重试' : '关闭失败，请重试' });
    } finally {
      this.accountChanging = false;
    }
  }

  private confirmLogout(): void {
    AlertDialog.show({
      title: '退出登录？',
      message: '退出后需要重新登录才能投票或管理收藏。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '退出登录', action: () => this.logout() }
    });
  }

  private async logout(): Promise<void> {
    if (this.signingOut || this.accountChanging || !this.accountEnabled) {
      return;
    }
    this.signingOut = true;
    try {
      await AuthSession.logout();
      promptAction.showToast({ message: '已退出登录' });
    } catch (e) {
      promptAction.showToast({ message: (e as Error).message || '退出清理失败' });
    } finally {
      this.signingOut = false;
    }
  }

  @Builder
  AccountSettings() {
    Column({ space: 10 }) {
      ForEach([this.accountToggleEpoch], (_epoch: number) => {
        Row() {
          Text('账号功能')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.primary_text'))
            .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.accountEnabled })
            .selectedColor($r('app.color.accent'))
            .enabled(this.accountReady && !this.accountChanging && !this.signingOut)
            .onChange((enabled: boolean) => this.onAccountToggle(enabled))
        }
        .width('100%')
      }, (epoch: number) => String(epoch))

      if (this.accountEnabled) {
        if (this.loggedIn) {
          Text(this.nickname || '煎蛋账号')
            .fontSize(14)
            .fontColor($r('app.color.secondary_text'))
          Button('我的收藏', { type: ButtonType.Normal })
            .enabled(!this.signingOut && !this.accountChanging)
            .onClick(() => {
              router.pushUrl({ url: 'pages/account/FavoritesPage' }).catch(() => {
                promptAction.showToast({ message: '无法打开收藏页，请重试' });
              });
            })
          Button(this.signingOut ? '正在退出…' : '退出登录', { type: ButtonType.Normal })
            .enabled(!this.signingOut && !this.accountChanging)
            .onClick(() => this.confirmLogout())
        } else {
          Button('登录煎蛋账号', { type: ButtonType.Normal })
            .enabled(!this.signingOut && !this.accountChanging)
            .onClick(() => AuthGuard.openLogin())
        }
      }
    }
    .width('100%')
    .padding(16)
    .alignItems(HorizontalAlign.Start)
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
          this.AccountSettings()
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
            Text('煎蛋 HarmonyOS NEXT 客户端\n顶栏设置 · 毛玻璃底栏 · 左右滑动切 Tab · 热榜筛选粘性条 · OO/XX 投票 · NSFW\n数据来自 api.jandan.net / i.jandan.net / WP REST\n请勿使用已失效的 oxwlxoj 接口')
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
