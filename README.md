# 煎蛋 JandanOH — HarmonyOS NEXT (ArkTS) 客户端

原生 **HarmonyOS NEXT / API 12+** 煎蛋客户端（Stage 模型，ArkTS + ArkUI）。

> 调研依据见 [`docs/research.md`](docs/research.md)。**禁止使用已失效的 `oxwlxojflwblxbsapi` 接口。**

## 功能范围

| Tab / 入口 | 数据源 | 说明 |
|------------|--------|------|
| **底部导航（可配置，1–5）** | — | 毛玻璃悬浮胶囊；默认 **热榜 / 无聊图 / 新鲜事 / 段子**；设置勾选+↑↓排序；1 个时隐藏底栏；顶栏右上角齿轮进设置 |
| 热榜 | `api.jandan.net/api/v1/top/{4hr\|pic3days\|pic7days}` | 主栏 Tab；粘性时间筛选条 |
| 新鲜事 | `jandan.net/?rest_route=/wp/v2/posts` | 列表 + Web/纯文本详情 |
| 无聊图 | `api.jandan.net/api/v1/comment/list/26402` | `start_id` 游标分页 |
| 段子 / 树洞 / 随手拍 / 问答 | 对应 post_id | 均可在设置加入底栏 |
| **女装** | `…/108629` | **默认不在底栏**；设置「首页底部标签」勾选（开启前成人内容确认） |

另含：吐槽详情、**自定义大图查看器**（捏合/双击/长图/下滑关闭/多图 Swiper、原页上黑底 scrim + 无跳帧矩形缩放、无侧滑、无 photoview）、**OO/XX 真实投票**（乐观 UI + 本地防重复）、设置页 NSFW / 女装（Preferences 持久化）。

### OO/XX 投票

- `POST https://i.jandan.net/api/comment/vote`
- Body：`{ "comment_id", "like_type": "pos"|"neg", "data_type": "comment"|"tucao" }`
- 成功响应常见：`{ "error": 0, "msg": "sucess", "comment_id": … }`（注意 API 拼写 **sucess**；以 `error===0` 为准）
- 已投票 id 写入 Preferences（`voted_ids`），避免重复点击；列表与吐槽详情共用 `VoteBar`

### NSFW / 女装

- **默认全部关闭**
- 女装并入「首页底部标签」勾选；开启前弹出成人内容确认；确认后加入毛玻璃底栏
- 「显示 NSFW」关闭时，女装列表图片模糊遮罩 + 提示条

## 在 DevEco Studio 中打开与验证

1. 安装 [DevEco Studio](https://developer.huawei.com/consumer/cn/deveco-studio/)（HarmonyOS NEXT / API 12+）。
2. **File → Open**，选择本仓库根目录 `JandanOH/`。
3. 等待 hvigor / ohpm 同步；配置自动签名。
4. 连接真机或模拟器，Run `entry`。

### 建议自测清单

1. **底部导航**：默认热榜 / 无聊图 / 新鲜事 / 段子；顶栏右上角齿轮进设置（勾选 1–5 + ↑↓排序）；仅 1 个 Tab 时底栏隐藏；左右滑动切 Tab；下拉刷新与上拉分页正常。
2. **投票**：在无聊图卡片点 OO 或 XX → 计数立刻 +1；再次点击提示「已投过票」；杀进程重进后仍不可再投（Preferences）。
3. **热榜**：主栏热榜 → 顶栏下粘性「4小时 / 3日图 / 7日图」切换能刷新列表。
4. **随手拍 / 问答**：设置加入底栏后可进列表与吐槽详情。
5. **女装**：默认不在底栏；设置勾选「女装」→ 确认成人内容后加入底栏；NSFW 关时图片模糊，打开 NSFW 后取消遮罩。
6. **大图查看器**：点缩略图 → 原页上淡入黑底 + 从原位置放大到自然宽高比最终构图（列表 onComplete natW/natH，无侧滑）；捏合/双击缩放；多图左右滑（右上角页码常显）；关闭时缩回并淡出黑底露原页；长图顶对齐可纵滑。
7. 网络需可访问 `api.jandan.net` / `i.jandan.net` / `jandan.net`。

可用 HarmonyOS Command Line Tools `hvigorw assembleHap` 打 debug HAP；亦可用 DevEco Studio 打开本仓库构建。

### 权限

`entry/src/main/module.json5` 已声明 `ohos.permission.INTERNET`。全程 HTTPS。

## 工程结构

```text
JandanOH/
├── AppScope/app.json5
├── docs/research.md
├── entry/src/main/ets/
│   ├── entryability/EntryAbility.ets   # Preferences 初始化
│   ├── pages/
│   │   ├── Index.ets                   # 5 Tab
│   │   ├── more/MorePage.ets / HotListPage.ets
│   │   ├── feed/… / FeedSectionPage.ets
│   │   ├── news/… / settings/SettingsPage.ets
│   ├── components/VoteBar.ets          # 可投票
│   ├── services/
│   │   ├── JandanApi.ets               # list / tucao / top / vote
│   │   ├── AppPreferences.ets / VoteStore.ets
│   │   └── HttpClient.ets              # GET + POST JSON
│   └── constants/Endpoints.ets
└── README.md
```

## API 说明（现网）

请求头：`User-Agent`（浏览器 UA）+ `Referer: https://i.jandan.net/`。

| 用途 | 方法 | URL |
|------|------|-----|
| 社区列表 | GET | `https://api.jandan.net/api/v1/comment/list/{post_id}?start_id=` |
| 吐槽 | GET | `https://api.jandan.net/api/v1/tucao/list/{comment_id}` |
| 热榜 | GET | `https://api.jandan.net/api/v1/top/{4hr\|pic3days\|pic7days}` |
| OO/XX | POST | `https://i.jandan.net/api/comment/vote` |
| 新鲜事 | GET | `https://jandan.net/?rest_route=/wp/v2/posts&per_page=&page=` |

- 列表 / 热榜 / 吐槽 **无需登录**。
- 投票：无 Cookie 时接口也可能返回 `error:0`；客户端仍须本地记票防重复。
- 图片使用返回的绝对 URL；`content` 中 `#img#` 按 `images[]` 顺序替换。

**已验证（2026-10-14）：** 无聊图 / 段子 / 树洞 / 吐槽 / 新鲜事 / 热榜 HTTP 200；投票接口 OPTIONS 允许 POST，响应形如 `{error:0,msg:"sucess"}`（勿用真实帖子刷票）。

## 已知缺口

1. 应用图标为占位 PNG，上架前请替换。
2. 发帖、登录、收藏未实现。
3. 新鲜事详情优先 `Web` + `loadData`；可切「纯文本」。
4. GIF / 超长图内存优化仍有限；大图查看器已做 current±1 解码缓存（0.4.x），完整离线盘缓存未做。
5. 大图暂无「保存到相册」（0.4.5 终点自然宽高比矩形插值转场）。
5. 服务端投票去重策略不透明；以本地 Preferences 为准。

## 致谢

- 现网 API 与板块 ID：`docs/research.md`
- 开源对照：huangyuan-xuan/JanDan_Harmony、DIYgod/RSSHub jandan 路由等（仅参考）

## License

MIT（客户端脚手架；煎蛋内容版权归原站点与作者）
