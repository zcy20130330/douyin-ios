# 青岚聊天 QinglanChat（iOS 原生客户端）

对接 212 服务器上 Cloudpeak Edge Client API 的原生 iOS 客户端。界面全部使用 SwiftUI 原生控件（`NavigationStack`、`TabView`、`List`、`.searchable`、`PhotosPicker`、`AVCaptureSession` 扫码等），部署目标 iOS 17.0，可用当前最新 Xcode（Xcode 16 / iOS 18+ SDK，以及后续 Xcode 版本）直接构建。

> 关于「iOS 27.3 SDK」：当前 Apple 公开的 Xcode 工具链没有这个版本号，工程按“最新可用 Xcode + 最新 iOS SDK”配置，部署目标设为 iOS 17.0，保证新老系统都能装；用更新版 Xcode 打开即可自动用新 SDK 编。

## 功能

- **主页 · 消息**：左上角是自己的头像和昵称/在线状态（点头像打开设置）；右上角 `+` 点击旋转展开「建群 / 加好友 / 扫一扫」；中间是私聊和群聊会话列表，**按最新消息时间倒序**排列，显示最新消息预览、发送者和时间，支持下拉刷新、长按会话消息撤回（仅自己发的）。
- **联系人**：列出所有好友（头像、备注/昵称、QQ 号），顶部 `.searchable` 可按昵称、备注或 QQ 号筛选；右上角齿轮进入设置。
- **搜索**：一个搜索框同时搜 **聊天记录 / 好友 / 群聊**，结果分三组展示；点任意结果进入对应会话。
- **聊天页**：消息气泡（文字与 `image` 图片消息）、加载更早消息、下拉刷新、输入框发送文本、`PhotosPicker` 选图上传（`POST /media` 后以 `cpmedia:<id>` 段发送）、长按自己消息撤回（`POST /messages/delete`）。
- **实时同步**：在线时 `wss://<host>/edge/v1/client/ws?key=<edgeKey>&since_seq=<N>` 长连接；断线自动指数退避重连，重连时带上 `since_seq` 让服务端补推离线消息；若积压超过单次上限收到 `sync_required` 会自动用 REST `GET /messages?since_seq=` 分页补齐。
- **建群 / 加好友 / 扫一扫**：QQ 机器人接口不允许第三方直接建群或发起好友申请，所以「建群」给出说明并跳转 QQ；「加好友」输入 QQ 号后跳 QQ 资料卡或复制号码；「扫一扫」用系统相机扫码，识别群二维码/好友二维码/链接并跳转 QQ 或浏览器。
- **设置**：修改 API 基础地址、边缘 Access Key、自签证书开关，测试连接，保存后自动重连并重新拉取数据。

## 默认连接配置

| 项 | 默认值 |
| --- | --- |
| API 基础地址 | `https://36.213.18.212:38443`（客户端自动拼 `/edge/v1/client`） |
| 边缘 Access Key | 不内置，首次使用在设置页手动填写（存 `UserDefaults`；值见 212 的 `/etc/nginx/cloudpeak-relay.key`） |
| 允许自签证书 | 开启（服务器当前为自签 ECDSA P-384 证书） |

后端接口：`/me`、`/groups`、`/friends`、`/messages`、`/messages/send`、`/messages/delete`、`/media`、`/media/{id}`、`/ws`。WebSocket 文本帧：`hello`、`message`（补推时带 `replay:true`）、`sync_required`、`pong`。

## 目录结构

```
QinglanChat.xcodeproj/            Xcode 工程（含共享 Scheme）
QinglanChat/
  QinglanChatApp.swift            入口
  RootView.swift                  底部 Tab：消息 / 联系人 / 搜索
  MessagesView.swift              主页（头像+昵称、展开操作、会话列表）
  ContactsView.swift              联系人
  SearchView.swift                搜索
  ChatView.swift / MessageBubble.swift  聊天页与消息气泡
  Sheets.swift                    设置 / 建群 / 加好友弹窗
  QRScanner.swift                 扫一扫
  APIClient.swift / ChatSocket.swift / AppState.swift / Models.swift
  Theme.swift / Components.swift / Helpers.swift / Config.swift
  Info.plist / Assets.xcassets
build_unsign_ipa.sh               本地一键构建未签名 IPA（需 macOS）
.github/workflows/ios.yml         GitHub Actions 自动构建并上传未签名 IPA
```

## 构建

### 方式 A：GitHub Actions（无需 Mac）

把本目录推到 GitHub 仓库，Actions 里运行 **Build unsigned IPA**（或 push 自动触发），在 Artifact 里下载 `QinglanChat-unsigned-ipa` → 解压得到 `QinglanChat-unsigned.ipa`。

### 方式 B：Mac 本地

```bash
chmod +x build_unsign_ipa.sh
./build_unsign_ipa.sh
# 产物：build/QinglanChat-unsigned.ipa
```

或用 Xcode 打开 `QinglanChat.xcodeproj`，选真机/Any iOS Device，`Product → Archive` 后自行导出（需要登录 Apple ID 配置签名）。

## 安装未签名 IPA

未签名 IPA 需要用自签工具安装：AltStore / SideStore、Sideloadly（Windows/macOS 都可）、TrollStore（仅限支持的系统版本）、或爱思助手等。用 Apple ID 自签通常 7 天需重签。

## 注意

- 服务器 `38443` 使用自签证书，所以客户端默认开启 `allowSelfSigned` 并在 `Info.plist` 打开 `NSAllowsArbitraryLoads`；如以后换成受信任的正式证书，可在设置里关掉自签开关。
- 仓库为公开仓库，因此**不内置**边缘 Access Key；首次打开后在「设置」里填入 212 的 `/etc/nginx/cloudpeak-relay.key` 即可。泄露后可在 212 后台 `/admin` 轮换边缘 Key。
- 模拟器截图模式：给 App 传启动参数 `-QLPreview messages|contacts|search|chat-group|chat-friend|chat-menu|profile|transfer-file|group-manage|friend-manage` 可直接进入对应页面；加 `-QLPreviewDemo YES` 使用内置演示数据（不访问网络），CI 截图即使用此模式。
- 构建脚本输出的是**未签名** IPA；要直接安装到未越狱设备，仍需用 AltStore/Sideloadly 等重签。
