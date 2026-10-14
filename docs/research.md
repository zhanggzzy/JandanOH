# 煎蛋 HarmonyOS NEXT (ArkTS) 客户端调研报告

> 调研日期：2026-10-14（Asia/Shanghai）  
> 目标：为原生 ArkTS/ArkUI 客户端提供可落地的网络层 + 列表页脚手架信息。

---

## 1. 结论速览

| 事项 | 结论 |
|------|------|
| 老 API `oxwlxojflwblxbsapi` | **已失效**（返回「呃，哪里出错了...」HTML） |
| 推荐主接口 | `https://api.jandan.net/api/v1/...`（列表/吐槽/热榜，无需登录） |
| 官网同源接口 | `https://i.jandan.net/api/...`（翻页列表、OO/XX、发帖等） |
| 新鲜事 | 老 JSON 已死；用 **WordPress REST**：`/?rest_route=/wp/v2/posts` |
| 鉴权 | **读列表不需要 Cookie**；投票/发帖/收藏走站点 API，登录态靠 Cookie |
| 原「妹子图」 | 站点已改为 **女装**（`beauty` / post_id `108629`）；`ooxx` 现为 **随手拍** |

开源参考里，**huangyuan-xuan/JanDan_Harmony** 已切到 `api.jandan.net`，比 ZhaoKaiQiang / BeanWei / 老 Flutter 更接近现状。旧仓库的 URL 只能当历史字段参考。

---

## 2. 开源仓库对照

| 仓库 | 技术 | API 代际 | 对本项目价值 |
|------|------|----------|--------------|
| ZhaoKaiQiang/JianDan | Android Java | 老 `oxwlxojflwblxbsapi` | 字段名、OO/XX 语义、模块划分 |
| ZhaoKaiQiang/JianDanRxJava | RxJava | 同上 | 同左 |
| BeanWei/jiandan-flutter | Flutter | 老 API | `lib/api/Api.dart` 端点清单（已过时） |
| huangyuan-xuan/JanDan_flutter | Flutter 混编 | 老 API | Bean 字段 |
| **huangyuan-xuan/JanDan_Harmony** | 旧 Harmony Java | **`api.jandan.net` v1** | **分类 post_id、图片结构最有用** |
| Assassinss/Jandan-Kotlin | Kotlin | 老 API + `/tucao/{id}` | 吐槽模型参考 |
| DIYgod/RSSHub `lib/routes/jandan` | TS | 现网 `i.jandan.net/api` | 热榜/板块解析策略 |
| lonycc/jandan-cli | CLI | 混合 | 发帖/Cookie 说明（偏写操作） |

---

## 3. 板块与 Category / Post ID（现网实测）

从各板块页 `PAGE = { id: N }` 提取，并用 `api.jandan.net` 验证：

| 中文 | 路径 slug | post_id | 说明 |
|------|-----------|---------|------|
| 无聊图 | `pic` | **26402** | 主图流 |
| 随手拍 | `ooxx` | **21183** | 旧「妹子图」API 名，现内容为随手拍 |
| 女装 | `beauty` | **108629** | 替代旧妹子图；NSFW 风险高 |
| 树洞 | `treehole` | **102312** | 纯文本为主 |
| 段子 | `duan` | **55592** | 文本+偶发图/GIF |
| 问答 | `qa` | **88399** | |
| 周边 | `zhoubian` | **80713** | |
| 鱼塘 | `bbs` / forum | forum_id **112928** | ` /api/forum/posts/112928` |
| 热榜 | `top` | — | `/api/v1/top/{4hr\|pic3days\|pic7days}` |

动态获取方式（防 ID 变更）：抓 `https://i.jandan.net/{slug}` 中 `PAGE = { id: N }`。

---

## 4. English technical endpoint table

### 4.1 Base URLs

| Base | Role | Auth for GET lists |
|------|------|--------------------|
| `https://api.jandan.net` | Mobile-friendly JSON v1 | None |
| `https://i.jandan.net` | Official site API (same origin as web) | None for lists; Cookie for member features |
| `https://jandan.net` | WP REST for 新鲜事 (`?rest_route=...`) | None |

### 4.2 Comment-section lists (无聊图 / 段子 / 树洞 / …)

| Feature | Method | URL | Query | Notes |
|---------|--------|-----|-------|-------|
| List (cursor, **recommended**) | GET | `https://api.jandan.net/api/v1/comment/list/{post_id}` | `start_id` optional | Omit `start_id` → newest ~30. Pass **last item’s `id`** as `start_id` for next page (exclusive cursor). |
| List (page-based) | GET | `https://i.jandan.net/api/comment/post/{post_id}` | `order=desc`, `page`, optional `cdn_line` | Newest ≈ `page=total_pages` or `page=0` (alias). `page=1` is near oldest. Page size ~16–20. |
| Hot / 热榜 | GET | `https://api.jandan.net/api/v1/top/{type}` | — | `type`: `4hr`, `pic3days`, `pic7days` |
| Tucao / 吐槽 | GET | `https://api.jandan.net/api/v1/tucao/list/{comment_id}` | — | `{ code, msg, data: { hot: [], list: [] } }` |
| Vote OO/XX | POST | `https://i.jandan.net/api/comment/vote` | JSON body | `{ "comment_id": number, "like_type": "pos"\|"neg", "data_type": "comment"\|"tucao" }` → `{ "error": 0, "msg": "sucess", "comment_id": ... }` (typo `sucess` in API) |
| Create comment | POST | `https://i.jandan.net/api/comment/create_new` | JSON | `{ comment_post_id, author, email, content, anonymous }` |
| Create tucao | POST | `https://i.jandan.net/api/tucao/create` | form | `{ content, comment_id, comment_post_ID }` |
| Reaction emoji | POST | `https://i.jandan.net/api/comment/reaction` | JSON | `{ comment_id, reaction }` |

**Legacy (DO NOT USE):**

| Dead endpoint | Was |
|---------------|-----|
| `/?oxwlxojflwblxbsapi=jandan.get_pic_comments&page=` | 无聊图 |
| `/?oxwlxojflwblxbsapi=jandan.get_ooxx_comments&page=` | 旧妹子图 |
| `/?oxwlxojflwblxbsapi=jandan.get_duan_comments&page=` | 段子 |
| `/?oxwlxojflwblxbsapi=get_recent_posts&...` | 新鲜事 |
| `/?oxwlxojflwblxbsapi=get_post&id=` | 详情 |
| `/index.php?acv_ajax=true&option={0\|1}&ID=` | 旧 OO/XX |

### 4.3 Fresh news 新鲜事 (WordPress REST)

| Feature | Method | URL | Notes |
|---------|--------|-----|-------|
| List | GET | `https://jandan.net/?rest_route=/wp/v2/posts&per_page=10&page=1` | Optional `_fields=id,date,link,title,excerpt,content,author,featured_media` |
| Detail | GET | `https://jandan.net/?rest_route=/wp/v2/posts/{id}` | `content.rendered` is HTML |
| HTML page | GET | `https://jandan.net/p/{id}/` | WebView fallback |

`/wp-json/wp/v2/posts` 直链可能被拦（403）；`?rest_route=` 实测可用。  
旧 `get_recent_posts` / `/feed/` 现网不可用。

### 4.4 Response shapes

#### A) `api.jandan.net` list item（推荐建模）

```json
{
  "code": 0,
  "msg": "success",
  "data": [
    {
      "id": 6226326,
      "post_id": 26402,
      "author": "大铁锈",
      "author_type": 1,
      "date": "2026-10-14T12:20:40+08:00",
      "date_unix": 0,
      "post_title": "无聊图",
      "content": "#img#\n正文…",
      "user_id": 0,
      "vote_positive": 4,
      "vote_negative": 1,
      "images": [
        {
          "url": "https://img.wangmoyu.com/mw600/{hash}.jpg",
          "full_url": "https://img.wangmoyu.com/large/{hash}.jpg",
          "host": "img.wangmoyu.com",
          "thumb_size": "mw1024",
          "ext": "jpg",
          "file_name": "{hash}"
        }
      ],
      "sub_comment_count": 1,
      "ip_location": "",
      "avatar_ref": "",
      "avatar_type": 0,
      "primary_badge_id": 0
    }
  ]
}
```

`content` 里 `#img#` 为插图占位；按 `images` 顺序替换。`sub_comment_count` 可能缺省。

#### B) `i.jandan.net/api/comment/post/...` page list

```json
{
  "code": 0,
  "msg": "success",
  "data": {
    "total": 0,
    "total_pages": 7838,
    "current_page": 7838,
    "list": [
      {
        "id": 6226326,
        "post_id": 26402,
        "author": "…",
        "date_gmt": "2026-10-14T12:20:40+08:00",
        "content": "<img src=\"https://img.wangmoyu.com/mw1024/...\" />",
        "vote_positive": 4,
        "vote_negative": 2,
        "sub_comment_count": 0,
        "images": null,
        "reactions": [],
        "ip_location": "杭州",
        "avatar_ref": "/static/avatar/100.png"
      }
    ]
  }
}
```

注意：此接口 `content` 常已是 HTML；`images` 可能为 `null`。

#### C) Tucao

```json
{
  "code": 0,
  "msg": "success",
  "data": {
    "hot": [],
    "list": [
      {
        "id": 14481753,
        "post_id": 26402,
        "author": "Isuka",
        "content": "…",
        "vote_positive": 0,
        "vote_negative": 0,
        "date": "2026-10-14T04:23:07+08:00",
        "images": []
      }
    ]
  }
}
```

#### D) WP posts list item（新鲜事）

```json
{
  "id": 124049,
  "date": "2026-10-14T11:51:03",
  "link": "https://jandan.net/p/124049",
  "title": { "rendered": "标题" },
  "excerpt": { "rendered": "<p>摘要</p>\n" },
  "content": { "rendered": "<blockquote>…</blockquote><p><img src=\"https://img.wangmoyu.com/mw1024/…\">…" },
  "author": 1,
  "featured_media": 124049
}
```

缩略图可从 `content.rendered` / `excerpt` 内第一张 `img` 解析；`featured_media` 与文章 id 同号时 media 端点不一定可用。

### 4.5 Image CDN patterns

| Pattern | Use |
|---------|-----|
| `https://img.wangmoyu.com/mw600/{file}` | 列表缩略 |
| `https://img.wangmoyu.com/mw1024/{file}` | 中图 |
| `https://img.wangmoyu.com/large/{file}` | 原图 / GIF |
| `https://tvax*.sinaimg.cn/mw600|large/...` | 旧新浪图床仍出现 |
| 历史：`*.moyu.im` → 可尝试换成 `*.sinaimg.cn`（RSSHub 做法） |

官网支持 `cdn_line=default|dafeng|qiniu`（qiniu 会员）。MVP 用返回的绝对 URL 即可，不必自拼 CDN。

详情页：`https://i.jandan.net/t/{comment_id}` 或 `https://jandan.net/t/{comment_id}`。

---

## 5. Auth / Cookie

- **读列表、热榜、吐槽列表、WP 新鲜事：无需登录。**
- OO/XX：`POST /api/comment/vote`，无 Cookie 时也可能返回 `error:0`（防刷策略不明，应用内需本地记录已投，避免重复）。
- 发帖 / 吐槽 / 收藏 / 举报：需要昵称邮箱或登录 Cookie（`egg_login_nickname` 等，见站点 JS）；**MVP 可不做写操作**。
- 建议请求头：`User-Agent`、`Referer: https://i.jandan.net/`；全程 **HTTPS**。

---

## 6. 功能清单：MVP vs 后续

### MVP（建议）

1. Tab：新鲜事 / 无聊图 / 段子 / 树洞（4 个足够）
2. 下拉刷新 + `start_id` 上拉分页
3. 卡片：作者、时间、正文、`#img#`→图、OO/XX 计数（只读可先不做投票）
4. 图片：缩略 → 全屏查看（支持 GIF；长图注意内存）
5. 新鲜事：列表 + WebView/富文本详情（`content.rendered`）
6. 吐槽：详情页拉 `tucao/list`
7. 暗色主题、基础错误/空态、网络权限与 HTTPS
8. **女装默认不进主 Tab**（或默认隐藏 + 设置开关）

### Later

- OO/XX 真实投票、本地防重复
- 随手拍 / 问答 / 周边 / 热榜 / 鱼塘
- 发帖、发吐槽、举报、收藏、登录
- CDN 线路切换、会员徽章 UI
- 离线缓存、浏览历史
- 图片保存到相册、分享

---

## 7. 推荐 MVP 范围（HarmonyOS NEXT）

**一句话：** 用 `api.jandan.net` 做社区流 + WP REST 做新鲜事，只读为主，ArkTS 分层清晰，先跑通 4 Tab。

- 网络：`@ohos.net.http` 封装 `HttpClient` + `JandanApi`
- 分页：社区流统一 `start_id` cursor
- 图片：`Image` / `PhotoView` 类组件；GIF 用支持动图的能力
- 新鲜事详情：优先 `RichText`/`Web` 渲染 HTML
- 合规：应用市场对 NSFW 敏感 → 女装/无审核图流后置或加遮罩

---

## 8. 坑点（Pitfalls）

1. **API 代际断裂**：照抄 2015–2019 开源项目会全部 404/HTML 错误页。
2. **「妹子图」语义变化**：`get_ooxx_comments` 时代的妹子图 ≠ 现网 `ooxx`（随手拍）；女装是 `108629`。
3. **双列表协议并存**：v1 `images[]` + `#img#` vs 官网 HTML `content`；建议 MVP **只消费 v1**，字段统一。
4. **分页语义反直觉**：官网 `page` 越大越新；`page=0` 特判最新。Cursor `start_id` 更稳。
5. **NSFW / 合规**：无聊图、女装含不适内容；需设置开关、模糊、年龄提示。
6. **Rate limit**：未见公开配额；避免并发刷页；投票可能有服务端去重。
7. **HTTPS / ATS**：一律 https；图床域名加入网络明文例外仅当确有 http（现网已 https）。
8. **GIF / 超长图**：老客户端重点坑；ArkTS 注意解码内存与列表复用。
9. **Referer / UA**：偶发 CDN 或 WAF，带浏览器 UA + 站点 Referer 更稳。
10. **WP REST 路径**：用 `?rest_route=`，不要依赖 `/wp-json/`。
11. **旧 Harmony 工程**（JanDan_Harmony）是 Java Ability，不可直接用于 NEXT ArkTS，只借 API。

---

## 9. 推荐 ArkTS 工程结构（DevEco Studio / HarmonyOS NEXT）

```text
JandanOH/
├── AppScope/
│   └── app.json5
├── entry/
│   ├── src/main/
│   │   ├── module.json5          # 网络权限 internet
│   │   ├── ets/
│   │   │   ├── entryability/
│   │   │   │   └── EntryAbility.ets
│   │   │   ├── pages/
│   │   │   │   ├── Index.ets              # Tabs 容器
│   │   │   │   ├── news/
│   │   │   │   │   ├── NewsListPage.ets
│   │   │   │   │   └── NewsDetailPage.ets
│   │   │   │   ├── feed/
│   │   │   │   │   ├── FeedListPage.ets   # 无聊图/段子/树洞复用
│   │   │   │   │   ├── FeedDetailPage.ets # 吐槽
│   │   │   │   │   └── ImageViewerPage.ets
│   │   │   │   └── settings/
│   │   │   │       └── SettingsPage.ets   # NSFW 开关、CDN（预留）
│   │   │   ├── components/
│   │   │   │   ├── FeedCard.ets
│   │   │   │   ├── NewsCard.ets
│   │   │   │   ├── VoteBar.ets            # 只读计数 → 后接投票
│   │   │   │   ├── EmptyView.ets
│   │   │   │   └── LoadingView.ets
│   │   │   ├── models/
│   │   │   │   ├── CommentItem.ets        # v1 list item
│   │   │   │   ├── CommentImage.ets
│   │   │   │   ├── TucaoItem.ets
│   │   │   │   ├── NewsPost.ets           # WP post
│   │   │   │   └── ApiResponse.ets        # {code,msg,data}
│   │   │   ├── services/
│   │   │   │   ├── HttpClient.ets
│   │   │   │   ├── JandanApi.ets          # endpoints
│   │   │   │   ├── NewsApi.ets
│   │   │   │   └── CategoryIds.ets        # 26402… + 可选远程解析
│   │   │   ├── viewmodels/
│   │   │   │   ├── FeedViewModel.ets
│   │   │   │   └── NewsViewModel.ets
│   │   │   ├── utils/
│   │   │   │   ├── ContentParser.ets      # #img# → 分段
│   │   │   │   ├── DateUtil.ets
│   │   │   │   └── HtmlUtil.ets
│   │   │   └── constants/
│   │   │       └── Endpoints.ets
│   │   └── resources/
│   └── hvigorfile.ts
└── README.md
```

### `Endpoints.ets` 建议常量

```ts
export const API_V1 = 'https://api.jandan.net/api/v1';
export const SITE_API = 'https://i.jandan.net/api';
export const WP_BASE = 'https://jandan.net/?rest_route=/wp/v2';

export const Category = {
  PIC: 26402,
  OOXX: 21183,
  BEAUTY: 108629,
  TREEHOLE: 102312,
  DUAN: 55592,
  QA: 88399,
  ZHOUBIAN: 80713,
} as const;
```

### 网络层伪代码

```ts
// GET `${API_V1}/comment/list/${categoryId}` + optional start_id
// GET `${API_V1}/tucao/list/${commentId}`
// GET `${API_V1}/top/4hr`
// GET `${WP_BASE}/posts&per_page=10&page=${page}`
```

`module.json5` 声明 `ohos.permission.INTERNET`；若保存图片再加相册权限。

---

## 10. Scaffold 优先级（落地顺序）

1. `HttpClient` + `CommentItem` 模型 + 无聊图列表（`26402`）  
2. 复用 Feed → 段子 `55592`、树洞 `102312`  
3. 图片查看器 + `#img#` 解析  
4. 吐槽详情  
5. 新鲜事 WP 列表 + 详情  
6. （可选）OO/XX POST、热榜、设置里的 NSFW 开关  

按此顺序**无需猜测端点**即可开工。

---

## 11. 参考链接

- https://github.com/huangyuan-xuan/JanDan_Harmony（旧鸿蒙 + 新 API 提示）  
- https://github.com/ZhaoKaiQiang/JianDan（经典，API 已废）  
- https://github.com/DIYgod/RSSHub/tree/master/lib/routes/jandan  
- 现网：`https://api.jandan.net/api/v1/comment/list/26402`  
- 现网：`https://jandan.net/?rest_route=/wp/v2/posts&per_page=5`  

