import Foundation
import Combine
import RongIMLibCore

// MARK: - 融云连接状态

/// 融云连接状态
enum RCConnectionStatus: Int {
    case connected = 0
    case connecting = 1
    case disconnected = 2
    case tokenIncorrect = 3

    var description: String {
        switch self {
        case .connected:      return "已连接"
        case .connecting:     return "连接中"
        case .disconnected:   return "未连接"
        case .tokenIncorrect: return "Token 错误"
        }
    }
}

// MARK: - Token 响应模型

/// `POST /v1/account/addRongImAccount` 返回的 data 字段
private struct RongCloudTokenResponse: Decodable {
    let token: String?
}

/// `GET /v1/account/getRongCloudConfig` 返回的 data 字段
private struct RongCloudConfigResponse: Decodable {
    let appKey: String?
}

private enum RongCloudConfigFetch {
    case key(String)
    case rejected
    case unreachable
}

// MARK: - 融云 SDK 管理器 (DAL)

/// 融云 SDK 封装管理器（基于 RongIMLibCore 5.x）
final class RongCloudManager {

    // MARK: - Singleton

    static let shared = RongCloudManager()

    // MARK: - Publishers

    /// 连接状态变化
    let connectionStatusPublisher = PassthroughSubject<RCConnectionStatus, Never>()
    /// 收到的新消息
    let messageReceivedPublisher = PassthroughSubject<ChatMessage, Never>()
    /// 远端会话列表同步完成
    let remoteConversationListDidSyncPublisher = PassthroughSubject<RCErrorCode, Never>()
    /// 多端会话同步完成（已读状态/新消息等）
    let conversationDidSyncPublisher = PassthroughSubject<Void, Never>()
    /// 消息发送成功（携带 conversationId，用于会话列表局部刷新）
    let messageSentPublisher = PassthroughSubject<String, Never>()

    // MARK: - Properties

    /// 是否已初始化
    private(set) var isInitialized: Bool = false
    /// 当前连接状态
    private(set) var connectionStatus: RCConnectionStatus = .disconnected
    /// 当前登录用户的融云 userId
    private(set) var currentUserId: String?

    /// 融云核心客户端
    private var client: RCCoreClient { RCCoreClient.shared() }

    /// 当前存储的融云 token（内存缓存）
    private(set) var currentToken: String?
    /// 系统 APNs deviceToken；SDK 尚未 init 时先暂存
    private var pendingDeviceToken: Data?
    /// 本进程实际初始化使用的 App Key。融云 SDK 整个进程只能 init 一次。
    private var initializedAppKey: String?
    /// 配置请求失败后用缓存 key 初始化，回到前台需要再向服务端核对。
    private var pendingConfigRefresh = false
    /// 用户主动登出后，忽略随后的 token 错误回调，避免又去要 Token。
    private var ignoreTokenRecovery = false
    /// 同一次连接里 token 错误只重新要一次。
    private var recoveringToken = false
    /// `connect` 递增，用来丢掉过期的 logout 回调。
    private var connectionGeneration = 0
    private var ensureTask: Task<Void, Never>?
    private let ensureLock = NSLock()
    /// 本进程已初始化后又拿到了另一个 App Key，或切换了 API 环境。参数是给用户看的说明。
    var onRequiresRelaunch: ((String) -> Void)?

    // MARK: - Token Storage Keys

    private static let tokenKey = "rc_im_token"
    private static let appKeyStorageKey = "rc_im_app_key"
    private static let tokenAppKeyStorageKey = "rc_im_token_app_key"
    private static let authAccessTokenKey = "auth_access_token"

    // MARK: - Initialization

    private init() {
        // 冷启动时从 UserDefaults 恢复 token
        currentToken = loadToken()
    }

    // MARK: - Public Methods

    /// 用 SDK 的真实连接状态覆盖本地标记。
    /// `connect` 的成功回调只走一次。被同一 userId 的其他端踢下线后，SDK 状态会变成 6，且不会自动重连。
    /// 本地如果一直留着 `.connected`，`ensureConnected` 会直接 return，之后 `onReceived` 不会再来。
    func applySDKConnectionStatus(rawValue: Int) {
        switch rawValue {
        case 0: // Connected
            connectionStatus = .connected
        case 10: // Connecting
            connectionStatus = .connecting
        case 6, 12, 14, 15, 16, 19:
            // 6 被其他端踢下线，12 已登出，14 连接超时，15 Token 无效，16 连接被断开，19 账号已销户
            connectionStatus = .disconnected
            if rawValue == 6 {
                print("[RongCloud] 同一 userId 的其他端在线，本机已被踢下线。新消息不会进入 onReceived")
            }
        default:
            break
        }
    }

    /// 登录成功、冷启动已登录、回到前台仍未连接时调用。同一时刻只跑一条链路。
    func ensureConnected() {
        ensureLock.lock()
        if ensureTask != nil {
            ensureLock.unlock()
            return
        }
        let task = Task { [weak self] in
            await self?.performEnsureConnected()
            self?.finishEnsure()
        }
        ensureTask = task
        ensureLock.unlock()
    }

    /// 登录页切换 API 环境。SDK 已初始化时无法更换 App Key，提示用户重新打开应用。
    func handleEnvironmentChanged() {
        guard isInitialized else { return }
        ignoreTokenRecovery = true
        connectionGeneration += 1
        clearToken()
        client.logout { _ in }
        requestRelaunch(message: "环境已切换，需要重新打开应用")
    }

    /// 初始化融云 SDK。一个进程只执行一次，必须在拿到非空 App Key 之后。
    /// - Parameter appKey: 融云应用 Key
    private func initialize(appKey: String) {
        guard !isInitialized else {
            print("[RongCloud] SDK already initialized")
            return
        }
        let key = appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            print("[RongCloud] initialize skipped: empty appKey")
            return
        }
        client.initWithAppKey(key, option: nil)
        setupConversationDelegate()
        registerCustomMessageTypes()
        RongCloudMessageDelegate.shared.register()
        isInitialized = true
        initializedAppKey = key
        saveAppKey(key)

        // 开启 SDK 控制台日志（Debug 级别）
        #if DEBUG
        RCFwLog.setRcDebugLogLevel(1)  // 1 = 开启 Debug 日志
        print("[RongCloud] SDK log level: verbose")
        #endif

        print("[RongCloud] SDK initialized with appKey: \(key.prefix(4))****")
        applyPendingDeviceTokenIfNeeded()
    }

    /// 将系统 APNs deviceToken 交给融云，用于 IM 离线推送。
    /// 须在 `initialize` 之后生效；若回调早于 init 则暂存，init 完成后再上报。
    func setDeviceTokenData(_ deviceToken: Data) {
        pendingDeviceToken = deviceToken
        applyPendingDeviceTokenIfNeeded()
    }

    private func applyPendingDeviceTokenIfNeeded() {
        guard isInitialized, let deviceToken = pendingDeviceToken else { return }
        client.setDeviceTokenData(deviceToken)
        print("[RongCloud] APNs deviceToken uploaded (\(deviceToken.count) bytes)")
    }

    /// 注册自定义消息类型（须在 SDK 初始化后、发送前调用）
    private func registerCustomMessageTypes() {
        client.registerMessageType(FileMessage.self)
        client.registerMessageType(VideoMessage.self)
        client.registerMessageType(SysNotifyMessage.self)
        client.registerMessageType(VipMessage.self)
        client.registerMessageType(ServiceCommentMessage.self)
        client.registerMessageType(CheckUserMessage.self)
        print("[RongCloud] Custom message types registered: AD:FileMsg, AD:VideoMsg, AD:SysNotify, AD:Vip, AD:ServiceComment, AD:CheckUserMsg")
    }

    /// 连接融云服务（连上后融云 SDK 内部自动维持/重连，App 侧无需干预）
    /// - Parameter token: 融云 Token（从服务端获取）
    private func connect(with token: String) {
        guard isInitialized, let appKey = initializedAppKey else {
            print("[RongCloud] Error: SDK not initialized")
            return
        }
        guard UserDefaults.standard.string(forKey: Self.authAccessTokenKey) != nil else {
            print("[RongCloud] connect skipped: no auth token")
            return
        }

        connectionGeneration += 1
        let generation = connectionGeneration
        ignoreTokenRecovery = false
        currentToken = token
        saveToken(token)
        saveTokenAppKey(appKey)

        connectionStatus = .connecting
        connectionStatusPublisher.send(.connecting)
        print("[RongCloud] Connecting...")

        client.connect(withToken: token, dbOpened: nil, success: { [weak self] userId in
            guard let self = self, generation == self.connectionGeneration else { return }
            self.recoveringToken = false
            self.currentUserId = userId
            self.connectionStatus = .connected
            self.connectionStatusPublisher.send(.connected)
            print("[RongCloud] ✓ Connected, userId=\(userId)")
            // 连接成功后同步服务端会话到本地，确保 getConversations 能查到最新数据
            self.syncConversationsFromServer()
        }, error: { [weak self] errorCode in
            guard let self = self, generation == self.connectionGeneration else { return }
            self.handleConnectionError(errorCode)
        })
    }

    /// 断开融云连接并清除用户 Token（登出时调用）。App Key 缓存保留。
    func disconnect() {
        ignoreTokenRecovery = true
        let generation = connectionGeneration
        client.logout { [weak self] _ in
            guard let self = self, generation == self.connectionGeneration else { return }
            self.currentUserId = nil
            self.currentToken = nil
            self.connectionStatus = .disconnected
            self.connectionStatusPublisher.send(.disconnected)
            self.clearToken()
            print("[RongCloud] Logged out, user token cleared")
        }
    }

    /// 获取群聊 + 单聊本地会话列表（异步）
    func getConversationList(completion: @escaping ([RCConversation]) -> Void) {
        client.getConversationList([
            NSNumber(value: RCConversationType.ConversationType_GROUP.rawValue),
            NSNumber(value: RCConversationType.ConversationType_PRIVATE.rawValue),
        ]) { conversationList in
            completion(conversationList ?? [])
        }
    }

    /// 通知中心：单聊 + 系统会话。
    /// 本地分页：`startTime=0` 从最新往历史翻，**不限制一周**；远端同步最多 1000 条（需开通 getRemoteConversationList）。
    func getPrivateConversationList(completion: @escaping ([RCConversation]) -> Void) {
        let types: [NSNumber] = [
            NSNumber(value: RCConversationType.ConversationType_PRIVATE.rawValue),
            NSNumber(value: RCConversationType.ConversationType_SYSTEM.rawValue),
        ]
        fetchConversationPages(types: types, startTime: 0, accumulated: []) { list in
            let privateCount = list.filter { $0.conversationType == .ConversationType_PRIVATE }.count
            let systemCount = list.filter { $0.conversationType == .ConversationType_SYSTEM }.count
            print("[RongCloud] getPrivateConversationList total=\(list.count) private=\(privateCount) system=\(systemCount)")
            for conv in list.prefix(20) {
                let typeStr = conv.conversationType == .ConversationType_SYSTEM ? "系统" : "单聊"
                print("[RongCloud]   \(typeStr) id=\(conv.targetId) unread=\(conv.unreadMessageCount) sentTime=\(conv.sentTime)")
            }
            completion(list)
        }
    }

    /// 从最新会话往历史翻页，直到不足一页。startTime=0 表示不按 7 天截断。
    private func fetchConversationPages(
        types: [NSNumber],
        startTime: Int64,
        accumulated: [RCConversation],
        completion: @escaping ([RCConversation]) -> Void
    ) {
        let pageSize: Int32 = 100
        client.getConversationList(types, count: pageSize, startTime: startTime) { [weak self] conversationList in
            let batch = conversationList ?? []
            let merged = accumulated + batch
            guard let self else {
                completion(merged)
                return
            }
            if batch.count < Int(pageSize) {
                completion(merged)
                return
            }
            let nextTime = batch.last?.sentTime ?? 0
            if nextTime <= 0 || nextTime == startTime {
                completion(merged)
                return
            }
            self.fetchConversationPages(
                types: types,
                startTime: nextTime,
                accumulated: merged,
                completion: completion
            )
        }
    }

    /// 批量按 ID 获取会话 (5.8.2+)，只返回存在的会话，不存在的不返回
    /// 内部分批查询，每批 100 个
    /// - Parameter targetIds: 会话 ID 列表
    /// - Parameter completion: 异步回调
    func getConversations(by targetIds: [String], completion: @escaping ([RCConversation]) -> Void) {
        getConversationsByIdBatch(targetIds: targetIds, completion: completion)
    }

    /// 按时间戳方式获取会话列表，startTime 为一周前，count=100
    /// 拉取后按 targetIds 过滤，不存在的不返回
    /// - Parameter targetIds: 会话 ID 列表
    /// - Parameter completion: 异步回调
    func getConversationsByTime(targetIds: [String], completion: @escaping ([RCConversation]) -> Void) {
        guard !targetIds.isEmpty else {
            completion([])
            return
        }
        let oneWeekAgoMs = Int64((Date().timeIntervalSince1970 - 7 * 24 * 60 * 60) * 1000)
        client.getConversationList(
            [NSNumber(value: RCConversationType.ConversationType_GROUP.rawValue),NSNumber(value: RCConversationType.ConversationType_PRIVATE.rawValue)],
            count: 100,
            startTime: oneWeekAgoMs
        ) { [weak self] conversationList in
            guard self != nil else { return }
            let list = conversationList ?? []
            print("[RongCloud] getConversationsByTime total=\(list.count)")
            for conv in list {
                let typeStr: String
                switch conv.conversationType {
                case .ConversationType_PRIVATE: typeStr = "单聊"
                case .ConversationType_GROUP:   typeStr = "群聊"
                default:                        typeStr = "其他(\(conv.conversationType.rawValue))"
                }
                print("[RongCloud]   conv id=\(conv.targetId), type=\(typeStr), unread=\(conv.unreadMessageCount)")
            }
            let filtered = list.filter { targetIds.contains($0.targetId) }
            print("[RongCloud] getConversationsByTime filtered=\(filtered.count)")
            completion(filtered)
        }
    }

    /// [保留] 原按 ID 分批查询逻辑，每批 10 个
    /// 当前未使用，后续如需切回可按需调用
    private func getConversationsByIdBatch(targetIds: [String], completion: @escaping ([RCConversation]) -> Void) {
        guard !targetIds.isEmpty else {
            completion([])
            return
        }
        let batchSize = 100
        let chunks = stride(from: 0, to: targetIds.count, by: batchSize).map {
            Array(targetIds[$0..<min($0 + batchSize, targetIds.count)])
        }

        var allResults: [RCConversation] = []
        let group = DispatchGroup()

        for chunk in chunks {
            let identifiers = chunk.map { id in
                RCConversationIdentifier(conversationIdentifier: .ConversationType_GROUP, targetId: id)
            }
            group.enter()
            client.getConversations(identifiers, success: { conversations in
//                print("+++++++++\(conversations.count)")
                allResults.append(contentsOf: conversations)
                group.leave()
            }, error: { [weak self] errorCode in
                self?.logError("getConversations batch", code: errorCode)
                group.leave()
            })
        }

        group.notify(queue: .main) {
            completion(allResults)
        }
    }

    /// 获取指定会话的历史消息（异步）— 仅查本地 DB
    func getMessages(
        conversationType: RCConversationType = .ConversationType_GROUP,
        targetId: String,
        oldestMessageId: Int = -1,
        count: Int = 20,
        completion: @escaping ([RCMessage]) -> Void
    ) {
        client.getHistoryMessages(
            conversationType,
            targetId: targetId,
            oldestMessageId: oldestMessageId,
            count: Int32(count)
        ) { messages in
            completion(messages ?? [])
        }
    }

    /// 拉取历史消息（融云推荐 API，使用 RCHistoryMessageOption）
    /// - Parameters:
    ///   - targetId: 会话 ID
    ///   - recordTime: 起始时间戳（毫秒），首次传 0
    ///   - count: 拉取数量
    ///   - order: 拉取顺序，默认降序（取比 recordTime 早的消息）
    /// - Returns: (消息列表, 下次翻页用的 timestamp, 是否还有更多)
    func getHistoryMessages(
        targetId: String,
        conversationType: RCConversationType = .ConversationType_GROUP,
        recordTime: Int64 = 0,
        count: Int = 20,
        order: RCHistoryMessageOrder = .desc
    ) async -> (messages: [RCMessage], timestamp: Int64, isRemaining: Bool) {
        let option = RCHistoryMessageOption()
        option.recordTime = recordTime
        option.count = count
        option.order = order
        let dateStr = Date(timeIntervalSince1970: TimeInterval(recordTime) / 1000)
        print("[RongCloud] getHistoryMessages -> type=\(conversationType.rawValue) targetId=\(targetId) recordTime=\(recordTime) (\(dateStr)) count=\(count)")
        return await withCheckedContinuation { continuation in
            client.getMessages(
                conversationType,
                targetId: targetId,
                option: option,
                complete: { messages, timestamp, isRemaining, code in
                    let list = messages ?? []
                    let actualIsRemaining = list.isEmpty ? false : isRemaining
                    print("[RongCloud] getHistoryMessages OK count=\(list.count) isRemaining=\(actualIsRemaining) timestamp=\(timestamp)")
                    if let first = list.first { print("[RongCloud]   first msgId=\(first.messageId) sentTime=\(first.sentTime)") }
                    if let last = list.last { print("[RongCloud]   last  msgId=\(last.messageId) sentTime=\(last.sentTime)") }
                    continuation.resume(returning: (list, timestamp, actualIsRemaining))
                },
                error: { errorCode in
                    print("[RongCloud] getHistoryMessages ERR code=\(errorCode.rawValue)")
                    continuation.resume(returning: ([], 0, false))
                }
            )
        }
    }

    /// 按消息 ID 查单条消息（异步）
    func getMessage(messageId: Int) async -> RCMessage? {
        await withCheckedContinuation { continuation in
            client.getMessage(messageId) { message in
                continuation.resume(returning: message)
            }
        }
    }

    /// 按服务端 messageUId 查单条。本地还没有这条时返回 nil。
    func getMessageByUId(_ messageUId: String) async -> RCMessage? {
        let uid = messageUId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty else { return nil }
        return await withCheckedContinuation { continuation in
            client.getMessageByUId(uid) { message in
                continuation.resume(returning: message)
            }
        }
    }

    /// 发送文本消息
    /// - Parameter senderUserInfo: 发送者信息（userId / name / portrait），由上层 BLL 传入
    func sendTextMessage(
        conversationType: RCConversationType,
        targetId: String,
        content: String,
        extra: String? = nil,
        senderUserInfo: RCUserInfo? = nil,
        completion: @escaping (RCMessage?, RCErrorCode) -> Void
    ) {
        let textMsg = RCTextMessage(content: content)
        textMsg.extra = extra
        if let senderInfo = senderUserInfo {
            textMsg.senderUserInfo = senderInfo
        }

        client.sendMessage(
            conversationType,
            targetId: targetId,
            content: textMsg,
            pushContent: nil,
            pushData: nil,
            attached: nil,
            success: { [weak self] messageId in
                guard let self = self else { return }
                print("[RongCloud] sendTextMessage ✓ messageId=\(messageId) → messageSentPublisher.send(\(targetId))")
                self.messageSentPublisher.send(targetId)
                self.client.getMessage(messageId) { message in
                    completion(message, .RC_SUCCESS)
                }
            },
            error: { [weak self] errorCode, _ in
                self?.logError("sendTextMessage", code: errorCode)
                completion(nil, errorCode)
            }
        )
    }

    /// 发送图片消息（图片已上传 OSS，`imageUrl` 写入 extra 并设置 `remoteUrl`）
    /// - Parameter senderUserInfo: 发送者信息（userId / name / portrait），由上层 BLL 传入
    func sendImageMessage(
        conversationType: RCConversationType,
        targetId: String,
        image: UIImage,
        imageUrl: String,
        extra: String? = nil,
        senderUserInfo: RCUserInfo? = nil,
        completion: @escaping (RCMessage?, RCErrorCode) -> Void
    ) {
        let imgMsg = RCImageMessage(image: image)
        imgMsg.remoteUrl = imageUrl
        imgMsg.extra = extra
        if let senderInfo = senderUserInfo {
            imgMsg.senderUserInfo = senderInfo
        }

        client.sendMessage(
            conversationType,
            targetId: targetId,
            content: imgMsg,
            pushContent: nil,
            pushData: nil,
            attached: nil,
            success: { [weak self] messageId in
                guard let self = self else { return }
                print("[RongCloud] sendImageMessage ✓ messageId=\(messageId) → messageSentPublisher.send(\(targetId))")
                self.messageSentPublisher.send(targetId)
                self.client.getMessage(messageId) { message in
                    completion(message, .RC_SUCCESS)
                }
            },
            error: { [weak self] errorCode, _ in
                self?.logError("sendImageMessage", code: errorCode)
                completion(nil, errorCode)
            }
        )
    }

    /// 发送已读回执
    func sendReadReceiptRequest(messageId: Int, completion: ((Bool) -> Void)? = nil) {
        client.getMessage(messageId) { [weak self] message in
            guard let self, let message else {
                completion?(false)
                return
            }
            self.client.sendReadReceiptRequest(message, success: {
                print("[RongCloud] sendReadReceiptRequest ✓ msgId=\(messageId)")
                completion?(true)
            }, error: { errorCode in
                print("[RongCloud] sendReadReceiptRequest ✗ msgId=\(messageId) code=\(errorCode.rawValue)")
                completion?(false)
            })
        }
    }

    /// 撤回消息（融云限制：仅自己发送的消息，60 分钟内）
    func recallMessage(messageId: Int, completion: @escaping (Bool) -> Void) {
        client.getMessage(messageId) { [weak self] message in
            guard let self, let message else {
                completion(false)
                return
            }
            self.client.recall(message, success: { msgId in
                print("[RongCloud] recallMessage ✓ messageId=\(msgId)")
                completion(true)
            }, error: { errorCode in
                print("[RongCloud] recallMessage ✗ messageId=\(messageId) code=\(errorCode.rawValue)")
                completion(false)
            })
        }
    }

    /// 下载媒体消息（语音），完成后 localPath 可用
    func logVoiceMessageMeta(messageId: Int) {
        guard messageId > 0 else { return }
        client.getMessage(messageId) { message in
            guard let message else {
                print("[Voice] meta messageId=\(messageId) message not found")
                return
            }
            if let voice = message.content as? RCHQVoiceMessage {
                VoicePlaybackLogger.logRongCloudVoiceMeta(
                    messageId: messageId,
                    objectName: message.objectName,
                    duration: Int(voice.duration),
                    format: voice.format,
                    sampleRate: voice.sampleRate,
                    channels: voice.numberOfChannels,
                    remoteUrl: voice.remoteUrl,
                    localPath: voice.localPath
                )
            } else {
                print(
                    "[Voice] meta messageId=\(messageId) objectName=\(message.objectName ?? "nil") "
                    + "contentType=\(type(of: message.content))"
                )
            }
        }
    }

    /// 下载媒体消息（语音），完成后 localPath 可用
    func downloadMediaMessage(_ messageId: Int, completion: @escaping (String?) -> Void) {
        client.getMessage(messageId) { [weak self] message in
            guard let self, let message else {
                print("[RongCloud] downloadMedia ✗ msgId=\(messageId) message not found")
                VoicePlaybackLogger.logDownloadResult(
                    messageId: messageId,
                    success: false,
                    localPath: nil,
                    error: "message not found"
                )
                completion(nil)
                return
            }

            if let voice = message.content as? RCHQVoiceMessage {
                VoicePlaybackLogger.logRongCloudVoiceMeta(
                    messageId: messageId,
                    objectName: message.objectName,
                    duration: Int(voice.duration),
                    format: voice.format,
                    sampleRate: voice.sampleRate,
                    channels: voice.numberOfChannels,
                    remoteUrl: voice.remoteUrl,
                    localPath: voice.localPath
                )
            } else {
                print(
                    "[Voice] meta messageId=\(messageId) objectName=\(message.objectName ?? "nil") "
                    + "contentType=\(type(of: message.content))"
                )
            }

            self.client.downloadMediaMessage(
                message,
                progressBlock: nil,
                successBlock: { localPath in
                    print("[RongCloud] downloadMedia ✓ msgId=\(messageId) path=\(localPath)")
                    VoicePlaybackLogger.logDownloadResult(
                        messageId: messageId,
                        success: true,
                        localPath: localPath
                    )
                    completion(localPath)
                },
                errorBlock: { errorCode in
                    print("[RongCloud] downloadMedia ✗ msgId=\(messageId) code=\(errorCode.rawValue)")
                    VoicePlaybackLogger.logDownloadResult(
                        messageId: messageId,
                        success: false,
                        localPath: nil,
                        error: "rongCloud code=\(errorCode.rawValue)"
                    )
                    completion(nil)
                },
                cancel: nil
            )
        }
    }

    /// 发送高清语音消息（语音已上传 OSS，`voiceUrl` 写入 extra 并设置 `remoteUrl`）
    func sendHQVoiceMessage(
        conversationType: RCConversationType,
        targetId: String,
        localPath: String,
        duration: Int,
        voiceUrl: String,
        extra: String? = nil,
        senderUserInfo: RCUserInfo? = nil,
        completion: @escaping (RCMessage?, RCErrorCode) -> Void
    ) {
        let msg = RCHQVoiceMessage(path: localPath, duration: duration)
        msg.remoteUrl = voiceUrl
        msg.extra = extra
        if let senderInfo = senderUserInfo {
            msg.senderUserInfo = senderInfo
        }
        client.sendMessage(
            conversationType,
            targetId: targetId,
            content: msg,
            pushContent: nil,
            pushData: nil,
            attached: nil,
            success: { [weak self] messageId in
                guard let self = self else { return }
                print("[RongCloud] sendHQVoiceMessage ✓ messageId=\(messageId) → messageSentPublisher.send(\(targetId))")
                self.messageSentPublisher.send(targetId)
                self.client.getMessage(messageId) { message in
                    completion(message, .RC_SUCCESS)
                }
            },
            error: { [weak self] errorCode, _ in
                self?.logError("sendHQVoiceMessage", code: errorCode)
                completion(nil, errorCode)
            }
        )
    }

    /// 发送文件消息（AD:FileMsg）
    func sendFileMessage(
        conversationType: RCConversationType,
        targetId: String,
        fileUrl: String,
        fileName: String,
        fileSize: String,
        fileSuffix: String,
        extra: String? = nil,
        senderUserInfo: RCUserInfo? = nil,
        pushContent: String? = nil,
        completion: @escaping (RCMessage?, RCErrorCode) -> Void
    ) {
        let msg = FileMessage()
        msg.fileUrl = fileUrl
        msg.fileName = fileName
        msg.fileSize = fileSize
        msg.fileSuffix = fileSuffix
        msg.extra = extra
        msg.lastMsgDisplayContent = "[文件]"
        if let senderInfo = senderUserInfo {
            msg.senderUserInfo = senderInfo
        }
        client.sendMessage(
            conversationType,
            targetId: targetId,
            content: msg,
            pushContent: pushContent,
            pushData: nil,
            attached: nil,
            success: { [weak self] messageId in
                guard let self = self else { return }
                print("[RongCloud] sendFileMessage ✓ messageId=\(messageId) → messageSentPublisher.send(\(targetId))")
                self.messageSentPublisher.send(targetId)
                self.client.getMessage(messageId) { message in
                    completion(message, .RC_SUCCESS)
                }
            },
            error: { [weak self] errorCode, _ in
                self?.logError("sendFileMessage", code: errorCode)
                completion(nil, errorCode)
            }
        )
    }

    /// 发送视频消息（AD:VideoMsg）
    func sendVideoMessage(
        conversationType: RCConversationType,
        targetId: String,
        videoUrl: String,
        videoName: String,
        videoTime: Int,
        videoCoverImg: String? = nil,
        extra: String? = nil,
        senderUserInfo: RCUserInfo? = nil,
        pushContent: String? = nil,
        completion: @escaping (RCMessage?, RCErrorCode) -> Void
    ) {
        let msg = VideoMessage()
        msg.videoUrl = videoUrl
        msg.videoName = videoName
        msg.videoTime = videoTime
        msg.videoCoverImg = videoCoverImg
        msg.extra = extra
        msg.videoSuffix = "mp4"
        msg.lastMsgDisplayContent = "[视频]"
        if let senderInfo = senderUserInfo {
            msg.senderUserInfo = senderInfo
        }
        client.sendMessage(
            conversationType,
            targetId: targetId,
            content: msg,
            pushContent: pushContent,
            pushData: nil,
            attached: nil,
            success: { [weak self] messageId in
                guard let self = self else { return }
                print("[RongCloud] sendVideoMessage ✓ messageId=\(messageId) → messageSentPublisher.send(\(targetId))")
                self.messageSentPublisher.send(targetId)
                self.client.getMessage(messageId) { message in
                    completion(message, .RC_SUCCESS)
                }
            },
            error: { [weak self] errorCode, _ in
                self?.logError("sendVideoMessage", code: errorCode)
                completion(nil, errorCode)
            }
        )
    }

    /// 发送套餐 / 系统通知消息（AD:SysNotify）
    func sendSysNotifyMessage(
        conversationType: RCConversationType,
        targetId: String,
        businessData: String,
        title: String,
        content: String,
        imageUrl: String? = nil,
        extra: String? = nil,
        senderUserInfo: RCUserInfo? = nil,
        pushContent: String? = nil,
        completion: @escaping (RCMessage?, RCErrorCode) -> Void
    ) {
        let msg = SysNotifyMessage()
        msg.businessData = businessData
        msg.title = title
        msg.content = content
        msg.imageUrl = imageUrl
        msg.extra = extra
        msg.urlKey = "SET_MEAL"
        msg.isShowUser = true
        msg.lastMsgDisplayContent = "[套餐]"
        if let senderInfo = senderUserInfo {
            msg.senderUserInfo = senderInfo
        }
        client.sendMessage(
            conversationType,
            targetId: targetId,
            content: msg,
            pushContent: pushContent,
            pushData: nil,
            attached: nil,
            success: { [weak self] messageId in
                guard let self = self else { return }
                print("[RongCloud] sendSysNotifyMessage ✓ messageId=\(messageId) → messageSentPublisher.send(\(targetId))")
                self.messageSentPublisher.send(targetId)
                self.client.getMessage(messageId) { message in
                    completion(message, .RC_SUCCESS)
                }
            },
            error: { [weak self] errorCode, _ in
                self?.logError("sendSysNotifyMessage", code: errorCode)
                completion(nil, errorCode)
            }
        )
    }

    /// 获取总未读消息数（异步）
    func getTotalUnreadCount(completion: @escaping (Int) -> Void) {
        client.getTotalUnreadCount { count in
            completion(Int(count))
        }
    }

    /// 清除会话未读数
    func clearGroupUnreadCount(for conversationId: String) {
        client.clearMessagesUnreadStatus(.ConversationType_GROUP, targetId: conversationId, completion: nil)
    }
    
    /// 清除会话未读数
    func clearUnreadCount(for conversationId: String, type: RCConversationType) {
        client.clearMessagesUnreadStatus(type, targetId: conversationId, completion: nil)
    }

    /// 将单条消息标记为已读（通知中心点击）
    func markMessageRead(messageId: Int) {
        guard messageId > 0 else { return }
        client.setMessageReceivedStatus(messageId, receivedStatus: .ReceivedStatus_READ) { success in
            print("[RongCloud] setMessageReceivedStatus READ msgId=\(messageId) success=\(success)")
        }
    }

    /// 清除会话未读数
    func clearPrivateUnreadCount(for conversationId: String) {
        clearUnreadCount(for: conversationId, type: .ConversationType_PRIVATE)
    }
    

    // MARK: - Private Methods

    /// 连接成功后拉取远端会话列表同步到本地
    /// 融云批量查询 API (`getConversations`) 只查本地数据，必须先同步远端
    private func syncConversationsFromServer() {
        client.getRemoteConversationList(success: {
            print("[RongCloud] getRemoteConversationList requested (wait remoteConversationListDidSync)")
        }, error: { [weak self] errorCode in
            self?.logError("Sync remote conversations", code: errorCode)
        })
    }

    private func finishEnsure() {
        ensureLock.lock()
        ensureTask = nil
        ensureLock.unlock()
    }

    private func performEnsureConnected() async {
        guard UserDefaults.standard.string(forKey: Self.authAccessTokenKey) != nil else {
            print("[RongCloud] ensureConnected skipped: no auth token")
            return
        }
        if connectionStatus == .connecting { return }
        if isInitialized, connectionStatus == .connected, !pendingConfigRefresh { return }

        ignoreTokenRecovery = false
        recoveringToken = false
        switch await fetchConfigWithRetry() {
        case .key(let appKey):
            await applyServerAppKey(appKey)
        case .unreachable:
            await reconnectWithoutConfig()
        case .rejected:
            print("[RongCloud] getRongCloudConfig rejected, stay disconnected")
        }
    }

    private func applyServerAppKey(_ appKey: String) async {
        pendingConfigRefresh = false
        saveAppKey(appKey)
        if isInitialized {
            guard initializedAppKey == appKey else {
                ignoreTokenRecovery = true
                connectionGeneration += 1
                clearToken()
                client.logout { _ in }
                requestRelaunch(message: "融云配置已变化，需要重新打开应用")
                return
            }
            await connectIfNeeded()
            return
        }
        initialize(appKey: appKey)
        await connectIfNeeded()
    }

    /// 配置接口没打到时，用上次成对保存的 key 和 token 恢复。
    private func reconnectWithoutConfig() async {
        if isInitialized {
            await connectIfNeeded()
            return
        }
        guard let appKey = loadAppKey(),
              let token = loadToken(),
              loadTokenAppKey() == appKey else {
            print("[RongCloud] config unreachable and no paired cache, stay disconnected")
            return
        }
        pendingConfigRefresh = true
        initialize(appKey: appKey)
        connect(with: token)
    }

    private func connectIfNeeded() async {
        guard isInitialized, connectionStatus != .connected, connectionStatus != .connecting else { return }
        if let token = loadToken(), loadTokenAppKey() == initializedAppKey {
            connect(with: token)
            return
        }
        clearToken()
        await fetchTokenWithRetry()
    }

    private func fetchConfigWithRetry() async -> RongCloudConfigFetch {
        let first = await fetchConfigOnce()
        if case .key = first { return first }
        print("[RongCloud] getRongCloudConfig → retrying in 2s...")
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        return await fetchConfigOnce()
    }

    private func fetchConfigOnce() async -> RongCloudConfigFetch {
        guard UserDefaults.standard.string(forKey: Self.authAccessTokenKey) != nil else {
            return .rejected
        }
        do {
            let response: APIResponse<RongCloudConfigResponse> = try await APIManager.shared
                .getAsync(
                    path: "/v1/account/getRongCloudConfig",
                    parameters: nil,
                    responseType: APIResponse<RongCloudConfigResponse>.self
                )
            guard response.isSuccess,
                  let appKey = response.data?.appKey?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !appKey.isEmpty else {
                print("[RongCloud] getRongCloudConfig ✗ code=\(response.code) msg=\(response.msg ?? "")")
                return .rejected
            }
            print("[RongCloud] getRongCloudConfig ✓ appKey=\(appKey.prefix(4))****")
            return .key(appKey)
        } catch {
            print("[RongCloud] getRongCloudConfig ✗ error: \(error.localizedDescription)")
            return .unreachable
        }
    }

    private func requestRelaunch(message: String) {
        print("[RongCloud] relaunch required: \(message)")
        let notify = onRequiresRelaunch
        DispatchQueue.main.async {
            notify?(message)
        }
    }

    /// 调后端获取 Token，失败重试 1 次
    private func fetchTokenWithRetry() async {
        print("[RongCloud] fetchToken → calling POST /v1/account/addRongImAccount")

        let token = await fetchTokenOnce()
        if let token = token {
            connect(with: token)
            return
        }

        // 重试
        print("[RongCloud] fetchToken → retrying in 2s...")
        try? await Task.sleep(nanoseconds: 2_000_000_000)

        let retryToken = await fetchTokenOnce()
        if let retryToken = retryToken {
            connect(with: retryToken)
        } else {
            print("[RongCloud] fetchToken → failed after retry, giving up")
        }
    }

    /// 单次请求 Token
    private func fetchTokenOnce() async -> String? {
        guard UserDefaults.standard.string(forKey: Self.authAccessTokenKey) != nil else {
            return nil
        }
        do {
            let response: APIResponse<RongCloudTokenResponse> = try await APIManager.shared
                .postAsync(
                    path: "/v1/account/addRongImAccount",
                    parameters: nil,
                    responseType: APIResponse<RongCloudTokenResponse>.self
                )

            guard response.isSuccess, let token = response.data?.token, !token.isEmpty else {
                print("[RongCloud] fetchTokenOnce ✗ code=\(response.code) msg=\(response.msg ?? "") data=\(response.data?.token ?? "nil")")
                return nil
            }

            print("[RongCloud] fetchTokenOnce ✓ token=\(token.prefix(8))…")
            return token
        } catch {
            print("[RongCloud] fetchTokenOnce ✗ error: \(error.localizedDescription)")
            return nil
        }
    }

    private func handleConnectionError(_ errorCode: RCErrorCode) {
        let desc = errorDescription(errorCode)
        switch errorCode {
        case .RC_CONN_TOKEN_INCORRECT, .RC_CONN_TOKEN_EXPIRE:
            connectionStatus = .tokenIncorrect
            print("[RongCloud] ✗ Connect failed: \(desc)")
            recoverFromTokenError()
        default:
            connectionStatus = .disconnected
            print("[RongCloud] ✗ Connect failed: \(desc) (SDK will auto-retry)")
        }
        connectionStatusPublisher.send(connectionStatus)
    }

    /// RCErrorCode → 可读错误描述
    private func errorDescription(_ code: RCErrorCode) -> String {
        switch code {
        case .RC_CONN_TOKEN_INCORRECT:  return "TOKEN_INCORRECT (31004)"
        case .RC_CONN_TOKEN_EXPIRE:     return "TOKEN_EXPIRE (31008)"
        case .RC_CONN_APP_BLOCKED_OR_DELETED: return "APP_BLOCKED_OR_DELETED (34001)"
        default:                        return "\(code) raw=\(code.rawValue)"
        }
    }

    /// 打印所有 callback 的完整错误信息
    private func logError(_ context: String, code: RCErrorCode) {
        print("[RongCloud] ✗ \(context) — \(errorDescription(code))")
    }

    // MARK: - Token Persistence

    /// Token 与当前 App Key 不匹配时丢掉本地 token，再向业务服务器要一次。只补一次。
    private func recoverFromTokenError() {
        guard !ignoreTokenRecovery, !recoveringToken else { return }
        recoveringToken = true
        clearToken()
        let generation = connectionGeneration
        client.logout { [weak self] _ in
            guard let self = self, generation == self.connectionGeneration else { return }
            self.currentUserId = nil
            self.currentToken = nil
            self.connectionStatus = .disconnected
            Task { await self.fetchTokenWithRetry() }
        }
    }

    private func saveToken(_ token: String) {
        UserDefaults.standard.set(token, forKey: Self.tokenKey)
    }

    private func loadToken() -> String? {
        let token = UserDefaults.standard.string(forKey: Self.tokenKey)
        if let token = token, !token.isEmpty {
            return token
        }
        return nil
    }

    private func clearToken() {
        UserDefaults.standard.removeObject(forKey: Self.tokenKey)
        UserDefaults.standard.removeObject(forKey: Self.tokenAppKeyStorageKey)
        currentToken = nil
    }

    private func saveAppKey(_ appKey: String) {
        UserDefaults.standard.set(appKey, forKey: Self.appKeyStorageKey)
    }

    private func loadAppKey() -> String? {
        let appKey = UserDefaults.standard.string(forKey: Self.appKeyStorageKey)
        if let appKey = appKey, !appKey.isEmpty {
            return appKey
        }
        return nil
    }

    private func saveTokenAppKey(_ appKey: String) {
        UserDefaults.standard.set(appKey, forKey: Self.tokenAppKeyStorageKey)
    }

    private func loadTokenAppKey() -> String? {
        let appKey = UserDefaults.standard.string(forKey: Self.tokenAppKeyStorageKey)
        if let appKey = appKey, !appKey.isEmpty {
            return appKey
        }
        return nil
    }

    // MARK: - RCConversationDelegate Bridge

    /// 内部 NSObject 桥接，因为 RCConversationDelegate 继承自 NSObjectProtocol
    private var conversationDelegateBridge: RongCloudConversationDelegateBridge?

    private func setupConversationDelegate() {
        let bridge = RongCloudConversationDelegateBridge(manager: self)
        conversationDelegateBridge = bridge
        client.setRCConversationDelegate(bridge)
    }
}

// MARK: - RCConversationDelegate Bridge

/// RCConversationDelegate 要求 NSObjectProtocol，用内部类桥接
private final class RongCloudConversationDelegateBridge: NSObject, RCConversationDelegate {
    private weak var manager: RongCloudManager?

    init(manager: RongCloudManager) {
        self.manager = manager
        super.init()
    }

    func conversationDidSync() {
        print("[RongCloud] conversationDidSync")
        manager?.conversationDidSyncPublisher.send()
    }

    func remoteConversationListDidSync(_ code: RCErrorCode) {
        print("[RongCloud] remoteConversationListDidSync code=\(code.rawValue)")
        manager?.remoteConversationListDidSyncPublisher.send(code)
    }
}
