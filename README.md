# DouyinSwiper（豆刷）— iOS 端抖音刷视频客户端

原生 SwiftUI 客户端，对接局域网内的抖音 API 包装服务（`http://192.168.1.54:8788`，见服务端仓库/部署说明），实现上下滑动刷视频、取评论、发评论、点赞、收藏。

## 功能

- 竖屏全屏推荐流，上下分页滑动（`/api/feed`）
- AVPlayer 播放无水印直链，循环播放，点击暂停/继续，双击点赞（带动画）
- 右侧操作栏：点赞、评论、收藏、分享（复制链接）
- 评论面板：加载评论列表、输入发送评论（`/api/video/{id}/comments`、`/api/video/{id}/comment`）
- 搜索：关键词搜索视频，结果直接作为视频流浏览（`/api/search`）
- 设置：服务器地址、API Key、测试连接（`/health`），存入 UserDefaults
- 抖音私信（顶栏气泡按钮）：会话列表、聊天记录（文本/表情/分享卡片）、发文本消息、6 秒轮询新消息，走 `/api/chat/*`（服务端无头浏览器，单次约 8–15 秒）
- 已放开 ATS（`NSAllowsArbitraryLoads`），可直接访问局域网 HTTP

## 工程结构

```
project.yml                 # XcodeGen 工程描述
DouyinSwiper/
  DouyinSwiperApp.swift     # 入口
  Models.swift              # 视频/评论/响应模型
  APIClient.swift           # 网络层（X-API-Key）
  FeedStore.swift           # 状态管理（推荐流、搜索、点赞/收藏）
  ContentView.swift         # 根视图 + 垂直分页视频流
  VideoCardView.swift       # 视频卡片 + 播放 + 操作栏 + 评论面板
  PlayerView.swift          # AVPlayerLayer 包装
  CommentSheet.swift        # 评论列表/发送
  SearchSheet.swift         # 搜索
  SettingsSheet.swift       # 设置
  ChatView.swift            # 私信：会话列表 + 聊天详情 + 发消息
  Info.plist
  Assets.xcassets/          # App 图标
.github/workflows/build-ipa.yml  # macOS runner 构建未签名 IPA
```

## 构建

### 本地（需要 macOS + Xcode 15+）

```bash
brew install xcodegen
xcodegen generate
open DouyinSwiper.xcodeproj   # 选个人 Team 直接运行到手机
```

### CI 产物

推送到 `main` 或手动触发 `Build unsigned IPA` workflow，在 Actions 里下载 `DouyinSwiper-unsigned-ipa` 产物，即可得到 `DouyinSwiper-unsigned.ipa`。

未签名 IPA 不能直接装，需要用 **Sideloadly / AltStore / Feather / TrollStore(如支持)** 这类工具用你自己的 Apple ID 重签后安装（免费账号 7 天，付费开发者 1 年）。

## 首次使用

1. 确保 `192.168.1.54:8788` 服务在线，且已通过 `http://192.168.1.54:8788/login?key=<API_KEY>` 扫码登录抖音。
2. 手机和 54 在同一个局域网（192.168.1.0/24）。
3. 打开 App，首次会自动弹出设置页：确认 API 地址、填入 API Key（服务器 `/home/zcy/douyin-api/api_key.txt`），点「保存并加载推荐视频」。

## 说明

- 服务端 `/api/feed` 优先走抖音推荐接口，拿不到时自动回落到热词搜索拼接；大部分数据接口依赖服务端已登录的 Cookie。
- 点赞/收藏/收藏在服务端走无头浏览器点击，单次约 10–20 秒，App 中已做乐观更新，失败会 toast 并回滚。
- 仅供个人学习与自用，请勿公开分发或用于批量刷量。