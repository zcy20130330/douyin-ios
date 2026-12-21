# 青岚 QQ · Android 原生客户端

青岚聊天（QQ）的 Android 原生客户端，使用 **Kotlin + Jetpack Compose + Material 3** 编写，界面优先使用 Android 原生控件，目标 **Android 16（API 36）**，最低支持 Android 8.0（API 26）。

## 已实现功能

- 固定连接 `212` 网关（`https://36.213.18.212:38443`），自签证书直连
- 消息 / 联系人 / 搜索 三个底部导航页
- 会话列表、好友列表、本地搜索（联系人、群聊、已加载聊天记录）
- 群聊与私聊：文字消息、图片发送（系统相册选择器）、QQ 经典小黄脸表情面板、`@` 成员候选
- 实时同步：WebSocket（自动重连 + 指数退避 + `sync_required` 补拉 + 心跳）
- 缓存优先：SharedPreferences 缓存账号、会话与消息；仅首次无缓存时显示居中“正在载入”
- 失败处理：仅断网显示网络不可用提示，其余失败静默重试
- 消息渲染：文本、QQ 表情（`e{em}@2x.gif`）、图片、贴图表情、个人名片/群名片、QQ JSON 卡片（看点/相册/群公告）、机器人 Markdown 卡片
- 回复引用、长按消息菜单（复制 / 回复 / 转发 / 撤回 / 删除，使用原生 `ModalBottomSheet`）
- 转发到其他会话
- 打开会话初始位置贴底（`reverseLayout`），新消息仅在原本靠近底部时自动贴底
- 全屏图片预览
- 好友信息与发送个人名片到指定会话
- 群/私聊聊天信息面板、下拉刷新、手动刷新缓存

## 构建

环境要求：

- JDK 17 或 21
- Android SDK：`platforms/android-36`、`build-tools/35.0.0`（或更新）
- Gradle 8.13（仓库已包含 wrapper，首次运行会下载发行包）

```bash
./gradlew assembleDebug
```

Windows：

```bat
gradlew.bat assembleDebug
```

生成的 APK 位于 `app/build/outputs/apk/debug/app-debug.apk`。

> 注意：AGP 默认拒绝非 ASCII 工程路径，`gradle.properties` 已设置 `android.overridePathCheck=true`。如果本机仍遇到路径相关错误，可将工程放到纯英文路径后构建。

## 工程结构

```
app/src/main/java/com/qinglan/chat/
├── MainActivity.kt
├── QinglanApp.kt                 # Coil ImageLoader（复用自签证书 OkHttp）
├── data/
│   ├── AppConfig.kt              # 网关地址与 Access Key
│   ├── HttpClient.kt             # OkHttp + 自签证书信任 + 请求头
│   ├── Models.kt                 # 账号/群/好友/消息/卡片模型与解析
│   ├── QQFaceCatalog.kt          # 299 个 QQ 经典表情目录
│   ├── ApiClient.kt              # REST 接口封装与重试
│   └── ChatViewModel.kt          # 状态、缓存、WebSocket、发送/转发/撤回
└── ui/
    ├── QinglanRoot.kt            # 底部导航与页面切换
    ├── MessagesScreen.kt         # 消息列表
    ├── ContactsScreen.kt         # 联系人、好友信息、发送名片
    ├── SearchScreen.kt           # 搜索
    ├── ChatScreen.kt             # 聊天页、输入栏、表情面板、长按菜单、转发
    ├── MessageContent.kt         # 气泡、QQ 表情、图片、各类卡片渲染
    ├── Components.kt             # 头像、时间格式化、加载动画等
    └── theme/Theme.kt            # Material 3 紫色主题
```

## 说明

- 应用显示名沿用 iOS 版本的 `QQ`。
- 服务器地址与 Access Key 与 iOS 版本保持一致，见 `data/AppConfig.kt`。
- 当前版本聚焦核心聊天体验；申请审批、群管理、扫一扫、Astrabot 设置等二级功能尚未移植。