# Changelog

## 0.4.5 (2026-10-16)

- **ImageViewer 终点自然宽高比**：打开最终矩形用列表 Image `onComplete` 的 natW/natH，不再用裁切后的 thumb 控件宽高比；起点仍为屏幕 thumb bounds
- hero 可用全图 URL（优先 `fullUrls[index]`）；无全图时回退 thumb URL
- 保留 0.4.3/0.4.4 不透明黑底 scrim 与无侧滑 pageTransition

## 0.4.4 (2026-10-16)

- **ImageViewer 秒开**：打开动画终点锁定缩略图宽高比，不等待全图 decode；hero 优先用列表 thumb URL
- 全图尺寸到达后仅在比例与 thumb 接近（相对差 ≤3%）且仍显示 hero 时平滑校正，否则不改终点以免跳变
- 保留 0.4.3 不透明黑底 scrim 与无侧滑 pageTransition

## 0.4.3 (2026-10-16)

- **ImageViewer 无侧滑转场**：源页（Index / FeedDetail / FeedSection / HotList）与查看器均 `pageTransition` duration 0，去掉残留抽屉式侧滑/淡入淡出
- **不透明黑底 scrim**：打开时在静止原页上淡入黑幕并与 hero 矩形缩放同步；关闭时黑幕淡出露出原页；无缩略图几何时亦走淡入/淡出
- 保留 0.4.2 无跳帧矩形插值与 chrome

## 0.4.2 (2026-10-16)

- **无跳帧缩放转场**：hero 从缩略图全局矩形插值到最终展示矩形（普通图 contain 居中；长图 h/w≥2 宽铺满顶对齐），结束帧即最终构图，再无缝交给 ZoomableImage；关闭反向缩回 thumb
- 去掉 center-scale 全屏 Cover + sharedTransition 末尾跳变；`ImageLayoutUtil.computeFinalRect`；自然尺寸优先，加载中用 thumb 宽高比并可平滑校正
- 保留 0.4.1 chrome：无关闭钮；页码仅多图、状态栏下右上常显

## 0.4.1 (2026-10-16)

- **ImageViewer chrome**：去掉关闭按钮；页码仅多图时显示，固定在状态栏下方右上角常显（无需点按显隐）；单图不显示页码
- **缩放转场**：去掉默认 router 右侧抽屉侧滑（`pageTransition` duration 0）；缩略图 `sharedTransition` Exchange + 记录 thumb 窗口几何；进入时 fullscreen overlay 从缩略图 bounds 放大，关闭时缩回原位置（best-effort；无几何时直出）
- `ImageViewerNav` 统一打开入口；`FeedThumbImage` 采集 `globalPosition` 后打开

## 0.4.0 (2026-10-15)

- **设置 · 关于**：展示应用版本号（`bundleManager.getBundleInfoForSelfSync` → `versionName`，与 AppScope `app.json5` 一致）
- **自定义 ImageViewer**：重写 `ImageViewerPage` + `ZoomableImage`（不依赖 `@ohos/photoview`）
- 手势：捏合 1–5×（绕中心）；双击 1↔2.5×（长图：宽铺满 ↔ 顶对齐细节）；放大/长图平移 + 边缘阻尼；scale≈1 下滑关闭（阈值 120vp，跟随+淡出）；单击切换顶栏；横向翻页（放大时先平移，过边缘再翻页）
- 长图：高/宽 ≥2，宽度铺满、顶对齐、纵向浏览
- 多图：`Swiper` + `cachedCount≥1`；翻页复位缩放；顶栏关闭 + index/total；沉浸黑底；状态栏浅色图标；安全区避让
- 预取当前±1 解码缓存（`ImageViewerCache`）；加载中 / 失败重试；空 urls 自动返回
- **不做（0.4.0）**：保存到相册、共享元素转场（0.4.1 起提供缩放转场）


## 0.3.2 (2026-10-15)

- **底栏白条根因**：ArkUI `List`/`WaterFlow` 的 `.padding({ bottom })` 会整体上移视口，在悬浮胶囊上方画出固定实心托盘；改为 `.contentEndOffset(contentBottomPadVp)` 做滚动末留白，内容可滚到胶囊下方透视
- Index：外层底栏 Row 显式透明；内容 Column `expandSafeArea(BOTTOM)`；Stack 背景透明
- **女装并入首页标签**：去掉设置里单独「显示女装」开关；在「首页底部标签」勾选女装，开启前弹出成人内容确认框；`show_beauty` 与底栏是否含 beauty 同步

## 0.3.1 (2026-10-15)

- **状态栏避让**：沉浸式全屏下用 `TYPE_SYSTEM` 顶栏 inset（顶栏/设置页标题行从状态栏下方开始）
- **悬浮底栏透底**：去掉根 Column 实心底部 padding 托盘；列表/瀑布流用滚动 `bottom` padding 让位；胶囊半透明 `#66FFFFFF` + `backgroundBlurStyle` + `clip`，左右区域可透视内容

## 0.3.0 (2026-10-15)

- **设置入口**：齿轮移至顶栏右上角；底栏不再含「设置 / 更多」
- **底栏仅已选板块**：默认 **热榜 → 无聊图 → 新鲜事 → 段子**；设置勾选 1–5 个；「底栏顺序」↑↓ 调整从左到右排列
- **单 Tab**：恰好 1 个已选时整栏隐藏；2–5 个为悬浮毛玻璃胶囊（等宽项、左右边距、最大宽度上限）
- **热榜进主栏**：时间维度（4小时 / 3日图 / 7日图）为顶栏下粘性筛选条，不随列表滚动
- **左右滑动**：相邻底栏 Tab 可水平滑动切换（Swiper，`cachedCount=1`）
- **预取**：启动 / 回前台预取当前 Tab 约一屏（~12 条 + 缩略图预热）；切入 Tab 时预取左右邻页；有缓存不重复拉
- 「更多」页收缩为说明 + 可选女装入口；女装仍不进底栏，设置内开启后可打开

## 0.2.0 (2026-10-14)

- **毛玻璃底部导航**：移除顶部「煎蛋 / 设置」行与顶部 Tabs 标签条；改为 HarmonyOS NEXT 风格底部栏
- 模糊实现：`backgroundBlurStyle(BlurStyle.COMPONENT_THICK)` + 半透明白底（未用 HdsTabs：动态标签/懒加载/齿轮入口更清晰）
- **可配置首页标签**（Settings「首页底部标签」）：`news` / `pic` / `duan` / `treehole` / `ooxx` / `qa` / `more`；最多 4 个；Preferences JSON 持久化
- **默认启用**：无聊图 → 新鲜事 → 更多（`pic`, `news`, `more`）；女装仍仅在「更多」+ showBeauty
- 仅挂载当前 Tab 内容（lazy）；底栏右侧齿轮进设置
- **底部白条修复**：`setWindowLayoutFullScreen(true)` + 透明系统栏；根布局 `expandSafeArea(BOTTOM)`，指示条高度内缩内容 padding
- **悬浮毛玻璃底栏**：左右 ~18vp、底边安全区上沿再 ~14vp；圆角胶囊 ~30；不再贴边 expandSafeArea；软阴影；列表 padding 让出悬浮高度

## 0.1.0 (2026-10-14)

- 新鲜事 / 无聊图 / 段子 / 树洞 / 更多（热榜、随手拍、问答等）
- OO/XX 投票、吐槽入口、NSFW/女装设置
- 折叠屏 / 宽屏：≥600vp 双列、≥840vp 三列 WaterFlow；窄屏单列 List
- 大图：双击缩放、捏合、缩放后拖动；顶栏空闲淡出；顶部下滑关闭
- 长图：列表/瀑布流 Cover 限高 +「长图」角标；详情「查看长图」；查看器纵向滑动
- 卡片宽度边距改到 List padding；`deviceTypes` 含 phone / tablet / 2in1
