import Foundation
import Combine
import AudioToolbox
import UserNotifications
import RongIMLibCore

/// 非离线 IM 提醒。未写入时声音、振动都视为开启。
enum MessageAlertSettings {
    private static let soundKey = "fd_im_alert_sound"
    private static let vibrationKey = "fd_im_alert_vibration"

    static var soundEnabled: Bool {
        get { stored(soundKey) }
        set { UserDefaults.standard.set(newValue, forKey: soundKey) }
    }

    static var vibrationEnabled: Bool {
        get { stored(vibrationKey) }
        set { UserDefaults.standard.set(newValue, forKey: vibrationKey) }
    }

    private static func stored(_ key: String) -> Bool {
        guard UserDefaults.standard.object(forKey: key) != nil else { return true }
        return UserDefaults.standard.bool(forKey: key)
    }
}

/// IM 业务服务 — 会话 / 消息 / 通知管理
///
/// 会话列表从融云 SDK + 后端 API 获取真实数据，无 fallback mock
final class IMService {

    static let shared = IMService()

    /// 保护 conversations / messagesStore / notifications / hasLoadedConversations（含融云回调线程）
    private let stateLock = NSLock()

    private var conversations: [Conversation] = []
    private var notifications: [AppNotification] = []
    /// 通知中心对应的融云单聊（与 notifications 同步）
    private var privateConversations: [Conversation] = []
    /// 通知中心当前展示的会话（单聊列表按 sentTime 最新的一条）
    private var notificationConversationId: String?
    private var notificationConversationType: RCConversationType = .ConversationType_PRIVATE
    private var messagesStore: [String: [ChatMessage]] = [:]

    private var cancellables = Set<AnyCancellable>()

    /// 通知中心拉取代数：较新的 load 完成后，丢弃过期结果，避免覆盖实时插入
    private var notificationsLoadGeneration = 0
    /// 当前正在看的会话。只在融云前台运行时用来压掉提示音和振动。
    private var foregroundConversationId: String?
    /// 本进程已经弹过横幅的消息。键是融云 `messageUId`。
    private var alertedMessageKeys = Set<String>()

    /// 是否已完成过会话列表加载，用于避免重复 HTTP 请求
    private var _hasLoadedConversations = false
    var hasLoadedConversations: Bool {
        withState { _hasLoadedConversations }
    }

    /// 会话已读状态变更（conversationId），用于会话列表局部刷新
    let conversationMarkedReadPublisher = PassthroughSubject<String, Never>()

    /// 团队对话 + 通知中心总未读数变更，用于消息 Tab 与桌面图标角标
    let totalUnreadCountDidChangePublisher = PassthroughSubject<Int, Never>()

    /// 通知中心列表已更新（实时新消息或重新拉取）
    let notificationsDidChangePublisher = PassthroughSubject<Void, Never>()

    private init() {
        // 订阅实时消息，按 conversationId 缓存
        RongCloudManager.shared.messageReceivedPublisher
            .sink { [weak self] msg in
                self?.onMessageReceived(msg)
            }
            .store(in: &cancellables)

        // IM 连接成功后主动加载会话列表，确保角标在 App 启动时即可用
        RongCloudManager.shared.connectionStatusPublisher
            .filter { $0 == .connected }
            .sink { [weak self] _ in
                guard let self else { return }
                let empty = self.withState { self.conversations.isEmpty }
                if empty {
                    Task { _ = await self.loadConversations() }
                }
            }
            .store(in: &cancellables)

        // 远端会话真正写入本地后，再拉通知中心（success 回调不等于已入库）
        RongCloudManager.shared.remoteConversationListDidSyncPublisher
            .sink { [weak self] code in
                print("[IMService] remoteConversationListDidSync code=\(code.rawValue), load notifications")
                Task {
                    _ = await self?.loadNotifications()
                    self?.publishNotificationsDidChange()
                }
            }
            .store(in: &cancellables)
    }


    private func withState<T>(_ body: () -> T) -> T {
        stateLock.lock()
        defer { stateLock.unlock() }
        return body()
    }

    private func withState(_ body: () -> Void) {
        stateLock.lock()
        defer { stateLock.unlock() }
        body()
    }

    private func onMessageReceived(_ msg: ChatMessage) {
        guard let convId = msg.conversationId else { return }
        withState {
            messagesStore[convId, default: []].append(msg)
        }
        print("[IMService] real-time message received for conv=\(convId) type=\(msg.conversationTypeRaw) isNotification=\(msg.isNotificationConversation)")
        alertIncomingMessage(msg)

        if msg.isNotificationConversation {
            ingestIncomingNotification(msg)
            Task {
                _ = await self.loadNotifications()
                self.publishNotificationsDidChange()
            }
            return
        }

        let known = withState {
            conversations.contains(where: { $0.id == convId })
        }
        Task {
            if known {
                _ = await updateConversation(id: convId)
            } else {
                print("[IMService] real-time message conv=\(convId) not in cache, reload conversations")
                _ = await loadConversations()
            }
        }
    }

    /// 单聊/系统消息先插入内存并立刻通知 UI，不等待历史拉取
    private func ingestIncomingNotification(_ msg: ChatMessage) {
        guard msg.role != .user, msg.type != .recall else { return }
        guard let noti = AppNotification.fromChatMessage(
            msg,
            conversationType: msg.rongConversationType,
            unread: true
        ) else {
            print("[通知中心-BLL] ingest skip 无法从实时消息解析出通知 id=\(msg.id)")
            return
        }
        withState {
            notifications.removeAll { $0.id == noti.id }
            notifications.insert(noti, at: 0)
        }
        print("[通知中心-BLL] ingest inserted id=\(noti.id) title=\(noti.title)")
        publishNotificationsDidChange()
    }

    func setForegroundConversation(_ id: String?) {
        let trimmed = id?.trimmingCharacters(in: .whitespacesAndNewlines)
        withState {
            foregroundConversationId = (trimmed?.isEmpty == false) ? trimmed : nil
        }
    }

    /// 融云长连接还在时的新消息提醒。同一条只弹一次。进程被杀掉后的 APNs 不走这里。
    private func alertIncomingMessage(_ msg: ChatMessage) {
        guard msg.role != .user, msg.type != .timeMarker, msg.type != .recall else { return }
        if msg.isOffLineReplay { return }
        if let sent = msg.sentTime, sent > 0 {
            let ageMs = Date().timeIntervalSince1970 * 1000 - Double(sent)
            if ageMs > 30_000 { return }
        }
        let keys = alertKeys(for: msg)
        let alreadyAlerted = withState { () -> Bool in
            if keys.contains(where: { alertedMessageKeys.contains($0) }) { return true }
            keys.forEach { alertedMessageKeys.insert($0) }
            return false
        }
        if alreadyAlerted { return }

        let soundOn = MessageAlertSettings.soundEnabled
        let vibrationOn = MessageAlertSettings.vibrationEnabled
        guard soundOn || vibrationOn else { return }

        // RCSDKRunningMode_Foreground = 1。融云用它区分前台和退到后台但仍在跑。
        let inForeground = RCCoreClient.shared().sdkRunningMode.rawValue == 1
        if inForeground {
            let viewingThisChat = withState { foregroundConversationId == msg.conversationId }
            if viewingThisChat { return }
        }
        postMessageBanner(msg, sound: soundOn, vibration: vibrationOn)
    }

    /// 补拉前后本地 id 会变。优先用服务端 `messageUId`，没有时用会话 + 发送时间。
    private func alertKeys(for msg: ChatMessage) -> [String] {
        var keys: [String] = []
        let uid = msg.messageUId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !uid.isEmpty { keys.append(uid) }
        if let sent = msg.sentTime, sent > 0 {
            let conversationId = msg.conversationId ?? ""
            keys.append("\(conversationId)|\(sent)|\(msg.type.rawValue)")
        }
        if keys.isEmpty { keys.append(msg.id) }
        return keys
    }

    /// 前台和退后台都走本地通知，标题和正文同一套。前台由 `willPresent` 把横幅画出来。
    private func postMessageBanner(_ msg: ChatMessage, sound: Bool, vibration: Bool) {
        let copy = bannerCopy(for: msg)
        guard !copy.body.isEmpty else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let status = settings.authorizationStatus
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            guard allowed else {
                if sound {
                    AudioServicesPlaySystemSound(1007)
                }
                if vibration {
                    AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = copy.title
            content.body = copy.body
            if sound {
                content.sound = .default
            }
            if let conversationId = msg.conversationId, !conversationId.isEmpty {
                content.threadIdentifier = conversationId
            }
            content.userInfo = self.bannerUserInfo(for: msg)
            let request = UNNotificationRequest(
                identifier: "im-alert-\(self.alertKeys(for: msg)[0])",
                content: content,
                trigger: nil
            )
            UNUserNotificationCenter.current().add(request)
            if vibration && !sound {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
        }
    }

    /// 系统提醒：标题是消息类型，描述是详情。普通聊天：标题是发送人，描述是内容。
    private func bannerCopy(for msg: ChatMessage) -> (title: String, body: String) {
        if let notice = noticeBannerCopy(for: msg) {
            return notice
        }
        let name = msg.senderName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (name.isEmpty ? "新消息" : name, chatBannerBody(for: msg))
    }

    /// 监测、订单这类卡片。标题取 `title`，描述取 `content` / `body`。
    private func noticeBannerCopy(for msg: ChatMessage) -> (title: String, body: String)? {
        if msg.type == .text {
            return jsonNoticeCopy(msg.text)
        }
        guard msg.type.isIMProtocolCard || msg.type.isCard else { return nil }
        let title = firstBannerText(
            msg.sysNotifyContent?.title,
            msg.vipContent?.title,
            msg.serviceCommentContent?.title,
            msg.checkUserContent?.title,
            msg.card?.title
        )
        let body = firstBannerText(
            plainNoticeBody(msg.sysNotifyContent?.content),
            plainNoticeBody(msg.vipContent?.content),
            plainNoticeBody(msg.serviceCommentContent?.content),
            plainNoticeBody(msg.checkUserContent?.content),
            msg.sysNotifyContent?.lastMsgDisplayContent,
            msg.vipContent?.lastMsgDisplayContent,
            msg.serviceCommentContent?.lastMsgDisplayContent,
            msg.checkUserContent?.lastMsgDisplayContent,
            msg.card?.summary
        )
        if let title, let body { return (title, body) }
        guard let payload = NotificationMessageMapper.payload(from: msg) else { return nil }
        let payloadTitle = payload.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let payloadBody = payload.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payloadTitle.isEmpty, !payloadBody.isEmpty else { return nil }
        return (payloadTitle, payloadBody)
    }

    /// 文本消息体本身是 `{title, body}` 时，按提醒弹窗展示，不当成一段聊天原文。
    private func jsonNoticeCopy(_ raw: String?) -> (title: String, body: String)? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let title = (obj["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let body = ((obj["body"] as? String) ?? (obj["content"] as? String))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty, !body.isEmpty else { return nil }
        return (title, body)
    }

    private func chatBannerBody(for msg: ChatMessage) -> String {
        switch msg.type {
        case .image: return "[图片]"
        case .voice: return "[语音]"
        case .file: return "[文件]"
        case .video: return "[视频]"
        default:
            return msg.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
    }

    private func plainNoticeBody(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return trimmed
        }
        let nested = ((obj["body"] as? String) ?? (obj["content"] as? String))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return nested.isEmpty ? nil : nested
    }

    private func firstBannerText(_ parts: String?...) -> String? {
        for part in parts {
            let trimmed = part?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        return nil
    }

    /// 本地横幅点击用。群消息只带会话；单聊/系统消息再带上已经解析出的 route。
    private func bannerUserInfo(for msg: ChatMessage) -> [String: Any] {
        var info: [String: Any] = [
            MessageBannerUserInfo.source: MessageBannerUserInfo.localSource,
            MessageBannerUserInfo.conversationType: NSNumber(value: msg.conversationTypeRaw)
        ]
        if let conversationId = msg.conversationId, !conversationId.isEmpty {
            info[MessageBannerUserInfo.conversationId] = conversationId
        }
        if msg.messageId > 0 {
            info[MessageBannerUserInfo.messageId] = NSNumber(value: msg.messageId)
        }
        let id = msg.id.trimmingCharacters(in: .whitespacesAndNewlines)
        if msg.messageId <= 0, !id.isEmpty, !id.hasPrefix("local-"), !id.hasPrefix("rm-") {
            info[MessageBannerUserInfo.messageUid] = id
        }
        if msg.isNotificationConversation,
           let route = NotificationMessageMapper.payload(from: msg)?.route?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !route.isEmpty {
            info[MessageBannerUserInfo.route] = route
        }
        return info
    }

    private func publishNotificationsDidChange() {
        notifyUnreadCountChanged()
        if Thread.isMainThread {
            notificationsDidChangePublisher.send()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.notificationsDidChangePublisher.send()
            }
        }
    }

    // MARK: - Conversations

    /// 测试方法：获取所有会话列表，打印会话 ID 和会话类型
    /// 与 loadConversations() 并行调用以验证数据
    func testFetchAllConversations() async {
        let list: [RCConversation] = await withCheckedContinuation { continuation in
            RongCloudManager.shared.getConversationList { conversations in
                continuation.resume(returning: conversations)
            }
        }
        print("[IMService] ===== 会话列表测试 =====")
        for conv in list {
            let typeStr: String
            switch conv.conversationType {
            case .ConversationType_PRIVATE: typeStr = "单聊"
            case .ConversationType_GROUP:   typeStr = "群聊"
            default:                        typeStr = "其他(\(conv.conversationType.rawValue))"
            }
            print("[IMService] conv id=\(conv.targetId), type=\(typeStr), unread=\(conv.unreadMessageCount)")
            Self.logRCConversationAvatar(conv)
        }
        print("[IMService] 共 \(list.count) 个会话")
    }

    /// `RCConversation` 本身没有头像属性。托管信息 `dataMgmtInfo.portraitUri` 才是会话头像，未开启托管时为 nil。
    private static func logRCConversationAvatar(_ rc: RCConversation) {
        let hostedName = rc.dataMgmtInfo?.name ?? "nil"
        let hostedPortrait = rc.dataMgmtInfo?.portraitUri ?? "nil"
        let senderPortrait = rc.latestMessage?.senderUserInfo?.portraitUri ?? "nil"
        print("[IMService] RCConversation targetId=\(rc.targetId) dataMgmtInfo.name=\(hostedName) dataMgmtInfo.portraitUri=\(hostedPortrait) latestMessage.senderUserInfo.portraitUri=\(senderPortrait)")
    }

    /// 两步合并加载会话列表：
    /// 1. `GET /v1/session/getGroup` 获取群组元数据
    /// 2. 用 groupId 列表调融云 `getConversations` 批量查询本地会话
    /// 3. 匹配上融云的在前展示（按 sentTime 倒序），未匹配的 GroupVO 在后展示
    func loadConversations() async -> [Conversation] {
        let isConnected = RongCloudManager.shared.connectionStatus == .connected

        // Step 1: 获取群组列表 → 构建 groupId → GroupVO 查找表
        let groupDict: [String: GroupVO]
        do {
            let response: GroupListResponse = try await APIManager.shared
                .getAsync(path: "/v1/session/getGroup", parameters: nil, responseType: GroupListResponse.self)
            if response.isSuccess, let data = response.data {
                var dict: [String: GroupVO] = [:]
                for g in data {
                    if let gid = g.groupId { dict[gid] = g }
                }
                groupDict = dict
            } else {
                return finishConversationsLoad()
            }
        } catch {
            return finishConversationsLoad()
        }
        guard !groupDict.isEmpty else {
            return finishConversationsLoad()
        }

        // Step 2: 提取 groupId 列表，批量查融云本地会话
        let groupIds = Array(groupDict.keys)
        if isConnected {
            let rcList: [RCConversation] = await withCheckedContinuation { continuation in
                RongCloudManager.shared.getConversations(by: groupIds) { list in
                    continuation.resume(returning: list)
                }
            }

            // Step 3: 匹配融云的在前展示，未匹配的在后
            // 按最后一条消息的服务端 sentTime 倒序（与 item 右上角时间一致，不用阅读/operationTime）
            let sortedRC = rcList.sorted { $0.sentTime > $1.sentTime }
            var matchedIds = Set<String>()

            // 匹配上融云的会话（RCConversation + GroupVO），在前展示
            var matchedList: [Conversation] = []
            for rc in sortedRC {
                Self.logRCConversationAvatar(rc)
                if let group = groupDict[rc.targetId] {
                    matchedList.append(Conversation.fromGroupVO(group, rc: rc))
                    matchedIds.insert(rc.targetId)
                } else {
                    // 融云有会话但群组 API 未返回 → fallback 元数据
                    matchedList.append(Conversation.fromRongCloud(rc))
                    matchedIds.insert(rc.targetId)
                }
            }

            // 未匹配上融云的 GroupVO（只有群组 API 数据，无融云会话），在后展示
            var unmatchedList: [Conversation] = []
            for (gid, group) in groupDict {
                if !matchedIds.contains(gid) {
                    unmatchedList.append(Conversation.fromGroupVO(group, rc: nil))
                }
            }

            let list = Conversation.sortedByLastMessage(matchedList + unmatchedList)
            return finishConversationsLoad(replacingWith: list)
        }

        return finishConversationsLoad()
    }

    private func finishConversationsLoad(replacingWith list: [Conversation]? = nil) -> [Conversation] {
        let snapshot = withState { () -> [Conversation] in
            if let list {
                conversations = list
            }
            _hasLoadedConversations = true
            return conversations
        }
        notifyUnreadCountChanged()
        return snapshot
    }

    func getConversations() -> [Conversation] {
        withState { conversations }
    }

    /// 消息 Tab 角标：团队对话未读 + 通知中心未读
    func totalUnreadCount() -> Int {
        withState {
            conversations.reduce(0) { $0 + $1.unread }
                + notifications.filter { $0.unread }.count
        }
    }

    /// 通知未读数
    func notiUnreadCount() -> Int {
        withState { notifications.filter { $0.unread }.count }
    }

    /// 通知订阅者总未读数已变更
    private func notifyUnreadCountChanged() {
        let send = { [weak self] in
            guard let self else { return }
            self.totalUnreadCountDidChangePublisher.send(self.totalUnreadCount())
        }
        if Thread.isMainThread {
            send()
        } else {
            DispatchQueue.main.async(execute: send)
        }
    }

    func markAsRead(_ conversationId: String) {
        withState {
            if let idx = conversations.firstIndex(where: { $0.id == conversationId }) {
                conversations[idx].unread = 0
            }
        }
        RongCloudManager.shared.clearGroupUnreadCount(for: conversationId)
        conversationMarkedReadPublisher.send(conversationId)
        notifyUnreadCountChanged()
    }

    /// 撤回消息，成功返回 true
    func recallMessage(_ messageId: Int) async -> Bool {
        await withCheckedContinuation { continuation in
            RongCloudManager.shared.recallMessage(messageId: messageId) { success in
                continuation.resume(returning: success)
            }
        }
    }

    /// 刷新指定群组的 `GET /v1/session/getGroup` 元数据（含 `status`），供聊天页判断是否只读
    /// - Returns: 更新后的 `Conversation`；接口失败或未找到该群时返回缓存中的会话或 nil
    func refreshGroupMetadata(conversationId: String) async -> Conversation? {
        let cached = withState { conversations.first(where: { $0.id == conversationId }) }

        do {
            let response: GroupListResponse = try await APIManager.shared
                .getAsync(path: "/v1/session/getGroup", parameters: nil, responseType: GroupListResponse.self)
            guard response.isSuccess, let data = response.data else {
                return cached
            }
            guard let group = data.first(where: { $0.groupId == conversationId }) else {
                return cached
            }

            let rcList: [RCConversation] = await withCheckedContinuation { continuation in
                RongCloudManager.shared.getConversations(by: [conversationId]) { list in
                    continuation.resume(returning: list)
                }
            }
            let rc = rcList.first
            let merged = Conversation.fromGroupVO(group, rc: rc)

            return withState { () -> Conversation in
                if let idx = conversations.firstIndex(where: { $0.id == conversationId }) {
                    conversations[idx] = merged
                    return conversations[idx]
                }
                return merged
            }
        } catch {
            print("[IMService] refreshGroupMetadata ✗ convId=\(conversationId) \(error.localizedDescription)")
            return cached
        }
    }

    /// `GET /v1/session/getGroupMembers` — 现网 `data` 为成员数组
    /// - Parameters:
    ///   - groupId: 必填，融云/第三方群 Id
    ///   - targetUserId: 可选；全量列表不传
    func fetchGroupMembers(groupId: String, targetUserId: Int64? = nil) async throws -> [ImSessionDetails] {
        var parameters: [String: Any] = ["groupId": groupId]
        if let targetUserId {
            parameters["targetUserId"] = targetUserId
        }
        let response: GroupMembersResponse = try await APIManager.shared.getAsync(
            path: "/v1/session/getGroupMembers",
            parameters: parameters,
            responseType: GroupMembersResponse.self
        )
        guard response.isSuccess else {
            throw APIError.businessError(code: 0, message: response.msg ?? "获取群成员失败")
        }
        return response.data ?? []
    }

    /// B方案：按 conversationId 从融云查单条 RCConversation，局部更新本地会话
    /// - Returns: 更新后的 Conversation；本地未找到该 id 返回 nil
    func updateConversation(id: String) async -> Conversation? {
        let lookup = withState { () -> (idx: Int, oldLastMsg: String, oldUnread: Int, snapshot: Conversation)? in
            guard let idx = conversations.firstIndex(where: { $0.id == id }) else { return nil }
            return (idx, conversations[idx].lastMessage, conversations[idx].unread, conversations[idx])
        }
        guard let lookup else {
            let ids = withState { conversations.map { $0.id } }
            print("[IMService] updateConversation ✗ convId=\(id) not found in local cache (count=\(ids.count), ids=\(ids))")
            return nil
        }

        guard RongCloudManager.shared.connectionStatus == .connected else {
            print("[IMService] updateConversation ✗ convId=\(id) RongCloud not connected, return cached")
            return lookup.snapshot
        }

        let rcList: [RCConversation] = await withCheckedContinuation { continuation in
            RongCloudManager.shared.getConversations(by: [id]) { list in
                print("[IMService] updateConversation convId=\(id) getConversations callback, count=\(list.count)")
                continuation.resume(returning: list)
            }
        }

        guard let rc = rcList.first else {
            print("[IMService] updateConversation ✗ convId=\(id) RCConversation not found in RongCloud, keep cached")
            return withState {
                conversations.first(where: { $0.id == id }) ?? lookup.snapshot
            }
        }

        // 只更新融云侧字段，不动后端元数据
        let lastMsg = Conversation.lastMessageText(from: rc.latestMessage)
        let newLastMsg = lastMsg.isEmpty ? "暂无消息" : lastMsg
        let newTime    = Conversation.formatRCTime(rc.sentTime)
        let newUnread  = Int(rc.unreadMessageCount)

        print("[IMService] updateConversation ✓ convId=\(id) lastMsg \"\(lookup.oldLastMsg.prefix(12))…\" → \"\(newLastMsg.prefix(12))…\" unread \(lookup.oldUnread)→\(newUnread) time=\(newTime) sentTime=\(rc.sentTime)")

        let updated = withState { () -> Conversation? in
            guard let idx = conversations.firstIndex(where: { $0.id == id }) else { return nil }
            conversations[idx].lastMessage = newLastMsg
            conversations[idx].lastMessageAt = rc.sentTime
            conversations[idx].lastTime   = newTime
            conversations[idx].unread     = newUnread
            conversations = Conversation.sortedByLastMessage(conversations)
            return conversations.first(where: { $0.id == id })
        }
        notifyUnreadCountChanged()
        return updated
    }

    func deleteConversation(_ conversationId: String) {
        withState {
            conversations.removeAll { $0.id == conversationId }
        }
        notifyUnreadCountChanged()
    }

    /// 登出时清除所有内存缓存
    func clear() {
        withState {
            conversations.removeAll()
            notifications.removeAll()
            privateConversations.removeAll()
            notificationConversationId = nil
            notificationConversationType = .ConversationType_PRIVATE
            messagesStore.removeAll()
            alertedMessageKeys.removeAll()
            _hasLoadedConversations = false
            notificationsLoadGeneration = 0
        }
        notifyUnreadCountChanged()
        print("[IMService] cleared")
    }

    // MARK: - Notifications

    /// 通知中心：单聊会话列表 → 取 sentTime 最新的一条 → 拉取该会话历史消息平铺展示
    func loadNotifications() async -> [AppNotification] {
        let isConnected = RongCloudManager.shared.connectionStatus == .connected
        guard isConnected else {
            return withState { notifications }
        }
        let generation = withState {
            notificationsLoadGeneration += 1
            return notificationsLoadGeneration
        }

        let rcList: [RCConversation] = await withCheckedContinuation { continuation in
            RongCloudManager.shared.getPrivateConversationList { list in
                continuation.resume(returning: list)
            }
        }
        let sorted = rcList.sorted { $0.sentTime > $1.sentTime }
        let mappedConv = sorted.map { Conversation.fromRongCloud($0) }
        guard let first = sorted.first else {
            print("[IMService] loadNotifications privateCount=0")
            return withState {
                guard generation == notificationsLoadGeneration else { return notifications }
                notifications = []
                privateConversations = mappedConv
                notificationConversationId = nil
                return notifications
            }
        }

        let (rcMessages, _, _) = await RongCloudManager.shared.getHistoryMessages(
            targetId: first.targetId,
            conversationType: first.conversationType,
            recordTime: 0,
            count: 50
        )
        // getHistoryMessages 默认降序（新→旧）；通知中心按时间倒序，保持该顺序
        let incoming = rcMessages.filter { rc in
            rc.messageDirection != .MessageDirection_SEND
                && !(rc.content is RCRecallNotificationMessage)
        }
        print("[通知中心-BLL] loadNotifications conv=\(first.targetId) type=\(first.conversationType.rawValue) history=\(rcMessages.count) incoming=\(incoming.count)")
        let mappedNoti = incoming.enumerated().compactMap { index, rc -> AppNotification? in
            let raw = Self.debugMessageBody(rc)
            let unread = Self.isMessageUnread(rc)
            print("[通知中心-BLL] raw[\(index)] objectName=\(rc.objectName ?? "nil") msgId=\(rc.messageId) sentTime=\(rc.sentTime) unread=\(unread) body=\(raw)")
            guard let noti = AppNotification.fromPrivateMessage(rc, unread: unread) else {
                print("[通知中心-BLL] skip[\(index)] 无法从 body 解析出通知")
                return nil
            }
            print("[通知中心-BLL] mapped[\(index)] title=\(noti.title) body=\(noti.body) tag=\(noti.tag) route=\(noti.route ?? "nil") unread=\(noti.unread)")
            return noti
        }
        print("[通知中心-BLL] loadNotifications mappedCount=\(mappedNoti.count)")

        return withState {
            guard generation == notificationsLoadGeneration else {
                print("[通知中心-BLL] loadNotifications stale generation=\(generation) current=\(notificationsLoadGeneration), keep memory")
                return notifications
            }
            notifications = mappedNoti
            privateConversations = mappedConv
            notificationConversationId = first.targetId
            notificationConversationType = first.conversationType
            return notifications
        }
    }

    func getNotifications() -> [AppNotification] {
        withState { notifications }
    }

    func privateConversation(id: String) -> Conversation? {
        withState { privateConversations.first { $0.id == id } }
    }

    func markNotificationsRead() {
        withState {
            for i in notifications.indices { notifications[i].unread = false }
        }
        notifyUnreadCountChanged()
    }

    func markNotificationRead(_ id: String) {
        let messageId: Int = withState {
            guard let idx = notifications.firstIndex(where: { $0.id == id }) else { return -1 }
            notifications[idx].unread = false
            return notifications[idx].rongMessageId
        }
        print("[通知中心-BLL] markNotificationRead id=\(id) messageId=\(messageId)")
        RongCloudManager.shared.markMessageRead(messageId: messageId)
        notifyUnreadCountChanged()
    }

    /// 横幅打开了某条通知的目标页。内存里有这条就去掉未读，并写回融云已读。
    func markBannerMessageRead(messageId: Int) {
        guard messageId > 0 else { return }
        let changed: Bool = withState {
            var didChange = false
            for index in notifications.indices where notifications[index].rongMessageId == messageId && notifications[index].unread {
                notifications[index].unread = false
                didChange = true
            }
            return didChange
        }
        RongCloudManager.shared.markMessageRead(messageId: messageId)
        if changed {
            notifyUnreadCountChanged()
        }
    }

    private static func isMessageUnread(_ rc: RCMessage) -> Bool {
        guard rc.messageDirection == .MessageDirection_RECEIVE else { return false }
        return (rc.receivedStatus.rawValue & RCReceivedStatus.ReceivedStatus_READ.rawValue) == 0
    }

    func markPrivateAsRead(_ conversationId: String) {
        let type: RCConversationType = withState {
            for i in notifications.indices where notifications[i].conversationId == conversationId {
                notifications[i].unread = false
            }
            if let idx = privateConversations.firstIndex(where: { $0.id == conversationId }) {
                privateConversations[idx].unread = 0
            }
            return notifications.first(where: { $0.conversationId == conversationId })?.rongConversationType
                ?? notificationConversationType
        }
        RongCloudManager.shared.clearUnreadCount(for: conversationId, type: type)
        notifyUnreadCountChanged()
    }

    private static func debugMessageBody(_ rc: RCMessage) -> String {
        if let text = rc.content as? RCTextMessage {
            return "RCText extra=\(text.extra ?? "nil") content=\(text.content ?? "")"
        }
        if let data = rc.content?.encode(),
           let json = String(data: data, encoding: .utf8),
           !json.isEmpty {
            return json
        }
        if let extra = rc.content?.extra, !extra.isEmpty {
            return "extra=\(extra)"
        }
        return "objectName=\(rc.objectName ?? "nil") content=\(String(describing: rc.content))"
    }

    // MARK: - Messages

    /// 异步加载历史消息（直接走融云推荐 API，消息正常入库 messageId 可靠）
    /// - Returns: (消息列表, 下次翻页用的 timestamp, 是否还有更多远端消息)
    func loadMessages(
        conversationId: String,
        conversationType: RCConversationType = .ConversationType_GROUP
    ) async -> (messages: [ChatMessage], timestamp: Int64, isRemaining: Bool) {
        let (rcMessages, timestamp, isRemaining) = await RongCloudManager.shared.getHistoryMessages(
            targetId: conversationId,
            conversationType: conversationType,
            recordTime: 0,
            count: 20
        )
        sendReadReceiptsIfNeeded(rcMessages)
        let chatMessages = rcMessages.map { ChatMessage.fromRongCloud(rcMessage: $0) }.reversed()
        let sorted = Array(chatMessages)
        if !sorted.isEmpty {
            withState { messagesStore[conversationId] = sorted }
        }
        print("[IMService] loadMessages conv=\(conversationId) count=\(sorted.count) timestamp=\(timestamp) isRemaining=\(isRemaining)")
        for msg in rcMessages {
            let objectName = msg.objectName ?? "?"
            let uid = msg.messageUId ?? "nil"
            let body = ChatMessage.rawContentJSON(from: msg.content)
            print("[RongCloud][raw] loadMessages objectName=\(objectName) uid=\(uid) msgId=\(msg.messageId) sentTime=\(msg.sentTime) body=\(body)")
        }
        return (sorted, timestamp, isRemaining)
    }

    /// 加载更早的历史消息（用上次返回的 timestamp 翻页）
    /// - Parameter timestamp: 上次 getHistoryMessages 回调返回的翻页游标
    /// - Returns: (消息列表, 新的 timestamp, 是否还有更多)
    func loadOlderMessages(
        conversationId: String,
        timestamp: Int64,
        conversationType: RCConversationType = .ConversationType_GROUP
    ) async -> (messages: [ChatMessage], timestamp: Int64, isRemaining: Bool) {
        print("[IMService] loadOlderMessages conv=\(conversationId) timestamp=\(timestamp)")

        let (rcMessages, newTimestamp, isRemaining) = await RongCloudManager.shared.getHistoryMessages(
            targetId: conversationId,
            conversationType: conversationType,
            recordTime: timestamp,
            count: 20
        )
        sendReadReceiptsIfNeeded(rcMessages)
        let older = rcMessages.map { ChatMessage.fromRongCloud(rcMessage: $0) }.reversed()
        let sorted = Array(older)
        if !sorted.isEmpty {
            withState {
                messagesStore[conversationId] = sorted + (messagesStore[conversationId] ?? [])
            }
        }
        print("[IMService] loadOlderMessages conv=\(conversationId) count=\(sorted.count) newTimestamp=\(newTimestamp) isRemaining=\(isRemaining)")
        return (sorted, newTimestamp, isRemaining)
    }

    /// 同步获取缓存消息
    func getMessages(conversationId: String) -> [ChatMessage] {
        withState { messagesStore[conversationId] ?? [] }
    }

    /// 发送文本消息（通过融云 SDK）
    func sendMessage(_ text: String, conversationId: String,
                     conversationType: RCConversationType = .ConversationType_GROUP,
                     replyMessage: ReplyMessage? = nil) async -> ChatMessage? {
        let senderInfo = makeSenderUserInfo()
        let extra = replyMessage.flatMap { ReplyMessage.toExtraJSON($0) }
        let result: (RCMessage?, RCErrorCode) = await withCheckedContinuation { continuation in
            RongCloudManager.shared.sendTextMessage(
                conversationType: conversationType,
                targetId: conversationId,
                content: RongEmoji.emojiToSymbol(text),
                extra: extra,
                senderUserInfo: senderInfo
            ) { message, errorCode in
                continuation.resume(returning: (message, errorCode))
            }
        }
        if let rcMsg = result.0 {
            let chatMsg = ChatMessage.fromRongCloud(rcMessage: rcMsg)
            withState { messagesStore[conversationId, default: []].append(chatMsg) }
            return chatMsg
        } else {
            print("[IMService] sendMessage ✗ errorCode=\(result.1.rawValue)")
            return nil
        }
    }

    /// 发送图片消息（图片已上传 OSS，`imageUrl` 写入 extra）
    func sendImage(_ image: UIImage, imageUrl: String, conversationId: String,
                   conversationType: RCConversationType = .ConversationType_GROUP,
                   replyMessage: ReplyMessage? = nil) async -> ChatMessage? {
        let senderInfo = makeSenderUserInfo()
        let extra = ExtraPayload.buildJSON(replyMessage: replyMessage, imageUrl: imageUrl)
        let result: (RCMessage?, RCErrorCode) = await withCheckedContinuation { continuation in
            RongCloudManager.shared.sendImageMessage(
                conversationType: conversationType,
                targetId: conversationId,
                image: image,
                imageUrl: imageUrl,
                extra: extra,
                senderUserInfo: senderInfo
            ) { message, errorCode in
                continuation.resume(returning: (message, errorCode))
            }
        }
        if let rcMsg = result.0 {
            let chatMsg = ChatMessage.fromRongCloud(rcMessage: rcMsg)
            withState { messagesStore[conversationId, default: []].append(chatMsg) }
            return chatMsg
        } else {
            print("[IMService] sendImage ✗ errorCode=\(result.1.rawValue)")
            return nil
        }
    }

    /// 发送文件消息（AD:FileMsg）
    func sendFile(fileUrl: String, fileName: String, fileSize: String,
                  fileSuffix: String, conversationId: String,
                  conversationType: RCConversationType = .ConversationType_GROUP,
                  replyMessage: ReplyMessage? = nil) async -> ChatMessage? {
        let senderInfo = makeSenderUserInfo()
        let pushContent = "\(senderInfo.name):[文件]"
        let extra = replyMessage.flatMap { ReplyMessage.toExtraJSON($0) }
        let result: (RCMessage?, RCErrorCode) = await withCheckedContinuation { continuation in
            RongCloudManager.shared.sendFileMessage(
                conversationType: conversationType,
                targetId: conversationId,
                fileUrl: fileUrl,
                fileName: fileName,
                fileSize: fileSize,
                fileSuffix: fileSuffix,
                extra: extra,
                senderUserInfo: senderInfo,
                pushContent: pushContent
            ) { message, errorCode in
                continuation.resume(returning: (message, errorCode))
            }
        }
        if let rcMsg = result.0 {
            let chatMsg = ChatMessage.fromRongCloud(rcMessage: rcMsg)
            withState { messagesStore[conversationId, default: []].append(chatMsg) }
            return chatMsg
        } else {
            print("[IMService] sendFile ✗ errorCode=\(result.1.rawValue)")
            return nil
        }
    }

    /// 发送视频消息（AD:VideoMsg）
    func sendVideo(videoUrl: String, videoName: String, videoTime: Int,
                   videoCoverImg: String? = nil, conversationId: String,
                   replyMessage: ReplyMessage? = nil) async -> ChatMessage? {
        let senderInfo = makeSenderUserInfo()
        let pushContent = "\(senderInfo.name):[视频]"
        let extra = replyMessage.flatMap { ReplyMessage.toExtraJSON($0) }
        let result: (RCMessage?, RCErrorCode) = await withCheckedContinuation { continuation in
            RongCloudManager.shared.sendVideoMessage(
                conversationType: .ConversationType_GROUP,
                targetId: conversationId,
                videoUrl: videoUrl,
                videoName: videoName,
                videoTime: videoTime,
                videoCoverImg: videoCoverImg,
                extra: extra,
                senderUserInfo: senderInfo,
                pushContent: pushContent
            ) { message, errorCode in
                continuation.resume(returning: (message, errorCode))
            }
        }
        if let rcMsg = result.0 {
            let chatMsg = ChatMessage.fromRongCloud(rcMessage: rcMsg)
            withState { messagesStore[conversationId, default: []].append(chatMsg) }
            return chatMsg
        } else {
            print("[IMService] sendVideo ✗ errorCode=\(result.1.rawValue)")
            return nil
        }
    }

    /// 发送套餐消息（AD:SysNotify）
    func sendSysNotify(businessData: String, title: String, content: String,
                       imageUrl: String? = nil, conversationId: String,
                       replyMessage: ReplyMessage? = nil) async -> ChatMessage? {
        let senderInfo = makeSenderUserInfo()
        let pushContent = "\(senderInfo.name):[套餐]"
        let extra = replyMessage.flatMap { ReplyMessage.toExtraJSON($0) }
        let result: (RCMessage?, RCErrorCode) = await withCheckedContinuation { continuation in
            RongCloudManager.shared.sendSysNotifyMessage(
                conversationType: .ConversationType_GROUP,
                targetId: conversationId,
                businessData: businessData,
                title: title,
                content: content,
                imageUrl: imageUrl,
                extra: extra,
                senderUserInfo: senderInfo,
                pushContent: pushContent
            ) { message, errorCode in
                continuation.resume(returning: (message, errorCode))
            }
        }
        if let rcMsg = result.0 {
            let chatMsg = ChatMessage.fromRongCloud(rcMessage: rcMsg)
            withState { messagesStore[conversationId, default: []].append(chatMsg) }
            return chatMsg
        } else {
            print("[IMService] sendSysNotify ✗ errorCode=\(result.1.rawValue)")
            return nil
        }
    }

    /// 发送语音消息（语音已上传 OSS，`voiceUrl` 写入 extra）
    func sendVoice(localPath: String, duration: Int, voiceUrl: String, conversationId: String,
                   conversationType: RCConversationType = .ConversationType_GROUP,
                   replyMessage: ReplyMessage? = nil) async -> ChatMessage? {
        let senderInfo = makeSenderUserInfo()
        let extra = ExtraPayload.buildJSON(replyMessage: replyMessage, voiceUrl: voiceUrl)
        let result: (RCMessage?, RCErrorCode) = await withCheckedContinuation { continuation in
            RongCloudManager.shared.sendHQVoiceMessage(
                conversationType: conversationType,
                targetId: conversationId,
                localPath: localPath,
                duration: duration,
                voiceUrl: voiceUrl,
                extra: extra,
                senderUserInfo: senderInfo
            ) { message, errorCode in
                continuation.resume(returning: (message, errorCode))
            }
        }
        if let rcMsg = result.0 {
            let chatMsg = ChatMessage.fromRongCloud(rcMessage: rcMsg)
            withState { messagesStore[conversationId, default: []].append(chatMsg) }
            return chatMsg
        } else {
            print("[IMService] sendVoice ✗ errorCode=\(result.1.rawValue)")
            return nil
        }
    }

    /// 给需要回执且尚未发送的消息发已读回执
    private func sendReadReceiptsIfNeeded(_ messages: [RCMessage]) {
        for msg in messages {
            guard msg.messageDirection == .MessageDirection_RECEIVE else { continue }
            guard let receipt = msg.readReceiptInfo, receipt.isReceiptRequestMessage, !receipt.hasRespond else { continue }
            RongCloudManager.shared.sendReadReceiptRequest(messageId: msg.messageId)
        }
    }

    // MARK: - Helpers

    /// 构建融云发送者信息。新消息写入当时的昵称，没有昵称再用姓名。已发出的消息不回写。
    private func makeSenderUserInfo() -> RCUserInfo {
        let user = UserManager.shared.currentUser
        let nickname = user?.nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = nickname.isEmpty ? (user?.chineseName ?? user?.surname ?? "") : nickname
        return RCUserInfo(
            userId: user?.id ?? "",
            name: name,
            portrait: user?.imageUrl ?? ""
        )
    }
}

// MARK: - 消息横幅点击

enum MessageBannerUserInfo {
    static let source = "fd_banner_source"
    static let localSource = "local"
    static let conversationId = "fd_conversation_id"
    static let conversationType = "fd_conversation_type"
    static let messageId = "fd_message_id"
    static let messageUid = "fd_message_uid"
    static let route = "fd_route"
}

/// 点击系统横幅后打开对应页面。在线和离线走同一个入口。
final class MessageBannerNavigator {

    static let shared = MessageBannerNavigator()

    private let lock = NSLock()
    private var mainReady = false
    private var pending: BannerTap?
    private var handledIds = Set<String>()
    private var seenIds = Set<String>()

    private init() {}

    func handle(_ response: UNNotificationResponse) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let identifier = response.notification.request.identifier
        let userInfo = response.notification.request.content.userInfo

        lock.lock()
        let duplicate = seenIds.contains(identifier)
        if !duplicate {
            seenIds.insert(identifier)
        }
        lock.unlock()
        guard !duplicate else { return }

        RCCoreClient.shared().recordLocalNotificationResponseEvent(userInfo)
        guard let tap = BannerTap.make(identifier: identifier, userInfo: userInfo) else { return }

        lock.lock()
        if handledIds.contains(identifier) || pending?.identifier == identifier {
            lock.unlock()
            return
        }
        if mainReady {
            handledIds.insert(identifier)
            lock.unlock()
            open(tap)
        } else {
            pending = tap
            lock.unlock()
        }
    }

    /// 闪屏结束、主界面已经放上之后再跳。未登录只把这次点击丢掉。
    func noteMainInterfaceReady() {
        lock.lock()
        mainReady = true
        let tap = pending
        pending = nil
        if let tap {
            handledIds.insert(tap.identifier)
        }
        lock.unlock()
        if let tap {
            // 等主界面的交叉溶解结束，再 push，避免和换 root 抢动画。
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                self?.open(tap)
            }
        }
    }

    private func open(_ tap: BannerTap) {
        Task { await self.perform(tap) }
    }

    private func perform(_ tap: BannerTap) async {
        guard UserDefaults.standard.string(forKey: "auth_access_token") != nil else { return }

        if tap.isGroup {
            if tap.isRemote {
                _ = await waitUntilConnected()
            }
            let conversationId = tap.conversationId
            guard !conversationId.isEmpty else {
                await showNotificationCenter()
                return
            }
            await MainActor.run {
                Router.shared.push("/conversations/:id", params: ["id": conversationId])
            }
            return
        }

        var route = tap.route
        var messageId = tap.messageId
        if route.isEmpty, !tap.messageUid.isEmpty {
            _ = await waitUntilConnected()
            if let message = await loadMessage(uid: tap.messageUid) {
                if messageId <= 0 {
                    messageId = message.messageId
                }
                route = NotificationMessageMapper.payload(from: message)?.route ?? ""
            }
        }

        let routeToOpen = route.trimmingCharacters(in: .whitespacesAndNewlines)
        await MainActor.run {
            if routeToOpen.isEmpty {
                Router.shared.push("/notifications")
                return
            }
            if messageId > 0 {
                IMService.shared.markBannerMessageRead(messageId: messageId)
            } else if !tap.messageUid.isEmpty {
                self.markReadWhenStored(uid: tap.messageUid)
            }
            NotificationMessageMapper.openRoute(routeToOpen, from: nil)
        }
    }

    private func showNotificationCenter() async {
        await MainActor.run {
            Router.shared.push("/notifications")
        }
    }

    /// 离线推送当时消息还没入库。连上并取到本地 id 后再标已读。
    private func markReadWhenStored(uid: String) {
        Task {
            _ = await waitUntilConnected()
            guard RongCloudManager.shared.isInitialized,
                  let message = await RongCloudManager.shared.getMessageByUId(uid),
                  message.messageId > 0 else { return }
            await MainActor.run {
                IMService.shared.markBannerMessageRead(messageId: message.messageId)
            }
        }
    }

    private func waitUntilConnected(timeout: TimeInterval = 8) async -> Bool {
        if RongCloudManager.shared.connectionStatus == .connected { return true }
        RongCloudManager.shared.ensureConnected()
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if RongCloudManager.shared.connectionStatus == .connected { return true }
            if RongCloudManager.shared.connectionStatus == .tokenIncorrect { return false }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return RongCloudManager.shared.connectionStatus == .connected
    }

    private func loadMessage(uid: String) async -> RCMessage? {
        guard RongCloudManager.shared.isInitialized else { return nil }
        for attempt in 0..<8 {
            if let message = await RongCloudManager.shared.getMessageByUId(uid) {
                return message
            }
            if attempt == 7 { break }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        return nil
    }
}

private struct BannerTap {
    let identifier: String
    let isRemote: Bool
    let isGroup: Bool
    let conversationId: String
    let messageId: Int
    let messageUid: String
    let route: String

    static func make(identifier: String, userInfo: [AnyHashable: Any]) -> BannerTap? {
        if (userInfo[MessageBannerUserInfo.source] as? String) == MessageBannerUserInfo.localSource {
            let typeRaw = intValue(userInfo[MessageBannerUserInfo.conversationType])
            let type = RCConversationType(rawValue: UInt(typeRaw)) ?? .ConversationType_PRIVATE
            let isGroup = type == .ConversationType_GROUP
            return BannerTap(
                identifier: identifier,
                isRemote: false,
                isGroup: isGroup,
                conversationId: string(userInfo[MessageBannerUserInfo.conversationId]),
                messageId: intValue(userInfo[MessageBannerUserInfo.messageId]),
                messageUid: string(userInfo[MessageBannerUserInfo.messageUid]),
                route: isGroup ? "" : string(userInfo[MessageBannerUserInfo.route])
            )
        }

        guard let rc = dictionary(userInfo["rc"]) else { return nil }
        let cType = string(rc["cType"]).uppercased()
        let isGroup = cType == "GRP"
        let conversationId = isGroup ? string(rc["tId"]) : string(rc["fId"])
        return BannerTap(
            identifier: identifier,
            isRemote: true,
            isGroup: isGroup,
            conversationId: conversationId,
            messageId: 0,
            messageUid: string(rc["id"]),
            route: isGroup ? "" : pushRoute(userInfo)
        )
    }

    private static func pushRoute(_ userInfo: [AnyHashable: Any]) -> String {
        if let appData = userInfo["appData"] as? String, let route = route(from: appData) {
            return route
        }
        guard RongCloudManager.shared.isInitialized,
              let extra = RCCoreClient.shared().getPushExtra(fromRemoteNotification: userInfo) else {
            return ""
        }
        for key in ["route", "url", "urlKey", "pageUrl"] {
            if let route = route(from: string(extra[key])) {
                return route
            }
        }
        if let nested = extra["appData"] as? String, let route = route(from: nested) {
            return route
        }
        return ""
    }

    private static func route(from raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix(FundePageURL.h5Prefix)
            || trimmed.hasPrefix(FundePageURL.appPrefix)
            || trimmed.hasPrefix("/") {
            return trimmed
        }
        guard let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        let source = dictionary(object) ?? [:]
        for key in ["route", "url", "urlKey", "pageUrl"] {
            let value = string(source[key])
            if !value.isEmpty { return value }
        }
        return nil
    }

    private static func dictionary(_ value: Any?) -> [String: Any]? {
        if let dict = value as? [String: Any] { return dict }
        guard let dict = value as? [AnyHashable: Any] else { return nil }
        var mapped: [String: Any] = [:]
        for (key, item) in dict {
            guard let key = key as? String else { continue }
            mapped[key] = item
        }
        return mapped
    }

    private static func string(_ value: Any?) -> String {
        if let text = value as? String {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        return ""
    }

    private static func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let number = value as? Int { return number }
        if let text = value as? String { return Int(text) ?? 0 }
        return 0
    }
}
