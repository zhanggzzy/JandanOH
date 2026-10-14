# 煎蛋 JandanOH — HarmonyOS NEXT (ArkTS) 客户端

原生 **HarmonyOS NEXT / API 12+** 煎蛋客户端（Stage 模型，ArkTS + ArkUI）。

> 调研依据见 [`docs/research.md`](docs/research.md)。**禁止使用已失效的 `oxwlxojflwblxbsapi` 接口。**

## 功能范围

| Tab / 入口 | 数据源 | 说明 |
|------------|--------|------|
| **底部导航（可配置，≤4）** | — | 毛玻璃底栏；默认 **无聊图 / 新鲜事 / 更多**；设置可加段子/树洞/随手拍/问答 |
| 新鲜事 | `jandan.net/?rest_route=/wp/v2/posts` | 列表 + Web/纯文本详情 |
| 无聊图 | `api.jandan.net/api/v1/comment/list/26402` | `start_id` 游标分页 |
| 段子 / 树洞 | `…/55592` / `…/102312` | 可选进底栏，或仍从「更多」相关入口 |
| **更多 → 热榜** | `api.jandan.net/api/v1/top/{4hr\|pic3days\|pic7days}` | 类型切换 |
| **更多 → 随手拍** | `…/comment/list/21183` | 原 ooxx；也可设为底栏标签 |
| **更多 → 问答** | `…/88399` | 可选板块 / 底栏 |
| **更多 → 女装** | `…/108629` | **默认隐藏**，设置中开启；不进主栏 |

另含：吐槽详情、图片全屏查看、**OO/XX 真实投票**（乐观 UI + 本地防重复）、设置页 NSFW / 女装开关（Preferences 持久化）。

### OO/XX 投票

- `POST https://i.jandan.net/api/comment/vote`
- Body：`{ "comment_id", "like_type": "pos"|"neg", "data_type": "comment"|"tucao" }`
- 成功响应常见：`{ "error": 0, "msg": "sucess", "comment_id": … }`（注意 API 拼写 **sucess**；以 `error===0` 为准）
- 已投票 id 写入 Preferences（`voted_ids`），避免重复点击；列表与吐槽详情共用 `VoteBar`

### NSFW / 女装

- **默认全部关闭**
- 设置中开启「显示女装」后，在「更多」出现女装入口
- 「显示 NSFW」关闭时，女装列表图片模糊遮罩 + 提示条
- 设置页含简短合规提示文案

## 在 DevEco Studio 中打开与验证

1. 安装 [DevEco Studio](https://developer.huawei.com/consumer/cn/deveco-studio/)（HarmonyOS NEXT / API 12+）。
2. **File → Open**，选择本仓库根目录 `JandanOH/`。
3. 等待 hvigor / ohpm 同步；配置自动签名。
4. 连接真机或模拟器，Run `entry`。

### 建议自测清单

1. **底部导航**：默认无聊图 / 新鲜事 / 更多；点齿轮进设置改标签（≤4）；无顶部标题行/顶部分类条；底栏贴屏幕底无白条；下拉刷新与上拉分页正常。
2. **投票**：在无聊图卡片点 OO 或 XX → 计数立刻 +1；再次点击提示「已投过票」；杀进程重进后仍不可再投（Preferences）。
3. **热榜**：更多 → 热榜 → 切换「4小时 / 3日图 / 7日图」能刷新列表。
4. **随手拍 / 问答**：更多 → 对应入口进入列表与吐槽详情。
5. **女装**：默认「更多」中无女装；设置打开「显示女装」后出现；NSFW 关时图片模糊，打开 NSFW 后取消遮罩。
6. 网络需可访问 `api.jandan.net` / `i.jandan.net` / `jandan.net`。

本地无法在本仓库直接 `hvigorw assembleHap`（需完整 HarmonyOS SDK）。请在 DevEco 内构建。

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
4. GIF / 超长图内存优化、离线缓存未做。
5. 服务端投票去重策略不透明；以本地 Preferences 为准。

## 致谢

- 现网 API 与板块 ID：`docs/research.md`
- 开源对照：huangyuan-xuan/JanDan_Harmony、DIYgod/RSSHub jandan 路由等（仅参考）

## License

MIT（客户端脚手架；煎蛋内容版权归原站点与作者）
