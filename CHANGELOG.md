# Changelog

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
