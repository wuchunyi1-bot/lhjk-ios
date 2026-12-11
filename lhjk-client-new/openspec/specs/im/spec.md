# Instant Messaging (IM)

## Purpose

提供即时通讯能力，作为健康管理服务的沟通枢纽。健管师/医生与客户在聊天中完成服务触达、健康数据推送和咨询回复。参考 funde-im `prototype/src/` 全部 Vue 组件及 `conversations.json` / `messages.json` mock 数据模型。

> **Reference**: funde-im `prototype/src/components/ConvoList.vue`、`ConvoItem.vue`、`MessageList.vue`、`MessageBubble.vue`、`Composer.vue`、`docs/v0.1/`

> **消息类型全表 / Model↔Cell↔样式**：见同目录 [`message-types.md`](./message-types.md)。  
> **消息卡片（生产协议 vs iOS）**：见 [`message-cards.md`](./message-cards.md)。  
> 权威协议来自 funde-im（`AD:SysNotify` / `AD:Vip` / `AD:ServiceComment` / `AD:CheckUserMsg` + `urlKey`）。  
> 下文 Data Model 中的 `metric-card` / `ServiceCard` 等仍描述 **funde-client 原型**，与生产协议卡片不是同一套。

---

## Data Model

> 参考 funde-client `prototype/src/mock/conversations.json` 完整数据模型

### Conversation (会话)

| Field | Type | 说明 |
|-------|------|------|
| `id` | String | 会话唯一 ID，如 `conv-001`、`conv-ai-xd`、`conv-team` |
| `role` | Enum | 角色类型：`ai` / `team` / `manager` / `doctor` / `nutrition` / `service` / `case` / `psychology` |
| `roleLabel` | String | 角色标签文案，如"健管师 · 专属"、"主任医师 · 内科" |
| `name` | String | 会话对象显示名称 |
| `title` | String | 会话标题/职称，如"健康管理专家" |
| `avatar` | String | 头像文字（取姓名首字） |
| `status` | String | 在线状态文案，如"在线"、"今日可咨询"、"AI 在线" |
| `serviceScope` | String | 服务范围描述，如"慢病逆转 · 日常随访" |
| `lastMessage` | String | 最近一条消息的文本摘要 |
| `lastTime` | String | 最近消息时间（友好格式：今天 HH:mm / 昨天 / 周几） |
| `unread` | Int | 未读消息数 |
| `important` | Bool | 是否重要会话，决定左侧高亮竖条 |
| `groupStatus` | Int? | 群组业务状态，来自 `GET /v1/session/getGroup` 的 `status`；非群聊或尚未拉取为 nil |
| `isMessagingReadOnly` | Bool | 派生：已拿到 `groupStatus` 且值为 **0 或 2** 时用户不可发送，仅可查看历史 |

`GroupVO.status` 约定（聊天发送权限）：

| 值 | 含义 | 用户能否发送 |
|----|------|----------------|
| `0` | 已过期 | 不可以；列表文案「已过期」；底栏「您的服务已过期，可前往商城重新购买健康管理服务！」可点进商城 |
| `1` | 进行中 | **可以**发送（展示输入栏、在线人数等） |
| `2` | 已结束 | 不可以；列表文案「会话已结束」；底栏文案与 `0` 相同，可点进商城 |
| 其它已返回值 | 可聊 | **可以**发送；列表文案同进行中（在线人数） |
| 字段缺失 | 尚未判定 | 不锁发送；`groupStatus` 保持 `nil` |

单聊 / 系统通知会话没有 `getGroup` 记录，`groupStatus` 保持 `nil`，不受此规则锁定。

群聊且本地 `groupStatus == nil`（深链、仅融云 fallback）：进入聊天页先不展示输入栏，等 `refreshGroupMetadata()` 用 `getGroup` 补齐后再按上表决定。

### GET `/v1/session/getGroupMembers`（获取群成员）

Apifox：`IM/群组会话` · `operationId: getGroupMembers`。分享站文档暂无。Query 以 OAS 为准；**响应 `data` 以现网为准**（数组，不是 OAS 的 `GroupMembersVO` 对象）。鉴权：Bearer `access_token`。

**Query**

| 参数 | in | 类型 | 必填 | 说明 |
|------|----|------|------|------|
| `groupId` | query | string | **是** | 第三方/融云群 Id，与会话 `Conversation.id` / `GroupVO.groupId` 相同 |
| `targetUserId` | query | int64 | 否 | 指定成员用户 Id；**拉全量列表时不得传**（传了则按单人过滤） |

**Header**

| 参数 | 必填 | 说明 |
|------|------|------|
| `payload` | 否 | Apifox 环境占位 `{{payload}}`。与 `getGroup` 相同，**iOS 不传**（Bearer 由 `APIManager` 拦截器注入） |

**响应（以现网为准）** 标准包装 `{ code, data, msg, total, success, failed }`。

> OAS 将 `data` 标为 `GroupMembersVO` 对象（内含 `list`）。**现网实际 `data` 为成员数组**，iOS MUST 按 `APIResponse<[ImSessionDetails]>` 解码。不得按 OAS 对象解码。

现网成员元素常见字段：

| Field | Type | 说明 |
|-------|------|------|
| `userId` | String | 用户 Id（雪花字符串） |
| `userName` | String | 显示名。其他成员展示此字段 |
| `nickname` | String | 昵称。当前用户（自己）优先展示；空则回退 `userName`。兼容 `nickName` |
| `imageUrl` | String | 头像 URL（现网字段名） |
| `roleName` | String | 角色文案，如「营养师」「医院管理员」「我」「机器人」 |
| `summary` | String | 成员简介。空则不展示 |

OAS `ImSessionDetails` 其它字段（`identity` / `userImg` 等）若下发则解码，缺失为 nil。头像优先 `imageUrl`，否则 `userImg`。

#### ImSessionDetails（现网 `data[]`）

| Field | Type | 说明 |
|-------|------|------|
| `userId` | String? | 用户 id（现网为字符串） |
| `userName` | String? | 用户名字 |
| `nickname` | String? | 昵称。自己展示此字段，空则回退 `userName` |
| `imageUrl` | String? | 现网头像 URL |
| `roleName` | String? | 角色名称（列表优先展示） |
| `summary` | String? | 简介。职位下方展示，空则不展示 |
| `userImg` | String? | OAS 头像字段，现网通常不下发 |
| `identity` | Int? | OAS：`1` 健康管理师负责人 / `2` 医生 / `3` 用户 / `4` 队员 |
| `id` / `sessionId` / `groupId` / `mute` / `createTime` / `createId` / `modifyTime` / `modifyId` / `repeatMark` / `departmentName` / `doctorType` / `healthId` | 可选 | OAS 扩展字段，现网可缺省 |

### Message / ChatMessage (消息)

| Field | Type | 说明 |
|-------|------|------|
| `id` | String | 消息唯一 ID |
| `type` | Enum | `text` / `system` / `metric-card` / `report-card` / `diet-card` / `appointment-card` / `case-card` / `plan-card` / `meal-analysis` / `ai-weekly-report` |
| `role` | Enum | 发送方：`user`（用户） / `staff`（健管团队） |
| `senderName` | String? | 消息里的发送者显示名。本端新发出的消息写入当时的昵称，没有昵称再用姓名；已发出的消息不回写 |
| `senderRole` | String? | 发送者角色（群消息中区分多人） |
| `avatar` | String? | 发送者头像文字 |
| `text` | String | 文本内容（type=text 或 system 时使用） |
| `time` | String | 消息时间（友好格式：刚刚 / HH:mm / 今天 HH:mm） |
| `card` | ServiceCard? | 结构化卡片数据（type 为 *-card 时使用） |

### ServiceCard (结构化服务卡片)

| Field | Type | 说明 |
|-------|------|------|
| `title` | String | 卡片标题（如"血压趋势提醒"） |
| `icon` | String | SF Symbol 图标名 |
| `accent` | String | 主题色 hex（由角色 roleTone 决定） |
| `summary` | String | 卡片摘要描述 |
| `rows` | [CardRow] | 键值对数据行 |
| `footnote` | String? | 底部建议/备注文本 |
| `action` | String? | 行动按钮文案（存在时渲染按钮） |

### CardRow

| Field | Type | 说明 |
|-------|------|------|
| `label` | String | 指标名称（如"收缩压"） |
| `value` | String | 指标值（如"138 mmHg"） |
| `status` | String? | 状态文字（如"偏高"、"需关注"），有值时显示 status badge |

### MealAnalysis (餐食分析，type=meal-analysis)

| Field | Type | 说明 |
|-------|------|------|
| `label` | String | 餐食标签（如"昨日 晚餐"） |
| `annotations` | [MealAnnotation] | 食材标注列表 |
| `comment` | String | 营养师点评文案 |
| `from` | String | 点评人署名 |

| MealAnnotation | Type | 说明 |
|-------|------|------|
| `text` | String | 食材名（如"红烧肉"） |
| `tag` | Enum | 分类：`danger`（红） / `success`（绿） / `warning`（黄） |
| `tip` | String | 标注提示（如"饱和脂肪较高"） |

### AIWeeklyReport (AI 周报，type=ai-weekly-report)

| Field | Type | 说明 |
|-------|------|------|
| `weekNo` | Int | 周次编号 |
| `scoreBefore` | Int | 上周评分 |
| `scoreAfter` | Int | 本周评分 |
| `highlights` | [AIHighlight] | 本周亮点（icon + text） |
| `medal` | AIMedal? | 勋章（有则渲染，无则隐藏） |
| `nextGoal` | String | 下周目标文案 |

| AIHighlight | Type | 说明 |
|-------|------|------|
| `icon` | String | SF Symbol 图标名 |
| `text` | String | 亮点描述 |

| AIMedal | Type | 说明 |
|-------|------|------|
| `icon` | String | 勋章图标 |
| `name` | String | 勋章名称 |

### Notification (系统通知)

对齐 funde-client `conversations.json` `notifications[]` 与 `docs/v0.1/pages/messages/notifications.md`。

| Field | Type | 说明 |
|-------|------|------|
| `id` | String | 通知唯一 ID（融云消息 id / messageUId） |
| `conversationId` | String | 所属单聊 targetId（仅用于已读，不用于点击进会话） |
| `icon` | String | SF Symbol 图标名 |
| `iconBg` | String | 图标背景色 hex |
| `iconColor` | String | 图标前景色 hex |
| `title` | String | 通知标题（加粗展示） |
| `tag` | String | 分类标签（预约提醒 / 保单 / 设备 / 报告 / 订单消息 / 退款售后） |
| `body` | String | 通知正文摘要 |
| `time` | String | 发送时间（友好格式） |
| `unread` | Bool | 是否未读 |
| `route` | String? | 点击跳转目标（来自消息 `body`） |

### 角色主色调 (roleTone)

| role | 主色 | 说明 |
|------|------|------|
| `ai` | `#FF7A50` (fdPrimary) | AI 健康顾问 |
| `team` | `#FF7A50` (fdPrimary) | 三好共管服务群 |
| `manager` | `#FF7A50` (fdPrimary) | 健管师 |
| `doctor` | `#3D6FB8` | 医生 |
| `nutrition` | `#1F9A6B` (fdSuccess) | 营养师 |
| `case` | `#7B5E9F` | 个案管理师 |
| `psychology` | `#5C8DC9` | 心理咨询师 |
| `service` | `#B47300` (fdWarning) | 家庭服务台 |

### 通知类型颜色映射

| 类型 | 主色 | 背景色 |
|------|------|--------|
| 预约提醒 | `#3D6FB8` | `#EAF3FF` |
| 保单 | `#B47300` | `#FFF3DC` |
| 设备/指标 | `#FF7A50` | `#FFE9DF` |
| 报告 | `#1F9A6B` | `#E6F7EF` |

---

## SDK Setup

### Requirement: RongCloud SDK Initialization
融云 SDK 在整个进程里只能初始化一次。App Key 从服务端获取，启动时不写死、也不初始化。

#### Scenario: 启动时不初始化
- **WHEN** `AppDelegate.application(_:didFinishLaunchingWithOptions:)` 调用 `configureThirdPartySDKs()`
- **THEN** 不调用 `RCCoreClient.initWithAppKey`
- **AND** APNs deviceToken 若早于初始化到达，暂存在 `pendingDeviceToken`，等初始化完成后再 `setDeviceTokenData`

#### Scenario: 拿到 App Key 后初始化
- **WHEN** `ensureConnected()` 从 `GET /v1/account/getRongCloudConfig` 得到非空 `data.appKey`，且本进程尚未初始化
- **THEN** `RongCloudManager.initialize(appKey:)` 调用 `RCCoreClient.shared().initWithAppKey(appKey, option: nil)`
- **AND** 注册会话同步代理、6 个自定义消息类型，以及 `RongCloudMessageDelegate`
- **AND** 将本次 App Key 写入 `UserDefaults`（key: `rc_im_app_key`）
- **AND** 空 App Key 不初始化

### Requirement: IM Account Registration & Connection
系统 SHALL 在已有业务登录态时，先取融云 App Key，再建立长连接。登录成功、冷启动已登录、回到前台仍未连接，都调用同一个 `RongCloudManager.ensureConnected()`。同一时刻只跑一条链路。连接建立后由融云 SDK 维持长连接。IM 成功或失败都不阻塞页面跳转。

`GET /v1/account/getRongCloudConfig`（Bearer，无 query / body）的 `data.appKey` 是应用凭证。`POST /v1/account/addRongImAccount` 的 `data.token` 是用户凭证，只对签发它的 App Key 有效。

#### Scenario: 服务端 App Key 与用户 Token
- **WHEN** 本地存在 `auth_access_token`，且融云未连接或还待核对配置
- **THEN** 请求 `GET /v1/account/getRongCloudConfig`
- **AND** 失败时等待 2 秒再请求 1 次
- **AND** 本进程未初始化时，用返回的非空 `appKey` 初始化
- **AND** `rc_im_token` 存在且 `rc_im_token_app_key` 与当前 App Key 相同 → `connect`
- **AND** 没有 token，或 token 没有配对的 App Key，或配对的 key 不同 → 清除 `rc_im_token` 后请求 `POST /v1/account/addRongImAccount`，再 `connect`
- **AND** `connect` 时把 token 和它所属的 App Key 一起写入 `rc_im_token`、`rc_im_token_app_key`

#### Scenario: 配置接口失败
- **WHEN** `getRongCloudConfig` 两次都没有打到服务端，且本进程尚未初始化
- **THEN** 仅当 `rc_im_app_key`、`rc_im_token`、`rc_im_token_app_key` 三者成对时，用缓存 App Key 初始化并连接
- **AND** 标记待核对；下次回到前台再请求配置
- **AND** 服务端明确拒绝或 `appKey` 为空时不使用缓存，保持未连接
- **AND** 不回退到本地写死的 App Key

#### Scenario: 配置核对结果与已初始化的 key 相同
- **WHEN** 本进程已经用某个 App Key 初始化，服务端再次返回同一个 key
- **THEN** 不再调用 `initWithAppKey`
- **AND** 按用户 Token 规则连接

#### Scenario: 配置核对结果与已初始化的 key 不同
- **WHEN** 本进程已经初始化，服务端返回了另一个 App Key
- **THEN** 清除用户 Token，断开当前融云登录
- **AND** 把新 App Key 写入 `rc_im_app_key`
- **AND** 弹出「融云配置已变化，需要重新打开应用」，用户点确定后结束进程
- **AND** 当前进程不再初始化第二次

#### Scenario: Token 接口重试
- **WHEN** `POST /v1/account/addRongImAccount` 请求失败
- **THEN** 等待 2 秒后重试 1 次
- **AND** 重试仍失败则放弃，打印日志

#### Scenario: 冷启动
- **WHEN** 闪屏结束且 `auth_access_token` 存在
- **THEN** `SceneDelegate` 调用 `ensureConnected()`

#### Scenario: 回到前台
- **WHEN** `sceneWillEnterForeground` 且 `auth_access_token` 存在
- **AND** 融云未连接，或上次是用缓存 App Key 连上、尚未向服务端核对
- **THEN** 再次调用 `ensureConnected()`
- **AND** 已经用服务端 key 连上时不再请求配置

#### Scenario: 登录页切换 API 环境
- **WHEN** 用户在登录页切换开发、预发或生产环境
- **AND** 本进程的融云 SDK 已经初始化
- **THEN** 清除用户 Token 并断开融云登录，保留流程不依赖继续使用旧连接
- **AND** 弹出「环境已切换，需要重新打开应用」，用户点确定后结束进程
- **AND** 新环境已经写入本地；用户重新打开并登录后，再按新环境的 `getRongCloudConfig` 初始化
- **AND** 本进程尚未初始化融云时，只切换环境，不弹窗、不结束进程

#### Scenario: 登出断开
- **WHEN** 用户确认退出登录，或登录过期
- **THEN** 调用 `RongCloudManager.disconnect()`
- **AND** `disconnect()` 调用 `RCCoreClient.logout`
- **AND** 清除内存中的 `currentUserId`、`currentToken`、`connectionStatus`
- **AND** 清除 `rc_im_token` 与 `rc_im_token_app_key`
- **AND** 保留 `rc_im_app_key`，也不重置 SDK 的已初始化状态

#### Scenario: 连接成功
- **WHEN** 融云 SDK 回调 `connect` 成功
- **THEN** `connectionStatus = .connected`，保存 `currentUserId`
- **AND** 调用 `getRemoteConversationList(success:error:)` 将会话列表从服务端同步到本地数据库（融云批量查询 API 依赖本地数据）
- **AND** 通过 `connectionStatusPublisher` 发布状态变化

#### Scenario: 连接失败 / Token 错误
- **WHEN** 融云 SDK 回调 `connect` 错误
- **THEN** Token 错误（`RC_CONN_TOKEN_INCORRECT` / `RC_CONN_TOKEN_EXPIRE`）→ 清除本地用户 Token，`logout` 后重新请求一次 `addRongImAccount` 并连接
- **AND** 这一次仍然失败则停止，不再循环补要 Token
- **AND** 其他错误 → `connectionStatus = .disconnected`，由融云 SDK 内部自动重试
- **AND** 通过 `connectionStatusPublisher` 发布状态变化
- **AND** 用户主动登出后的回调不再补要 Token

### Requirement: Message Reception
系统 SHALL 接收融云推送的消息并转发至 App 内部。

#### Scenario: 消息接收
- **WHEN** 融云 SDK 收到新消息
- **THEN** `RongCloudMessageDelegate.onReceived(_:left:object:)` 将 `RCMessage` 转为 `Message` 模型
- **AND** 通过 `RongCloudManager.messageReceivedPublisher` 发布

### Requirement: Remote Conversation Sync Delegate
系统 SHALL 通过 `RCConversationDelegate` 监听远端会话同步完成事件。

#### Scenario: Delegate 注册
- **WHEN** `RongCloudManager.initialize(appKey:)` 调用
- **THEN** 调用 `client.setRCConversationDelegate(self)` 注册 delegate
- **AND** `RongCloudManager` 遵循 `RCConversationDelegate` 协议

#### Scenario: 远端会话同步完成
- **WHEN** 融云 SDK 完成远端会话列表同步
- **THEN** `RCConversationDelegate.remoteConversationListDidSync(_:)` 被回调
- **AND** 通过 `remoteConversationListDidSyncPublisher` 发布同步结果（`PassthroughSubject<RCErrorCode, Never>`）

#### Scenario: 实时会话同步完成
- **WHEN** 融云 SDK 完成实时会话同步
- **THEN** `RCConversationDelegate.conversationDidSync()` 被回调
- **AND** 打印 `[RongCloud] conversationDidSync` 日志

### Requirement: Messages Root Page
系统 SHALL 提供消息模块根页面 `/messages`，聚合所有健管团队会话和系统通知入口。

**路由**: `/messages`，Tab Bar「消息」Tab
**数据源**: `GET /v1/session/getGroup`（获取我的群组）+ 融云 SDK `getConversationList()`（获取单聊实时数据），两者合并后展示

#### Scenario: 页面结构
- **WHEN** 用户进入消息页
- **THEN** 顶部导航栏展示标题"消息" + 副标题"您的健管团队 7×24 在线"
- **AND** 下方 FdSegment 分段控件，两个 Tab：「团队对话」（角标 = 所有会话 unread 之和）、「通知中心」（角标 = 未读通知数）
- **AND** 两处 Tab 角标与底部「消息」Tab 角标：数量 `> 99` 时展示 `99+`，否则展示实际数字；为 0 时隐藏
- **AND** 默认激活「团队对话」Tab
- **AND** 「团队对话」和「通知中心」是**两个独立的子 ViewController**（`ConversationListViewController` / `NotificationListViewController`），通过分段控件切换，各自管理自己的数据加载和刷新

#### Scenario: 三好共管服务群置顶横幅
- **WHEN** 「团队对话」Tab 激活
- **THEN** 会话列表顶部渲染品牌渐变卡片（#FFF7F1 → #FFEDDF，橙色边框）
- **AND** 展示心形图标 + "三好共管 · 您的专属团队"标签 + 在线人数 badge + 引导文案
- **AND** 点击跳转 `/conversations/conv-team`

#### Scenario: 会话行渲染
- **WHEN** 遍历 conversations 数组渲染
- **THEN** 每行展示：
  - 左侧 46×46pt `fd-avatar--{role}` 角色色圆形头像（首字），`cornerRadius = 23` 确保正圆
  - 头像右上角未读角标（unread > 0 时展示；背景与团队对话角标一致，为品牌橙 `#FF7A50`；`unread > 99` 显示 `99+`，胶囊随文案横向撑开）
  - 姓名（15pt bold）+ roleLabel 标签 pill（10pt，灰底灰字）
  - 消息预览单行截断（12pt `fdSubtext`）
  - 右侧时间戳（10pt `fdMuted`，固定宽度 44pt，始终展示不被挤压）
  - 底部分割线（0.5pt，`fdBorder` 色，左右对齐内容区）
- **AND** 水平压缩优先级：`nameLabel` = `.defaultLow`（仅群名可省略），`roleTag` / `timeLabel` = `.required`（必须完整展示）
- **AND** `timeLabel` 固定宽度 44pt + 固定 trailing 16pt，确保时间始终可见
- **AND** `roleTag.trailing ≤ timeLabel.leading - 8`，防止标签遮挡时间
- **AND** `nameLabel.trailing ≤ roleTag.leading - 6`，超长群名自动 `...` 截断
- **AND** `important == true` 时左侧渲染 3pt 品牌色竖条

#### Scenario: 通知中心 Tab 内联预览
- **WHEN** 切换到「通知中心」Tab
- **THEN** 平铺展示通知行列表（与 `/notifications` 同一数据源）
- **AND** 行样式对齐 funde-client `MessagesView.vue` `.noti-row`：38pt 圆角图标（未读红点叠在图标右上）+ 标题与 tag 同行 + 时间右对齐 + body 单行截断
- **AND** 点击按消息 `body` 中的路由跳转目标页（无路由则不跳转，MUST NOT 进入会话详情）

#### Scenario: 空状态
- **WHEN** 会话列表为空
- **THEN** 展示默认空态插图 `noData_default` + 现有文案（「暂无团队对话」；完整引导文案后续可对齐原型）
- **WHEN** 通知列表为空
- **THEN** 展示 `noData_default` + 「暂无通知」

#### Scenario: 会话列表数据源（两步合并）
- **WHEN** `ConversationListViewController` 加载会话列表
- **THEN** 前提：融云连接成功后已执行 `getRemoteConversationList` 将服务端会话同步到本地，确保本地数据库包含所有服务端会话
- **AND** 第一步：调用 `GET /v1/session/getGroup` 获取我的群组列表，返回 `[GroupVO]`
- **AND** 第二步：用所有 `groupId` 调用融云 `getConversations` 批量查询本地会话详情（按 ID 分批，每批 100 个）
- **AND** 合并逻辑：**按最后一条消息的服务端 `sentTime` 倒序**（与列表 item 右上角时间同一字段）。MUST NOT 用阅读时间 / `operationTime`；已读后 MUST NOT 把会话顶到第一位。
  - 先遍历融云返回的 `[RCConversation]`，按 `sentTime` 倒序排列
  - 对每个 `RCConversation`，用 `targetId` 查找匹配的 `GroupVO`
  - 匹配成功 → `Conversation.fromGroupVO(group, rc: rc)`，记录为已匹配
  - 匹配失败（融云有会话但群组 API 未返回）→ `Conversation.fromRongCloud(rc)` fallback
  - 再遍历 `GroupVO` 中未被匹配的项 → `Conversation.fromGroupVO(group, rc: nil)`（`lastMessageAt=0`，排在后面）
- **AND** 最终顺序：全表按 `Conversation.lastMessageAt`（即 `RCConversation.sentTime`）倒序
- **AND** `GroupVO` + `RCConversation` → `Conversation` 字段映射：
  - 实时数据优先融云：`unreadMessageCount` → `unread`，`sentTime` → `lastMessageAt` / `lastTime`，`latestMessage` → `lastMessage`
  - 展示元数据优先 `GroupVO`：`principalName ?? groupName` → `name`，`serviceName` → `title` / `roleLabel`
  - `groupImg` → `avatarURL`（团队对话头像）；空或图片加载失败展示聊天默认头像 `chat_im_avatar`。`numbers` → `status`（"N 人在线"）
  - `labelType == 1` → `important = true`，`serviceId` → `role`
  - `GroupVO.status` → `Conversation.groupStatus`；`status == 0` 展示「已过期」，`status == 2` 展示「会话已结束」，其它值展示在线人数
  - rc 为 nil 时：`unread = 0`，`lastTime = ""`，`lastMessage` fallback 到 GroupVO.lastContent
- **AND** 若 API 请求失败或融云未连接，fallback 到 mock 数据

#### Scenario: 测试方法 — 全量会话打印
- **WHEN** `ConversationListViewController.loadData()` 执行
- **THEN** 并行调用 `IMService.testFetchAllConversations()` 获取全量会话列表（通过 `getConversationList` 而非按 ID 批量查询）
- **AND** 打印每个会话的 ID、会话类型（单聊/群聊/其他）、未读数
- **AND** 该方法是临时测试用途，不影响正式数据流和 UI 渲染
- **AND** 使用 `async let` 与 `loadConversations()` 并行执行，不阻塞主流程

#### Scenario: 离线状态
- **WHEN** 网络断开
- **THEN** 展示本地缓存数据，顶部提示条"当前离线，消息可能不是最新"
- **AND** 恢复连接后自动刷新

---

### Requirement: Proactive Conversation Loading
`IMService` SHALL 在 IM 连接成功后主动加载会话列表，不依赖 `ConversationListViewController` 的 UI 生命周期触发。

**动机**：`UITabBarController` 懒加载子 VC 的 view，用户停留在首页时 `ConversationListViewController.viewDidLoad` 不会执行。如果等到用户首次点击消息 Tab 才加载会话，此前的所有新消息都无法驱动角标更新。

#### Scenario: IM 连接成功后自动加载
- **WHEN** `RongCloudManager.connectionStatusPublisher` 发出 `.connected`
- **THEN** `IMService` 检查 `conversations.isEmpty`，若为空则调用 `loadConversations()`
- **AND** `loadConversations()` 执行完整两步合并流程：`GET /mobile/v1/session/getGroup` → 融云 `getConversations(by:)` → 合并排序
- **AND** 加载完成后自动触发 `notifyUnreadCountChanged()` → 角标更新

#### Scenario: 避免重复加载
- **WHEN** IM 重连（如从后台恢复）
- **THEN** 若 `conversations` 非空（已加载过），跳过，不重复请求
- **WHEN** 用户登出后重新登录 → `clear()` 清空 `conversations`
- **THEN** 下次 IM 连接时 `conversations.isEmpty` 为 true → 重新加载

#### Scenario: 收到新消息时 IMService 自行更新未读数
- **WHEN** `IMService.onMessageReceived(_:)` 收到新消息
- **THEN** 除缓存到 `messagesStore` 外，若 `conversations` 已加载且包含该 `conversationId`，则调用 `updateConversation(id:)` 刷新 unread
- **AND** `updateConversation` 内部调用 `notifyUnreadCountChanged()` → 角标实时更新
- **AND** 此路径不依赖 `ConversationListViewController` 的订阅，即使用户在其他 Tab 角标也能刷新

---

### Requirement: Message Tab Bar Badge
系统 SHALL 在底部 Tab Bar「消息」Tab 上展示未读消息角标，角标数字 = 团队对话未读数 + 通知中心未读数。不依赖用户是否打开过消息 Tab。

**数据源**：`IMService.totalUnreadCount()`（`conversations` 的 `unread` 之和 + `notifications` 中 `unread == true` 的条数）
**更新机制**：`IMService` 通过 Combine publisher `totalUnreadCountDidChangePublisher` 发布变更，`RootTabBarController` 订阅并更新 `messageNav.tabBarItem.badgeValue`；`AppIconBadgeSync` 订阅同一 publisher，将桌面 App 图标角标写成同一数字（iOS 16+ `UNUserNotificationCenter.setBadgeCount`，更早版本 `applicationIconBadgeNumber`）。推送 payload 的 `badge` 只在后台把数字写上 SpringBoard，App 内已读 MUST 显式回写桌面角标，不得只改 Tab。

冷启动尚未完成会话加载时，不得把桌面角标清成 0（避免抹掉推送留下的数字）；会话加载完成或登出 `clear()` 后按真实未读写入。回前台时若已加载过会话，再次用当前未读覆盖 APNs 可能留下的旧数字。

#### Scenario: 显示规则
- **WHEN** 总未读数 > 0
- **THEN** 消息 Tab 显示角标数字（总未读数 > 99 显示 "99+"），桌面图标角标为同一数字
- **WHEN** 总未读数 == 0
- **THEN** 消息 Tab 隐藏角标（`badgeValue = nil`），桌面图标角标为 0

#### Scenario: 会话加载后更新角标
- **WHEN** `IMService.loadConversations()` 完成并设置 `conversations` 列表
- **THEN** 调用 `notifyUnreadCountChanged()` → 通过 `totalUnreadCountDidChangePublisher` 发布新的总未读数
- **AND** `RootTabBarController` 收到后更新消息 Tab 角标
- **AND** `AppIconBadgeSync` 收到后写入桌面图标角标

#### Scenario: 收到新消息后更新角标
- **WHEN** 融云推送群聊新消息 → `messageReceivedPublisher` 发出
- **THEN** `IMService.onMessageReceived` 在团队会话缓存含该 `conversationId` 时 `updateConversation(id:)` → `notifyUnreadCountChanged()`（不依赖消息 Tab 是否已加载）
- **WHEN** 融云推送单聊/系统会话新消息（通知）
- **THEN** 插入通知内存后立刻 `notifyUnreadCountChanged()`，即使用户停在首页/健康/服务/我的，消息 Tab 角标也递增
- **WHEN** 用户点击一条通知标已读
- **THEN** `markNotificationRead` 后 `notifyUnreadCountChanged()`，角标递减；全部已读后角标仅保留团队未读（若为 0 则隐藏）

#### Scenario: 标记已读后更新角标
- **WHEN** 用户在会话详情页退出（`ChatViewController.viewDidDisappear`）或点击会话行
- **THEN** 调用 `IMService.markAsRead(_:)` → 将 `unread` 重置为 0
- **AND** 调用 `RongCloudManager.clearGroupUnreadCount(for:)` 清除融云侧未读
- **AND** 调用 `notifyUnreadCountChanged()` → 消息 Tab 与桌面图标角标同步刷新

#### Scenario: 删除会话后更新角标
- **WHEN** `IMService.deleteConversation(_:)` 被调用
- **THEN** 从 `conversations` 移除该会话后调用 `notifyUnreadCountChanged()` → 角标自动刷新

#### Scenario: 登出后清除角标
- **WHEN** `IMService.clear()` 被调用（用户登出时）
- **THEN** 清空 `conversations` + 重置 `hasLoadedConversations = false` + 调用 `notifyUnreadCountChanged()` → 消息 Tab 与桌面图标角标归零

#### Scenario: 初始状态
- **WHEN** App 冷启动后尚未加载会话列表与通知
- **THEN** 消息 Tab 无角标（`totalUnreadCount() = 0`）
- **AND** IM 连接成功后自动加载团队会话与通知，角标随即更新

---

### Requirement: Conversation List Cache & Reload
`ConversationListViewController` SHALL 优先使用 `IMService` 已缓存的会话列表，避免重复 HTTP 请求。

**机制**：`IMService.hasLoadedConversations` 标记是否已完成首次加载。`loadData()` 检查此标记，已加载则直接用 `getConversations()` 缓存；需全量刷新时使用 `forceReload()`。

#### Scenario: 首次进入消息 Tab（缓存命中）
- **WHEN** 用户点击消息 Tab → `ConversationListViewController.viewDidLoad` → `loadData()`
- **AND** `IMService.hasLoadedConversations == true`（冷启动时 IM 连接后已加载）
- **THEN** 直接从 `IMService.getConversations()` 取缓存数据 → `tableView.reloadData()`
- **AND** 不发起 HTTP 请求，零网络开销

#### Scenario: 首次进入消息 Tab（缓存未命中，降级）
- **WHEN** `hasLoadedConversations == false`（极少见：IM 尚未连接或加载失败）
- **THEN** 调用 `forceReload()` → `loadConversations()` 完整加载

#### Scenario: 远端会话同步完成后强制刷新
- **WHEN** `remoteConversationListDidSyncPublisher` 发出（融云服务端会话同步完成）
- **THEN** 调用 `forceReload()` → 完整 HTTP + 融云查询 + 合并
- **AND** 因为可能涉及新增会话，不能只用缓存

#### Scenario: 收到未知会话消息时强制刷新
- **WHEN** `handleConversationUpdate` 在本地 `conversations` 中找不到该 `conversationId`
- **THEN** 调用 `forceReload()` → 全量加载（可能为新增群组）

### Publisher 数据流

```
App 冷启动 / 登录成功 / 回到前台且未连接
  RongCloudManager.ensureConnected()
    → GET /v1/account/getRongCloudConfig
    → initialize(appKey)（本进程一次）
    → 配对 token 则 connect，否则 POST /v1/account/addRongImAccount 后 connect
      → connectionStatusPublisher(.connected)
        ├─ syncConversationsFromServer() (async)
        └─ IMService: conversations.isEmpty → loadConversations()  ← 提前加载
              → GET /mobile/v1/session/getGroup
              → 融云 getConversations(by: groupIds)
              → 合并排序 → hasLoadedConversations = true
                → notifyUnreadCountChanged()
                  → RootTabBarController.updateMessageBadge()
                    → 角标更新 ✅

新消息到达（用户在其他 Tab）
  融云 SDK → messageReceivedPublisher
    ├─ IMService.onMessageReceived
    │   → conversations 非空 → updateConversation(id:)
    │     → notifyUnreadCountChanged() → 角标更新 ✅
    └─ ConversationListViewController (如 UI 已加载)
        → handleConversationUpdate → 列表刷新 + 角标

用户点击消息 Tab（首次）
  ConversationListViewController.viewDidLoad
    → loadData()
      → hasLoadedConversations = true → getConversations() 缓存
        → 零网络请求，秒开 ✅

远端同步完成
  remoteConversationListDidSyncPublisher
    → ConversationListViewController.forceReload() → 全量刷新
```

---

### Requirement: Conversation Detail / Chat
系统 SHALL 展示单个会话的完整 IM 聊天界面，支持多角色、多消息类型和快捷回复。

**路由**: `/conversations/:id`（`params["id"]` 为会话 id；群聊时即融云 `targetId` / 业务 `groupId`）
**数据源**: 融云 SDK `getHistoryMessages`（历史消息拉取）+ `RCIMClientReceiveMessageDelegate`（实时消息接收）

#### Scenario: 从首页管家团队发消息进入
- **WHEN** 用户在首页「我的富德联好健康管家团队」点击成员「发消息」且 `groupId` 非空
- **THEN** `Router.push("/conversations/:id", params: ["id": groupId])` 直接进入本页
- **AND** `ChatViewController` 的 `conversationId` = `groupId`
- **AND** 不经过消息列表中转

#### Scenario: 导航栏
- **WHEN** 进入会话详情
- **THEN** 导航栏展示对方姓名（`name`，16pt bold）+ 角色和在线状态（`roleLabel · status`，11pt `fdSubtext`）
- **AND** 左侧返回箭头退回消息列表

#### Scenario: 会话上下文横幅
- **WHEN** 消息区顶部渲染
- **THEN** 展示服务范围描述（`serviceScope`）+ 在线状态徽章（背景色 = `roleTone` 12% 透明度，文字色 = `roleTone`）

#### Scenario: 文本气泡 — staff 侧
- **WHEN** `role == "staff"` 的文本消息
- **THEN** 左对齐：头像（34×34pt `fd-avatar--{role}`） + 气泡 + 时间
- **AND** 气泡上方显示发送者姓名 + 角色 + 时间标签（11pt `fdMuted`）
- **AND** 白色气泡（`fdSurface`），圆角 15pt（左上直角），阴影

#### Scenario: 文本气泡 — user 侧
- **WHEN** `role == "user"` 的文本消息
- **THEN** 右对齐：气泡 + "我"头像（品牌色渐变圆形）+ 时间
- **AND** 品牌色气泡（`fdPrimary`），白色文字，圆角 15pt（右上直角）

#### Scenario: 系统消息
- **WHEN** `type == "system"`
- **THEN** 居中灰色胶囊样式（padding 5×12pt，`fdMuted` 文字，灰底 6% 透明度），无头像

#### Scenario: 时间分割线

- **WHEN** 渲染聊天消息流
- **THEN** 使用居中提示 Cell（`CenteredTipCell`，消息类型 `timeMarker`）插入时间分割线
- **AND** 首条消息前必须有一条；之后仅当与上一条真实消息的发送时间间隔 **≥ 5 分钟** 时再插入一条
- **AND** 文案取该条消息的发送时间：当天 `HH:mm`；昨天 `昨天 HH:mm`；今年 `MM-dd HH:mm`；跨年 `yyyy-MM-dd HH:mm`
- **AND** 新收到或本端发出的消息同样按 5 分钟间隔补分割线
- **AND** 撤回提示仍用同一 Cell，不按 5 分钟规则插入

#### Scenario: 结构化服务卡片
- **WHEN** `type` 为 `metric-card` / `report-card` / `diet-card` / `appointment-card` / `case-card` / `plan-card`
- **THEN** 左对齐白色卡片（18pt 圆角，`--card-accent` 边框，阴影）：
  - 顶部 icon（46×46pt 圆角色方形，`card-accent-soft` 背景）+ 标题（15pt bold）+ 摘要（12pt）
  - 分隔线 + 数据行（label + value + status badge）
  - footnote 建议区（灰底 12pt）
  - action 行动按钮（`card-accent-soft` 背景，`card-accent` 文字，13pt bold）
- **AND** `card.accent` 不存在时使用 `roleTone` 作为 fallback

#### Scenario: 餐食分析卡片（营养师专属）
- **WHEN** `type == "meal-analysis"`
- **THEN** 左对齐白色卡片（16pt 圆角，左下直角）：
  - 顶部"餐食标签 · 营养师分析"头部
  - 餐食照片占位区（80pt 高，灰色占位）
  - 食材标注列表：每行 danger（红底）/ success（绿底）/ warning（黄底）圆角色标签 + 提示
  - 营养师点评文案（13pt，分隔线下方）
  - 右下角署名

#### Scenario: AI 健康周报卡片（小德专属）
- **WHEN** `type == "ai-weekly-report"`
- **THEN** 品牌渐变卡片（#fff8f5 → #fff3ee，橙色边框，16pt 圆角）：
  - 头部：小德圆形头像 + 第 N 周健康周报 + 时间
  - 评分对比行（上周/本周 26pt 数字 + 绿色增量 badge）
  - 本周亮点列表（icon + text 行）
  - 勋章区（有则渲染，无则隐藏，黄色背景）
  - 下周目标（白色底 + 品牌色左边框）

#### Scenario: 快捷回复
- **WHEN** 输入区上方渲染
- **THEN** 展示 3 个快捷回复按钮（按 `conv.role` 动态选取）：
  - AI: "查看本周周报" / "我的健康目标" / "今日健康建议"
  - 营养师: "今天早餐怎么吃？" / "帮我调整晚餐" / "查看饮食方案"
  - 医生: "帮我看下指标" / "用药需要调整吗" / "预约复诊"
  - 个案管理师: "查看个案进度" / "补充资料" / "联系家属"
  - 心理咨询师: "开始放松练习" / "记录睡眠" / "预约咨询"
  - 家庭服务台: "查看预约" / "改约时间" / "联系服务台"
  - 团队群: "同步今日指标" / "请团队看一下" / "查看本周目标"
  - 默认（健管师）: "上传血压" / "查看监测方案" / "联系健管师"
- **AND** 横向滚动，点击直接发送对应文本
- **AND** 圆角色白色按钮 + 灰色边框

#### Scenario: 富媒体工具栏
- **WHEN** 输入框左侧渲染
- **THEN** 展示 3 个工具按钮：发送报告（document-2-line）/ 发送指标（chart-line-line）/ 发送图片（pic-line）
- **AND** 32×32pt 圆角色灰底按钮，品牌色图标
- **AND** 点击按钮发送占位消息（原型阶段不接真实上传）

#### Scenario: 文本输入与发送
- **WHEN** 用户输入文本
- **THEN** 发送按钮有内容时激活（品牌色），空文本时禁用（灰色）
- **AND** 点击发送或键盘回车 → 本地追加 user 侧气泡 → 滚动至底
- **AND** 输入框圆角色 999pt，品牌色背景（#fff8f5），placeholder "发消息给{name}"

#### Scenario: 键盘适配
- **WHEN** 键盘弹出/收起
- **THEN** 输入栏跟随键盘上移/恢复，消息区 contentInset 同步调整
- **AND** 页面使用全屏高度，消息区 flex-grow + overflow scroll

#### Scenario: 滚动行为
- **WHEN** 进入聊天页或发送消息
- **THEN** 自动滚动到消息区最底部
- **WHEN** 新消息到达且已在底部
- **THEN** 平滑滚动至底；否则显示"新消息"提示按钮

#### Scenario: 消息收发（融云 API）
- **WHEN** 用户进入聊天页
- **THEN** 调用 `RongCloudManager.getMessages(conversationType:targetId:count:)` 拉取最近 20 条历史消息
- **AND** 将 `[RCMessage]` 通过 `ChatMessage.fromRongCloud(rcMessage:)` 转为 `[ChatMessage]` 展示
- **AND** 若融云返回空或失败，fallback 到 mock 数据确保页面可用

- **WHEN** 用户发送文本消息
- **THEN** 先乐观展示本地 `ChatMessage`（id 前缀 `local-`，time "刚刚"）
- **AND** 异步调用 `RongCloudManager.sendTextMessage(conversationType:targetId:content:)` 发送到融云
- **AND** 发送成功后用服务端返回的 `RCMessage` 替换本地消息（更新 id、time 等字段）

- **WHEN** 融云推送新消息到当前会话
- **THEN** `ChatViewController` 订阅 `RongCloudManager.messageReceivedPublisher`
- **AND** 过滤 `conversationId` 匹配的消息，去重后追加到 `messages` 末尾并插入行、滚动至底
- **AND** `IMService` 同步将实时消息缓存到 `messagesStore`

- **WHEN** 融云 `onReceived` 收到别人的新消息，且 `sdkRunningMode` 为前台或后台（进程仍在），消息发送时间在 30 秒内，且不是回到前台后的补拉（`isOffLine`）
- **THEN** 同一条 `messageUId` 只弹一次本地通知。补拉或本进程已经弹过的不再弹
- **AND** 按「消息通知设置」里的声音、振动开关提醒；两者默认开启，可单独关闭
- **AND** 前台且用户正在看该会话时不响、不震、不弹横幅
- **AND** 其余前台和退后台情况发一条本地通知，在屏与退后台文案相同。声音开启时通知带默认提示音；只开振动时横幅无声并振动
- **AND** 普通聊天（文本、图片、语音、文件、视频）标题是发送人，描述是内容（图片等用 `[图片]` 这类摘要）
- **AND** 监测、订单等系统提醒标题是消息类型（如「血压监测提醒」），描述是消息详情，不用「你收到一条新消息」
- **AND** 本地通知 `userInfo` 写入会话 id、会话类型、消息 id；单聊和系统消息再写入已解析的 `route`。群消息不写业务 route
- **AND** App 在前台时由 `UNUserNotificationCenterDelegate.willPresent` 展示 `.banner`、`.list`，有提示音时再加 `.sound`
- **AND** 系统通知未授权时不弹横幅，退回提示音和振动
- **AND** 自己发出的消息、以及离线补拉的旧消息不提醒；进程被杀掉后的 APNs 不读这两个开关

#### Scenario: 融云 Emoji 码（RongEmoji-2.2.11）
文本表情对齐官方 Web SDK [`RongEmoji-2.2.11`](https://cdn.ronghub.com/RongEmoji-2.2.11.min.js)（`RongIMLib.RongIMEmoji`），lang = `zh`。不引入 IMKit / 官方 sprite。

- **WHEN** 展示 `RC:TxtMsg`（气泡、引用预览、会话列表 `lastMessage`）
- **THEN** 按 `symbolToEmoji` 将 `[色迷迷]` 转为 Unicode `😍`；未收录的 `[图片]` 等原样保留
- **WHEN** 发送文本或把文本写入引用 `extra`
- **THEN** 按 `emojiToSymbol` 将 `😍` 转为 `[色迷迷]`，与 Web / Android 互通
- **AND** 映射表取自该 JS 的 `I` 字典（zh / en / tag），共 129 项

#### Scenario: 群组仅 `getGroup.status` 为 0 / 2 不可发送
`GET /v1/session/getGroup` 返回的 `GroupVO.status` **只有等于 0（已过期）或 2（已结束）时**用户不可发送。其它任何已返回值（含 `1` 进行中）MUST 允许发送；用户 MAY 进入聊天详情查看历史。

**数据流**：
1. 会话列表 `loadConversations()`：`GroupVO.status` → `Conversation.groupStatus`；列表副文案见 Data Model 表
2. 进入 `ChatViewController`：`ChatViewModel.refreshConversationMetadata()` 再次调用 `GET /v1/session/getGroup`，按 `groupId` 匹配并整表替换该条 `Conversation`（深链进入、缓存缺失时同样生效）
3. 只读判定：`Conversation.isMessagingReadOnly` ≡ `groupStatus == 0 || groupStatus == 2`
4. 群聊且本地 `groupStatus` 未知（`nil`）时，进入页先不嵌入输入栏；补齐元数据后再按是否只读决定是否展示输入栏

**UI**：
- **WHEN** `groupStatus == 0`（已过期）或 `groupStatus == 2`（已结束）
- **THEN** MUST NOT 将 `ChatInputBar` 加入视图层级
- **AND** 消息列表底部展示过期横幅（对齐 Figma `4565:9670` / 页面 `4497:4892`）：高 66pt、底贴 Home Indicator；背景用切图 `chat_expired_bg`（禁止代码绘制渐变/圆角）；左侧 40 警告图标 `chat_expired_warning`；文案「您的服务已过期，可前往商城重新购买健康管理服务！」（16 Regular `#C36E20`，最多两行）
- **AND** 点击横幅切到服务 Tab 根页（`RootTabBarController.selectServiceTab()`），MUST NOT 把服务 Hub push 进消息导航栈
- **AND** MUST NOT 展示引用预览条 `QuotePreviewBar`
- **AND** 长按菜单仅保留「复制」；MUST NOT 展示「引用」「撤回」
- **AND** 用户若通过其它路径触发发送（不应出现），`ChatViewModel` 拦截并 Toast「服务已过期，仅可查看历史消息」

- **WHEN** `groupStatus` 不是 `0` 且不是 `2`（含 `1`）
- **THEN** 保持现有输入栏布局与发送能力，不展示只读底栏

#### Scenario: 群聊详情查看群成员入口
- **WHEN** 会话类型为群聊（`ConversationType_GROUP`）
- **THEN** 导航栏右侧展示 24×24 群成员图标（`chat_nav_group_members`），对齐 Figma `4497:4357`
- **AND** 点击后 push 群成员列表（路由 `/conversations/:id/members`，`id` = `groupId`）
- **AND** 单聊 MUST NOT 展示该入口

**实现位置**：
- `DAL/IM/GroupVO.swift` — `status`、`GroupSessionStatus`、`isMessagingReadOnly`
- `DAL/IM/Conversation.swift` — `groupStatus`、`isMessagingReadOnly`、`fromGroupVO` 列表文案
- `BLL/Message/IMService.swift` — `refreshGroupMetadata(conversationId:)`
- `PL/Message/Chat/ViewModels/ChatViewModel.swift` — `isMessagingReadOnly`、`refreshConversationMetadata()`、发送守卫
- `PL/Message/Chat/Components/ChatExpiredBannerView.swift` — 过期横幅
- `PL/Message/Chat/ChatViewController.swift` — 条件性嵌入/移除 `ChatInputBar`、过期横幅、群成员入口

### Requirement: 点击消息横幅跳转
用户点击消息横幅 SHALL 打开对应页面。前台本地通知、进程仍在时退到后台的本地通知、进程被杀掉后的 APNs 走同一套点击处理。未登录 SHALL 只停留在登录页，不打开业务页。

#### Scenario: 冷启动先记住点击
- **WHEN** 用户从推送冷启动 App
- **THEN** 从 `UIScene.ConnectionOptions.notificationResponse` 和 `userNotificationCenter(_:didReceive:)` 记下同一次点击，闪屏结束且主界面放上之后只跳一次
- **AND** 未登录时丢掉这次点击

#### Scenario: 点击群消息横幅
- **WHEN** 用户已登录，点击的是群消息横幅
- **THEN** 打开该群聊天页（`/conversations/:id`，id 为群 targetId）
- **AND** 进程已被杀掉时，先等融云连上（最多约 8 秒）再打开；超时仍打开聊天页
- **AND** 没有群 id 时打开通知中心，不打开空聊天页

#### Scenario: 点击单聊或系统消息横幅
- **WHEN** 用户已登录，点击的是单聊或系统消息横幅
- **THEN** `route` 用通知中心同一套规则打开：`FundeH5:` 走 `FundePageURL.open`；`FundeApp:` / `/path` 仅打开已注册路径
- **AND** 打开目标页前把该条标为已读（融云 `setMessageReceivedStatus(READ)`；内存里已有这条时同时去掉未读）
- **AND** 在线横幅的 `route` 来自发横幅时已经解析好的消息体
- **AND** 离线 APNs 的 `route` 优先取推送里的 `appData` / push extra；没有则等融云连上后按 `rc.id`（messageUId）把消息取回来再解析
- **AND** 最终没有 `route` 时打开通知中心，MUST NOT 打开空聊天页
- **AND** `route` 无法识别时不跳转，与通知列表点击一致

**实现位置**：
- `BLL/Message/IMService.swift` — 本地横幅 `userInfo`、`MessageBannerNavigator`
- `Other/AppDelegate.swift` — `userNotificationCenter(_:didReceive:)`
- `Other/SceneDelegate.swift` — 冷启动 `notificationResponse`，主界面就绪后跳转
- `DAL/IM/RongCloudManager.swift` — `getMessageByUId`

### Requirement: 获取群成员

系统 SHALL 通过 `GET /v1/session/getGroupMembers` 拉取指定群的成员列表，驱动聊天详情「群成员」页。契约见上文 Data Model。**禁止** mock 成员数据。

#### Scenario: 请求参数（全量列表）

- **WHEN** 用户进入群成员页且 `groupId` 非空
- **THEN** 发起 GET `/v1/session/getGroupMembers`
- **AND** Query 仅带必填 `groupId`（string，值为会话 id）
- **AND** **不得**传 `targetUserId`（避免后端按单人过滤）
- **AND** **不得**传 Header `payload`
- **AND** 使用已登录 Bearer 鉴权（`APIManager` 拦截器）

#### Scenario: groupId 为空

- **WHEN** `groupId` 为空或缺失
- **THEN** 不发起请求
- **AND** 展示空态「暂无群成员」

#### Scenario: 可选按人查询

- **WHEN** 调用方明确传入 `targetUserId`
- **THEN** Query 同时带 `groupId` 与 `targetUserId`（int64）
- **AND** 当前群成员列表页 **不**走此路径

#### Scenario: 成功解析并展示

- **WHEN** 响应 `isSuccess` 且 `data` 为非空成员数组
- **THEN** 按数组顺序渲染独立白卡（对齐 Figma `4565:9708`）：页底 `#FDF6F3`；无简介时卡高至少 72、圆角 12、左右 16、卡间距 12；头像 48 圆形（`imageUrl`，空则 `userImg`，失败回落 `chat_im_avatar`，底 `#FFE2D6`→`#FFEFE8`）；名称 16 Medium `#1F2430`
- **AND** 当前登录用户（`userId` 与 `UserManager.currentUser.id` 一致，或 `roleName` 为「我」）主文案优先展示 `nickname`（空则回退 `userName`），副文案为灰色「我」（12 Regular `#535D72`），不展示角色胶囊
- **AND** 其他成员主文案展示 `userName`
- **AND** 其它成员展示角色胶囊：文案 `roleName`（空则按 `identity` 映射：1 健康管理师负责人 / 2 医生 / 3 用户 / 4 队员）；奶油渐变底 `#FFECC9`→`#FFF7E3`、字 `#862804` 12 Medium、票券圆角
- **AND** `summary` 非空时，在职位（自己则在「我」）下方展示简介：14 Regular `#535D72`，默认 2 行。超出 2 行时显示主色「查看更多」，展开后全文并显示「收起」。展开和收起不重载 cell：简介保持原换行，只把裁切高度在 0.25 秒内过渡到全文或 2 行，下面的卡片跟着这一行高度移动。空简介不展示这两行
- **AND** 无简介的卡片仍保持至少 72 高；有简介的卡片随内容增高。卡间距仍为 12
- **AND** 导航标题展示「群成员(N)」，N 为本次返回的成员数量
- **AND** 不得用本地假成员顶替

#### Scenario: 失败与空数据

- **WHEN** 请求失败，或 `data` 为 null / 空数组
- **THEN** 列表为空，展示「暂无群成员」
- **AND** 失败时 Toast `msg` 或通用错误文案

**实现位置**：
- `DAL/IM/GroupMembersVO.swift` — `ImSessionDetails`（`data[]`）
- `BLL/Message/IMService.swift` — `fetchGroupMembers(groupId:targetUserId:)` → `[ImSessionDetails]`
- `PL/Message/Chat/GroupMembers/` — 群成员列表页
- `BLL/Message/MessageRoutes.swift` — `/conversations/:id/members`

---

### Requirement: Notification Center
系统 SHALL 提供独立通知中心页面，按时间倒序展示系统推送通知。通知中心是只读汇聚页：用户浏览后点击进入**目标业务页**，MUST NOT 把通知行当成会话入口。

**路由**: `/notifications`（独立页，卡片式）；消息 Tab 内联预览（行列表式）
**UI 对齐**: funde-client `docs/v0.1/pages/messages/notifications.md`、`NotificationsView.vue`、`MessagesView.vue` `.noti-row`
**数据源**: 融云单聊/系统会话列表按 `sentTime` 取最新一条，再 `getHistoryMessages` 拉取该会话消息，按时间倒序平铺

#### Scenario: 从消息 `body` 解析展示与跳转
- **WHEN** 将一条融云历史消息映射为通知行
- **THEN** 先取出消息 payload（`AD:SysNotify` 等自定义消息的 encode JSON，或 `RCTextMessage.content` / `extra` 的 JSON）
- **AND** **展示文案与点击路由 MUST 取 payload 的 `body` 字段**，规则：
  1. `body` 为对象（或可解析为 JSON 对象的字符串）→ `title` = `body.title`；展示正文 = `body.body` 或 `body.content`；`route` = `body.route` / `body.url` / `body.urlKey` / `body.pageUrl`；`tag` / `icon*` 优先用 `body` 内字段
  2. `body` 为纯文本 → 展示正文 = 该字符串；`route` / `title` / `tag` 取 payload 同级的 `route`/`url`/`urlKey`/`pageUrl`/`title`/`tag`
- **AND** 若 payload 无 `body`：回退 `AD:SysNotify.title` + `content` 作展示、`urlKey` 作路由（兼容现网无 `body` 的卡片）；仍无可用正文则丢弃该条
- **AND** 不含自己发送的消息、不含撤回消息

#### Scenario: 通知卡片 / 行渲染
- **WHEN** 进入 `/notifications` 或切换到「通知中心」Tab
- **THEN** 调用 `IMService.loadNotifications()` 得到通知数组，按消息 `sentTime` 倒序
- **AND** 独立页对齐 `NotificationsView.vue`：44pt 圆角图标 + 标题加粗 + 正文 2 行截断 + 时间；卡片间距；已读透明度约 0.78
- **AND** Tab 内联对齐 `MessagesView.vue` `.noti-row`：38pt 图标（未读红点在图标右上）+ 标题与 tag 同行 + 时间右对齐 + 正文单行截断
- **AND** 图标颜色按 `tag` 映射（payload 已带 `iconBg`/`iconColor` 则用之）：预约提醒蓝 `#3D6FB8/#EAF3FF`；保单黄 `#B47300/#FFF3DC`；设备/指标橙 `#FF7A50/#FFE9DF`；报告绿 `#1F9A6B/#E6F7EF`；订单消息绿 `#4aa65f/#E7F8F0`；退款售后黄/红按 tag

#### Scenario: 点击跳转目标页
- **WHEN** 用户点击一条通知
- **THEN** 标记该条已读
- **AND** 用解析出的 `route` 打开目标页，**禁止** `push ChatViewController`
- **AND** 路由解析：
  - `FundeH5:` → `FundePageURL.open`
  - `FundeApp:` / 以 `/` 开头的 path：先做别名再 `Router.push`（仅已注册 path）
  - `FundeApp:/order/detail` → `/orders/detail`（单数 `order` 别名到 `orders`）
  - 订单 id 取 query 的 `id`/`orderId`，缺省则取消息 `businessData.orderId` / `businessData.id`
  - `/orders/{id}`（id 不是 `detail`/`confirm`/`shipment-records`）→ `/orders/detail` 且 params.id = 该段
  - `route` 为空、无法解析或路径未注册 → 不跳转（静默），MUST NOT 降级首页

#### Scenario: 收到新通知刷新列表
- **WHEN** 收到融云 `ConversationType_PRIVATE` 或 `ConversationType_SYSTEM` 实时消息
- **THEN** 立即将该消息插入通知列表内存，并在主线程发出 `notificationsDidChangePublisher`，Tab 内联与 `/notifications` 刷新
- **AND** 同时 `notifyUnreadCountChanged()`，底部消息 Tab 角标计入该条未读（用户停在其他 Tab 时同样生效）
- **AND** 后台再 `loadNotifications()` 与 SDK 历史对齐；过期的拉取结果 MUST NOT 覆盖更新的内存列表
- **WHEN** 收到 `ConversationType_GROUP`（团队群）实时消息
- **THEN** MUST NOT 刷新通知中心；若团队会话缓存含该 `conversationId`，则 `updateConversation(id:)` 刷新团队对话（原逻辑）

#### Scenario: 已读行为
- **WHEN** 用户点击一条通知
- **THEN** 立即将该条 `unread = false`（去掉红点）
- **AND** 调用融云 `setMessageReceivedStatus(READ)` 把对应 IM 消息标为已读，刷新后仍保持已读
- **AND** 无论目标路由是否识别、是否实际跳转，点击都 MUST 标记已读
- **WHEN** 仅进入通知中心列表、未点击某条
- **THEN** MUST NOT 把全部消息标为已读

#### Scenario: 空状态
- **WHEN** 通知列表为空
- **THEN** 展示 "暂无通知"

---

### Requirement: Design Tokens
所有颜色 SHALL 通过 `UIColor.fd*` Token 或 roleTone 映射引用，不硬编码。

#### Scenario: 消息气泡色
| 角色 | 气泡背景 | 文字 |
|------|---------|------|
| User（右侧） | `fdPrimary` (#FF7A50) | white |
| Staff（左侧） | `fdSurface` (white) | `fdText` |

#### Scenario: 餐食标注色
| tag | 背景色 | 圆点色 |
|-----|--------|--------|
| `danger` | `#FFF0EE` | `#FF4D4F` |
| `success` | `#F0FAF4` | `#52B96A` |
| `warning` | `#FFFBE6` | `#B47300` |

---

## Component Inventory

| Component | Type | funde ref | 说明 |
|-----------|------|-----------|------|
| `RootTabBarController` | UITabBarController | — | 根 TabBar，订阅 `totalUnreadCountDidChangePublisher` 更新消息 Tab 角标 |
| `AppIconBadgeSync` | enum | — | 订阅同一 publisher，将桌面 App 图标角标写成 `totalUnreadCount()` |
| `MessagesViewController` | UIViewController | `MessagesView.vue` | 消息根页（分段 Tab + 团队横幅 + 会话列表 + 通知内联） |
| `ConversationCell` | UITableViewCell | ChatRow | 会话行（角色色头像 + 姓名 + 角色标签 + 预览 + 未读角标） |
| `NotificationCell` | UITableViewCell | noti-row | 通知行（图标区 + 标题 + 摘要 + tag badge + 时间） |
| `TeamBannerView` | UIView | team-banner | 三好共管置顶横幅卡片 |
| `ChatViewController` | UIViewController | `ConversationDetailView.vue` | 会话详情页（消息流 + 输入栏 + 快捷回复） |
| `MessageBubbleCell` | UITableViewCell | chat-bubble | 文本气泡（staff 左 / user 右双样式） |
| `ServiceCardCell` | UITableViewCell | chat-card | 结构化服务卡片（指标/报告/饮食/预约/个案/计划） |
| `MealAnalysisCell` | UITableViewCell | meal-bubble | 餐食分析卡片 |
| `AIWeeklyReportCell` | UITableViewCell | xd-report-card | AI 小德健康周报卡片 |
| `SystemMessageCell` | UITableViewCell | system-pill | 系统消息胶囊 |
| `QuickReplyBar` | UIView | quick-replies | 横向滚动快捷回复按钮组 |
| `ComposerBar` | UIView | chat-composer | 底部输入栏（工具按钮 + 输入框 + 发送） |
| `NotificationsViewController` | UIViewController | `NotificationsView.vue` | 通知中心独立页 |

---

## States

| State | 表现 |
|-------|------|
| **消息列表 — 默认** | 团队横幅 + 8 个角色会话行，角标数字正确 |
| **消息列表 — 通知 Tab** | 4 条通知行内联预览 |
| **消息列表 — 空会话** | 新用户引导空状态（健管团队分配中） |
| **消息列表 — 无通知** | "暂无通知"空状态 |
| **聊天 — 默认** | 历史消息流（文本 + 卡片 + 系统消息），自动滚至底 |
| **聊天 — 发送中** | user 消息追加到列表，气泡正常显示 |
| **聊天 — 快捷回复** | 点击快捷回复 → 自动发送 → 追加消息 → 滚动至底 |
| **聊天 — 键盘弹起** | 输入栏上移，消息区 contentInset 同步 |
| **聊天 — 不可发送** | `getGroup.status` 为 `0` / `2`：无底部输入栏，底部均为过期文案并可进商城；仅可看历史 |
| **通知中心 — 默认** | 4 张通知卡片，按时间倒序 |

## Acceptance Checklist

### 消息列表页
- [ ] Segmented Tab「团队对话」默认激活，角标 = 所有会话 unread 之和
- [ ] 三好共管服务群置顶横幅始终可见，点击跳转 `/conversations/conv-team`
- [ ] 8 个会话行渲染：头像（fd-avatar--{role} 色）、姓名、roleLabel、预览单行截断、时间、未读角标
- [ ] important 会话左侧品牌色竖条
- [ ] 点击会话行跳转 `/conversations/:id`，并清除该会话未读数
- [ ] 切换到「通知中心」Tab 展示通知行内联预览
- [ ] 通知行图标颜色按类型正确区分（蓝/黄/橙/绿）

### 底部消息角标
- [ ] 消息 Tab 角标 = 所有团队对话 unread 之和（通知中心未读暂不纳入）
- [ ] 桌面 App 图标角标 = `IMService.totalUnreadCount()`，与消息 Tab 同源；已读后桌面数字同步递减，全部已读后消失
- [ ] IM 连接成功后自动加载会话列表，无需等待用户进入消息 Tab
- [ ] 冷启动停留在首页时收到新消息 → 角标实时更新（IMService 自行处理，不依赖 ConversationListVC）
- [ ] 首次进入消息 Tab → 命中 `hasLoadedConversations` 缓存，不重复 HTTP 请求
- [ ] 标记已读后角标数字递减，全部已读后角标消失（`badgeValue = nil`）
- [ ] 远端会话同步完成 → `forceReload()` 全量刷新
- [ ] 登出后角标归零 + `hasLoadedConversations` 重置，重登后重新加载

### 聊天页
- [ ] 导航栏：姓名 + roleLabel · status
- [ ] 上下文横幅：serviceScope + 在线状态徽章（roleTone 色）
- [ ] staff 文本气泡：左对齐白色气泡 + 头像 + 姓名/角色/时间
- [ ] user 文本气泡：右对齐品牌色气泡 + "我"头像 + 时间
- [ ] 系统消息：居中灰色胶囊
- [ ] 时间分割线：首条必有；相邻消息间隔 ≥ 5 分钟再插一条（当天 `HH:mm`，昨天 `昨天 HH:mm`）
- [ ] 服务卡片渲染：icon + 标题 + 摘要 + 数据行 + footnote + action 按钮
- [ ] 餐食分析卡片：餐食标签 + 照片占位 + 食材标注（红/绿/黄）+ 点评
- [ ] AI 周报卡片：评分对比 + 亮点 + 勋章（如有）+ 下周目标
- [ ] 快捷回复横向滚动，按角色动态文案
- [ ] 空文本时发送按钮禁用，有内容时激活
- [ ] 键盘弹起输入栏跟随
- [ ] `getGroup.status` 非 `0` / `2` 的群：聊天页有输入栏，可发送
- [ ] `getGroup.status == 0` 或 `2` 的群：无输入栏，底部过期文案可点进商城

### 通知中心
- [ ] 通知卡片 / 行图标颜色按类型区分
- [ ] 标题 + 正文（独立页 2 行 / Tab 单行截断）+ 时间渲染正确
- [ ] 展示与点击路由取自消息 `body`；无路由不跳转，不进入会话
- [ ] 空状态展示

### 通用
- [ ] 所有颜色通过 roleTone / design token 映射
- [ ] 可点击区域 ≥ 44pt
