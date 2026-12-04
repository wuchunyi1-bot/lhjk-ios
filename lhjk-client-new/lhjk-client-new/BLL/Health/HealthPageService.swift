import Foundation

/// 健康首页 / 编辑卡片相关接口
///
/// Apifox:
/// - CMS: https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657301e0.md
/// - 卡片列表: https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657300e0.md
/// - 查询配置: https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657299e0.md
/// - 保存配置: https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657298e0.md
final class HealthPageService {

    static let shared = HealthPageService()

    /// APP 健康楼层 code
    static let columnHealthCode = "column_health"

    private init() {}

    enum HealthPageServiceError: LocalizedError {
        case missingHospitalId
        case requestFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingHospitalId: return "缺少机构 hospitalId"
            case .requestFailed(let msg): return msg
            }
        }
    }

    // MARK: - hospitalId

    /// 解析合法数字 hospitalId：机构选择 → 默认档案 → 服务目录临时回退
    static func resolveHospitalId(
        userManager: UserManager = AppContainer.shared.userManager,
        catalog: ServiceCatalogService = AppContainer.shared.serviceCatalogService
    ) -> String? {
        if let id = ServiceCatalogService.validApiHospitalId(
            InstitutionSelectionStore.shared.selectedHospitalId
        ) {
            return id
        }
        if let id = ServiceCatalogService.validApiHospitalId(
            userManager.defaultArchive?.hospitalId
        ) {
            return id
        }
        return catalog.selectedApiHospitalId()
    }

    // MARK: - APIs

    /// `GET /v1/healthPage/getCmsConfig`
    func getCmsConfig(hospitalId: String, code: String = columnHealthCode) async throws -> HealthCmsConfigVO {
        let hid = try requireHospitalId(hospitalId)
        print("[HealthPageService] getCmsConfig → hospitalId=\(hid) code=\(code)")

        let response: APIResponse<HealthCmsConfigVO> = try await APIManager.shared.getAsync(
            path: "/v1/healthPage/getCmsConfig",
            parameters: ["hospitalId": hid, "code": code],
            responseType: APIResponse<HealthCmsConfigVO>.self
        )
        guard response.isSuccess else {
            print("[HealthPageService] getCmsConfig ✗ code=\(response.code) msg=\(response.msg ?? "")")
            throw HealthPageServiceError.requestFailed(response.msg ?? "获取健康页 CMS 失败")
        }
        let data = response.data ?? HealthCmsConfigVO(monitorCardMeta: [], quickEntryList: [])
        print("[HealthPageService] getCmsConfig ✓ cards=\(data.monitorCardMeta?.count ?? 0) quick=\(data.quickEntryList?.count ?? 0)")
        return data
    }

    /// `GET /v1/monitorHealth/getMonitorCardList`
    func getMonitorCardList(hospitalId: String, code: String = columnHealthCode) async throws -> [MonitorHealthCardVO] {
        let hid = try requireHospitalId(hospitalId)
        print("[HealthPageService] getMonitorCardList → hospitalId=\(hid) code=\(code)")

        let response: APIResponse<[MonitorHealthCardVO]> = try await APIManager.shared.getAsync(
            path: "/v1/monitorHealth/getMonitorCardList",
            parameters: ["hospitalId": hid, "code": code],
            responseType: APIResponse<[MonitorHealthCardVO]>.self
        )
        guard response.isSuccess else {
            print("[HealthPageService] getMonitorCardList ✗ code=\(response.code) msg=\(response.msg ?? "")")
            throw HealthPageServiceError.requestFailed(response.msg ?? "获取体征监测卡片失败")
        }
        let list = response.data ?? []
        print("[HealthPageService] getMonitorCardList ✓ count=\(list.count)")
        return list
    }

    /// `GET /v1/userMonitorCardConfig/getUserMonitorCardConfig`
    func getUserMonitorCardConfig(hospitalId: String, code: String = columnHealthCode) async throws -> UserMonitorCardConfigVO {
        let hid = try requireHospitalId(hospitalId)
        print("[HealthPageService] getUserMonitorCardConfig → hospitalId=\(hid) code=\(code)")

        let response: APIResponse<UserMonitorCardConfigVO> = try await APIManager.shared.getAsync(
            path: "/v1/userMonitorCardConfig/getUserMonitorCardConfig",
            parameters: ["hospitalId": hid, "code": code],
            responseType: APIResponse<UserMonitorCardConfigVO>.self
        )
        guard response.isSuccess else {
            print("[HealthPageService] getUserMonitorCardConfig ✗ code=\(response.code) msg=\(response.msg ?? "")")
            throw HealthPageServiceError.requestFailed(response.msg ?? "获取卡片配置失败")
        }
        let data = response.data ?? UserMonitorCardConfigVO(displayedCard: [], hiddenCard: [])
        print("[HealthPageService] getUserMonitorCardConfig ✓ displayed=\(data.displayedCard?.count ?? 0) hidden=\(data.hiddenCard?.count ?? 0)")
        return data
    }

    /// `POST /v1/userMonitorCardConfig/saveUserMonitorCardConfig`
    /// - Note: 不传 `hiddenCardVOList`（服务端按 CMS 卡池计算）
    func saveUserMonitorCardConfig(
        hospitalId: String,
        code: String = columnHealthCode,
        addCardVOList: [MonitorCardConfigItemDTO]
    ) async throws {
        let hid = try requireHospitalId(hospitalId)
        print("[HealthPageService] saveUserMonitorCardConfig → hospitalId=\(hid) count=\(addCardVOList.count)")

        var body: [String: Any] = [
            "code": code,
            "addCardVOList": addCardVOList.map { $0.asDictionary() },
        ]
        if let n = Int64(hid) {
            body["hospitalId"] = n
        } else {
            body["hospitalId"] = hid
        }

        let response: APIResponse<EmptyResponse> = try await APIManager.shared.postAsync(
            path: "/v1/userMonitorCardConfig/saveUserMonitorCardConfig",
            parameters: body,
            responseType: APIResponse<EmptyResponse>.self
        )
        guard response.isSuccess else {
            print("[HealthPageService] saveUserMonitorCardConfig ✗ code=\(response.code) msg=\(response.msg ?? "")")
            throw HealthPageServiceError.requestFailed(response.msg ?? "保存卡片配置失败")
        }
        print("[HealthPageService] saveUserMonitorCardConfig ✓")
    }

    private func requireHospitalId(_ hospitalId: String) throws -> String {
        guard let id = ServiceCatalogService.validApiHospitalId(hospitalId) else {
            throw HealthPageServiceError.missingHospitalId
        }
        return id
    }
}

// MARK: - 健康 Hub 缓存

/// 健康首页 Hub 数据（CMS + 监测卡片列表）— 会话内内存缓存
struct HealthPageHubCache {
    let hospitalId: String
    let cms: HealthCmsConfigVO
    let monitorCards: [MonitorHealthCardVO]
}

/// 健康 Tab Hub 预加载与会话内缓存 — 对标 `ServiceHubCacheService`。
///
/// - **actor 隔离**：preload / refresh / clear 不得并发踩 `cached` 与 Task 句柄
actor HealthPageCacheService {

    static let shared = HealthPageCacheService()

    private(set) var hasLoaded = false

    private var cached: HealthPageHubCache?
    private var preloadTask: Task<HealthPageHubCache?, Never>?
    private var refreshTask: Task<HealthPageHubCache?, Never>?
    private var generation = 0

    private let healthPageService: HealthPageService

    init(healthPageService: HealthPageService = .shared) {
        self.healthPageService = healthPageService
    }

    func getCached() -> HealthPageHubCache? {
        guard let cached, isCacheHospitalCurrent(cached) else { return nil }
        return cached
    }

    @discardableResult
    func preload() async -> HealthPageHubCache? {
        if let cached, hasLoaded, isCacheHospitalCurrent(cached) {
            return cached
        }
        if hospitalIdChanged() {
            invalidate()
        }
        if let preloadTask {
            return await preloadTask.value
        }

        let gen = generation
        let task = Task {
            await self.fetchFromNetwork()
        }
        preloadTask = task
        let result = await task.value
        preloadTask = nil

        guard gen == generation else { return result }
        if let result {
            cached = result
            hasLoaded = true
        }
        return result
    }

    @discardableResult
    func refresh() async -> HealthPageHubCache? {
        if hospitalIdChanged() {
            invalidate()
        }
        if let refreshTask {
            return await refreshTask.value
        }

        let gen = generation
        let task = Task {
            await self.fetchFromNetwork()
        }
        refreshTask = task
        let result = await task.value
        refreshTask = nil

        guard gen == generation else { return result }
        if let result {
            cached = result
            hasLoaded = true
        }
        return result
    }

    func invalidate() {
        hasLoaded = false
        print("[HealthPageCache] invalidated")
    }

    func clear() {
        generation += 1
        cached = nil
        hasLoaded = false
        preloadTask?.cancel()
        preloadTask = nil
        refreshTask?.cancel()
        refreshTask = nil
        print("[HealthPageCache] cleared")
    }

    private func hospitalIdChanged() -> Bool {
        guard let cached else { return false }
        guard let current = HealthPageService.resolveHospitalId() else { return true }
        return cached.hospitalId != current
    }

    private func isCacheHospitalCurrent(_ hub: HealthPageHubCache) -> Bool {
        guard let current = HealthPageService.resolveHospitalId() else { return false }
        return hub.hospitalId == current
    }

    private func fetchFromNetwork() async -> HealthPageHubCache? {
        guard let hospitalId = HealthPageService.resolveHospitalId() else {
            print("[HealthPageCache] skip fetch — missing hospitalId")
            return nil
        }

        async let cmsOutcome = loadCms(hospitalId: hospitalId)
        async let listOutcome = loadCardList(hospitalId: hospitalId)
        let (cmsResult, listResult) = await (cmsOutcome, listOutcome)

        switch cmsResult {
        case .success:
            break
        case .failure(let error):
            print("[HealthPageCache] getCmsConfig ✗ \(error.localizedDescription)")
            if cached == nil { return nil }
            return cached
        }

        switch listResult {
        case .success:
            break
        case .failure(let error):
            print("[HealthPageCache] getMonitorCardList ✗ \(error.localizedDescription)")
        }

        guard case .success(let cms) = cmsResult else { return cached }

        let cards: [MonitorHealthCardVO]
        if case .success(let list) = listResult {
            cards = list
        } else {
            cards = cached?.monitorCards ?? []
        }

        return HealthPageHubCache(
            hospitalId: hospitalId,
            cms: cms,
            monitorCards: cards
        )
    }

    private func loadCms(hospitalId: String) async -> Result<HealthCmsConfigVO, Error> {
        do {
            return .success(try await healthPageService.getCmsConfig(hospitalId: hospitalId))
        } catch {
            return .failure(error)
        }
    }

    private func loadCardList(hospitalId: String) async -> Result<[MonitorHealthCardVO], Error> {
        do {
            return .success(try await healthPageService.getMonitorCardList(hospitalId: hospitalId))
        } catch {
            return .failure(error)
        }
    }
}

// MARK: - VO / DTO

struct HealthCmsConfigVO: Decodable, Equatable {
    let monitorCardMeta: [MonitorCardMetaVO]?
    let quickEntryList: [HealthQuickEntryVO]?
}

struct MonitorCardMetaVO: Decodable, Equatable {
    let cardType: Int?
    let cardName: String?
    let iconUrl: String?
    let backgroundUrl: String?
    let sortId: Int?
    let cmsCreateTime: Int64?
    let pageUrl: String?

    private enum CodingKeys: String, CodingKey {
        case cardType, cardName, iconUrl, backgroundUrl, sortId, cmsCreateTime, pageUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cardType = HealthFlexible.decodeInt(c, key: .cardType)
        cardName = try c.decodeIfPresent(String.self, forKey: .cardName)
        iconUrl = try c.decodeIfPresent(String.self, forKey: .iconUrl)
        backgroundUrl = try c.decodeIfPresent(String.self, forKey: .backgroundUrl)
        sortId = HealthFlexible.decodeInt(c, key: .sortId)
        cmsCreateTime = HealthFlexible.decodeInt64(c, key: .cmsCreateTime)
        pageUrl = try c.decodeIfPresent(String.self, forKey: .pageUrl)
    }
}

struct HealthQuickEntryVO: Decodable, Equatable {
    let name: String?
    let iconUrl: String?
    let pageUrl: String?
    let sortId: Int?

    private enum CodingKeys: String, CodingKey {
        case name, iconUrl, pageUrl, sortId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        iconUrl = try c.decodeIfPresent(String.self, forKey: .iconUrl)
        pageUrl = try c.decodeIfPresent(String.self, forKey: .pageUrl)
        sortId = HealthFlexible.decodeInt(c, key: .sortId)
    }
}

struct MonitorHealthCardVO: Decodable, Equatable {
    let cardName: String?
    let cardType: Int?
    let monitorTime: Int64?
    let monitorTimeType: String?
    let resultType: Int?
    let result: String?
    let allResultList: [Int]?
    let monitorData: [String: HealthJSONValue]?
    let dietSportData: [String: HealthJSONValue]?
    let iconUrl: String?
    /// 卡片背景图 URL（网络获取）
    let backgroundUrl: String?
    let pageUrl: String?

    private enum CodingKeys: String, CodingKey {
        case cardName, cardType, monitorTime, monitorTimeType, resultType, result
        case allResultList, monitorData, dietSportData, iconUrl, backgroundUrl, pageUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cardName = try c.decodeIfPresent(String.self, forKey: .cardName)
        cardType = HealthFlexible.decodeInt(c, key: .cardType)
        monitorTime = HealthFlexible.decodeInt64(c, key: .monitorTime)
        monitorTimeType = try c.decodeIfPresent(String.self, forKey: .monitorTimeType)
        resultType = HealthFlexible.decodeInt(c, key: .resultType)
        result = try c.decodeIfPresent(String.self, forKey: .result)
        allResultList = HealthFlexible.decodeIntArray(c, key: .allResultList)
        // 嵌套 object/array 不得拖垮整张卡（饮食运动 dietSportData 含 diet[] / calculateCaloricVo）
        monitorData = try? c.decodeIfPresent([String: HealthJSONValue].self, forKey: .monitorData)
        dietSportData = try? c.decodeIfPresent([String: HealthJSONValue].self, forKey: .dietSportData)
        iconUrl = try c.decodeIfPresent(String.self, forKey: .iconUrl)
        backgroundUrl = try c.decodeIfPresent(String.self, forKey: .backgroundUrl)
        pageUrl = try c.decodeIfPresent(String.self, forKey: .pageUrl)
    }
}

struct UserMonitorCardConfigVO: Decodable, Equatable {
    let displayedCard: [MonitorCardItemVO]?
    let hiddenCard: [MonitorCardItemVO]?
}

struct MonitorCardItemVO: Decodable, Equatable {
    let cardName: String?
    let iconUrl: String?
    let cardType: Int?
    let sortId: Int?
    let hospitalId: Int64?

    private enum CodingKeys: String, CodingKey {
        case cardName, iconUrl, cardType, sortId, hospitalId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cardName = try c.decodeIfPresent(String.self, forKey: .cardName)
        iconUrl = try c.decodeIfPresent(String.self, forKey: .iconUrl)
        cardType = HealthFlexible.decodeInt(c, key: .cardType)
        sortId = HealthFlexible.decodeInt(c, key: .sortId)
        hospitalId = HealthFlexible.decodeInt64(c, key: .hospitalId)
    }
}

struct MonitorCardConfigItemDTO: Equatable {
    let cardName: String?
    let cardType: Int
    let sortId: Int

    func asDictionary() -> [String: Any] {
        var d: [String: Any] = [
            "cardType": cardType,
            "sortId": sortId,
        ]
        if let cardName, !cardName.isEmpty {
            d["cardName"] = cardName
        }
        return d
    }
}

/// Int / Int64 / String 柔性解码（后端常把时间戳、id 以字符串下发）
enum HealthFlexible {
    static func decodeInt<K: CodingKey>(_ c: KeyedDecodingContainer<K>, key: K) -> Int? {
        if let i = try? c.decodeIfPresent(Int.self, forKey: key) { return i }
        if let i = try? c.decodeIfPresent(Int64.self, forKey: key) { return Int(i) }
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return Int(d) }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if let i = Int(t) { return i }
            if let d = Double(t) { return Int(d) }
        }
        return nil
    }

    static func decodeInt64<K: CodingKey>(_ c: KeyedDecodingContainer<K>, key: K) -> Int64? {
        if let i = try? c.decodeIfPresent(Int64.self, forKey: key) { return i }
        if let i = try? c.decodeIfPresent(Int.self, forKey: key) { return Int64(i) }
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return Int64(d) }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if let i = Int64(t) { return i }
            if let d = Double(t) { return Int64(d) }
        }
        return nil
    }

    static func decodeIntArray<K: CodingKey>(_ c: KeyedDecodingContainer<K>, key: K) -> [Int]? {
        if let arr = try? c.decodeIfPresent([Int].self, forKey: key) { return arr }
        guard var unkeyed = try? c.nestedUnkeyedContainer(forKey: key) else { return nil }
        var result: [Int] = []
        while !unkeyed.isAtEnd {
            if let i = try? unkeyed.decode(Int.self) {
                result.append(i)
            } else if let s = try? unkeyed.decode(String.self), let i = Int(s) {
                result.append(i)
            } else {
                _ = try? unkeyed.decode(HealthJSONValue.self)
            }
        }
        return result
    }
}

/// 柔性 JSON 值，用于 `monitorData` / `dietSportData`（含嵌套 object / array）
enum HealthJSONValue: Decodable, Equatable {
    case string(String)
    case int(Int64)
    case double(Double)
    case bool(Bool)
    case object([String: HealthJSONValue])
    case array([HealthJSONValue])
    case null

    init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: HealthJSONKey.self) {
            var dict: [String: HealthJSONValue] = [:]
            for key in keyed.allKeys {
                dict[key.stringValue] = (try? keyed.decode(HealthJSONValue.self, forKey: key)) ?? .null
            }
            self = .object(dict)
            return
        }
        if var unkeyed = try? decoder.unkeyedContainer() {
            var arr: [HealthJSONValue] = []
            while !unkeyed.isAtEnd {
                if let v = try? unkeyed.decode(HealthJSONValue.self) {
                    arr.append(v)
                } else {
                    break
                }
            }
            self = .array(arr)
            return
        }
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let i = try? c.decode(Int64.self) { self = .int(i); return }
        if let d = try? c.decode(Double.self) { self = .double(d); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        self = .null
    }

    var stringValue: String? {
        switch self {
        case .string(let s): return s
        case .int(let i): return String(i)
        case .double(let d):
            if d.rounded() == d { return String(Int64(d)) }
            // 保留一位小数常见展示（bmi / 血糖）
            let formatted = String(format: "%g", d)
            return formatted
        case .bool(let b): return b ? "1" : "0"
        case .object, .array, .null: return nil
        }
    }

    var objectValue: [String: HealthJSONValue]? {
        if case .object(let dict) = self { return dict }
        return nil
    }

    var doubleValue: Double? {
        switch self {
        case .double(let d): return d
        case .int(let i): return Double(i)
        case .string(let s):
            return Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        case .bool, .object, .array, .null: return nil
        }
    }
}

private struct HealthJSONKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init?(stringValue: String) { self.stringValue = stringValue; self.intValue = nil }
    init?(intValue: Int) { self.stringValue = String(intValue); self.intValue = intValue }
}

// MARK: - Display mapping

/// 饮食运动卡三列热量（Figma 3543:3425）
struct DietSportCardDisplay: Equatable {
    let intakeText: String
    let remainingText: String
    let consumeText: String
    /// 还可摄入 / 推荐总量钳位后：progress = 1 − clamp(remaining / recommended, 0…1)
    let progress: CGFloat

    static let empty = DietSportCardDisplay(
        intakeText: "--",
        remainingText: "--",
        consumeText: "--",
        progress: 0
    )
}

/// 血脂卡 2×2：TC / TG / HDL / LDL
struct BloodLipidCardDisplay: Equatable {
    let tc: String
    let tg: String
    let hdl: String
    let ldl: String
    let abnormalCount: Int

    var hasData: Bool {
        [tc, tg, hdl, ldl].contains { value in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && trimmed != "--"
        }
    }

    static let empty = BloodLipidCardDisplay(
        tc: "--",
        tg: "--",
        hdl: "--",
        ldl: "--",
        abnormalCount: 0
    )
}

/// 首页体征卡展示模型（优先 pageUrl，否则按 cardType 兜底）
struct HealthMetricDisplayItem: Equatable {
    let cardType: Int
    let metricKey: String
    let label: String
    let value: String
    let unit: String
    let status: String
    let statusType: String
    /// `monitorData.color`，给结果标签上色。`去记录` 不使用。
    let resultColor: String?
    let iconSF: String
    let iconUrl: String?
    /// 卡片背景图 URL（网络获取）
    let backgroundUrl: String?
    let time: String
    let routeKey: String
    /// CMS / 列表下发的跳转；合法 `FundeH5:` / `FundeApp:` 时优先使用
    let pageUrl: String?
    /// `cardType == 10` 时使用三列热量布局
    let dietSport: DietSportCardDisplay?
    /// `cardType == 14` 时使用血脂四项布局
    let bloodLipid: BloodLipidCardDisplay?

    func withBackgroundUrl(_ url: String) -> HealthMetricDisplayItem {
        HealthMetricDisplayItem(
            cardType: cardType,
            metricKey: metricKey,
            label: label,
            value: value,
            unit: unit,
            status: status,
            statusType: statusType,
            resultColor: resultColor,
            iconSF: iconSF,
            iconUrl: iconUrl,
            backgroundUrl: url,
            time: time,
            routeKey: routeKey,
            pageUrl: pageUrl,
            dietSport: dietSport,
            bloodLipid: bloodLipid
        )
    }

    /// 是否有监测数据（无数据时 Hub 卡片展示「去记录」）
    var hasMonitorData: Bool {
        if let dietSport {
            let intake = dietSport.intakeText.trimmingCharacters(in: .whitespacesAndNewlines)
            let consume = dietSport.consumeText.trimmingCharacters(in: .whitespacesAndNewlines)
            return intake != "--" || consume != "--"
        }
        if let bloodLipid {
            return bloodLipid.hasData
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != "--"
    }
}

/// 首页快捷入口展示模型
struct HealthQuickEntryDisplayItem: Equatable {
    let name: String
    let iconUrl: String?
    let pageUrl: String
    let sortId: Int
}

enum MonitorCardDisplayMapper {

    /// cardType：2血压 / 3血糖 / 4体温 / 5体重 / 10饮食运动 / 11用药 / 12营养补剂 / 13血氧 / 14血脂 / 15鹰瞳 / 16炎症仪 / 17炎菌仪 / 18饮水
    static func metricKey(for cardType: Int?) -> String {
        switch cardType {
        case 2: return "blood-pressure"
        case 3: return "blood-sugar"
        case 4: return "temperature"
        case 5: return "weight"
        case 10: return "exercise"
        case 11: return "medication"
        case 12: return "supplement"
        case 13: return "spo2"
        case 14: return "blood-lipid"
        case 15: return "fundus"
        case 16: return "respiratory-inflammation"
        case 17: return "gut-flora"
        case 18: return "water-intake"
        default: return "blood-pressure"
        }
    }

    /// 体征卡兜底跳转：无合法 pageUrl 时按 cardType
    static func route(for cardType: Int?) -> String {
        switch cardType {
        case 11: return "/medication"
        case 12: return "/supplement"
        case 13: return "/spo2"
        default: return "/health/metrics/\(metricKey(for: cardType))"
        }
    }

    /// 无数据时「去记录」跳转：优先录入页，不支持录入则回退指标首页
    static func recordRoute(for item: HealthMetricDisplayItem) -> String {
        switch item.cardType {
        case 11: return "/medication"
        case 12: return "/supplement"
        case 13: return "/spo2"
        case 10: return "/health/metrics/exercise/add-diet"
        default:
            let key = item.metricKey
            let addable: Set<String> = [
                "blood-pressure", "blood-sugar", "weight", "heart-rate", "temperature", "spo2",
            ]
            if addable.contains(key) {
                return "/health/metrics/\(key)/add"
            }
            return route(for: item.cardType)
        }
    }

    static func iconSF(for metricKey: String) -> String {
        switch metricKey {
        case "blood-pressure": return "heart.fill"
        case "blood-sugar": return "drop.fill"
        case "weight": return "scalemass.fill"
        case "temperature": return "thermometer.medium"
        case "heart-rate": return "waveform.path.ecg"
        case "sleep": return "moon.fill"
        case "ecg": return "waveform.path.ecg"
        case "fundus": return "eye.fill"
        case "respiratory-inflammation": return "waveform.path.ecg"
        case "gut-flora": return "circle.hexagongrid"
        case "water-intake": return "drop.fill"
        case "exercise": return "figure.walk"
        case "spo2": return "lungs.fill"
        case "digestive": return "cross.case.fill"
        case "medication": return "pills.fill"
        case "supplement": return "leaf.fill"
        case "blood-lipid": return "drop.fill"
        default: return "heart.text.square.fill"
        }
    }

    /// Hub 体征区：列表有数据用监测列表，否则 CMS 空壳；背景图列表项缺失时回退 CMS `backgroundUrl`
    static func hubMetrics(
        monitorCards: [MonitorHealthCardVO],
        cmsMeta: [MonitorCardMetaVO]
    ) -> [HealthMetricDisplayItem] {
        let metaBackgrounds = backgroundUrlLookup(from: cmsMeta)
        let items: [HealthMetricDisplayItem]
        if !monitorCards.isEmpty {
            items = fromMonitorCards(monitorCards)
        } else {
            items = fromCmsMeta(cmsMeta)
        }
        guard !metaBackgrounds.isEmpty else { return items }
        return items.map { item in
            guard item.backgroundUrl == nil, let bg = metaBackgrounds[item.cardType] else { return item }
            return item.withBackgroundUrl(bg)
        }
    }

    static func fromMonitorCards(_ cards: [MonitorHealthCardVO]) -> [HealthMetricDisplayItem] {
        cards.compactMap { card in
            guard let type = card.cardType else { return nil }
            let key = metricKey(for: type)
            let rawStatus = (card.result ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (card.cardName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let dietSport = type == 10 ? extractDietSportDisplay(card.dietSportData ?? [:]) : nil
            let bloodLipid = type == 14 ? extractBloodLipidDisplay(card.monitorData ?? [:]) : nil
            let special = specialFields(for: card)
            let mapped = special.map { (value: $0.value, unit: $0.unit) } ?? extractValueUnit(from: card)
            let time = special?.time ?? formatTime(card.monitorTime)
            let hasValue = bloodLipid.map(\.hasData) ?? (mapped.value != "--")
            let status = special?.status
                ?? lipidStatus(raw: rawStatus, bloodLipid: bloodLipid)
                ?? displayStatus(raw: rawStatus, value: mapped.value, cardType: type)
            let resolvedStatusType: String
            if let special {
                resolvedStatusType = special.statusType
            } else if let bloodLipid, bloodLipid.hasData, bloodLipid.abnormalCount > 0 {
                resolvedStatusType = "warning"
            } else {
                resolvedStatusType = statusType(for: card.resultType, result: status, hasValue: hasValue)
            }
            return HealthMetricDisplayItem(
                cardType: type,
                metricKey: key,
                label: displayTitle(name: name, metricKey: key, scene: card.monitorTimeType),
                value: mapped.value,
                unit: mapped.unit,
                status: status,
                statusType: resolvedStatusType,
                resultColor: resultColorHex(in: card.monitorData),
                iconSF: iconSF(for: key),
                iconUrl: nonempty(card.iconUrl),
                backgroundUrl: nonempty(card.backgroundUrl),
                time: time,
                routeKey: key,
                pageUrl: nonempty(card.pageUrl),
                dietSport: dietSport,
                bloodLipid: bloodLipid
            )
        }
    }

    static func fromCmsMeta(_ meta: [MonitorCardMetaVO]) -> [HealthMetricDisplayItem] {
        meta
            .sorted { ($0.sortId ?? Int.max) < ($1.sortId ?? Int.max) }
            .compactMap { item in
                guard let type = item.cardType else { return nil }
                let key = metricKey(for: type)
                let name = (item.cardName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return HealthMetricDisplayItem(
                    cardType: type,
                    metricKey: key,
                    label: name.isEmpty ? defaultLabel(for: key) : name,
                    value: "--",
                    unit: "",
                    status: "",
                    statusType: "success",
                    resultColor: nil,
                    iconSF: iconSF(for: key),
                    iconUrl: nonempty(item.iconUrl),
                    backgroundUrl: nonempty(item.backgroundUrl),
                    time: "",
                    routeKey: key,
                    pageUrl: nonempty(item.pageUrl),
                    dietSport: type == 10 ? DietSportCardDisplay.empty : nil,
                    bloodLipid: type == 14 ? BloodLipidCardDisplay.empty : nil
                )
            }
    }

    static func quickEntries(from list: [HealthQuickEntryVO]?) -> [HealthQuickEntryDisplayItem] {
        let parsed = (list ?? [])
            .compactMap { e -> HealthQuickEntryDisplayItem? in
                let name = (e.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let url = (e.pageUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, !url.isEmpty else { return nil }
                return HealthQuickEntryDisplayItem(
                    name: name,
                    iconUrl: nonempty(e.iconUrl),
                    pageUrl: url,
                    sortId: e.sortId ?? 0
                )
            }
            .sorted { $0.sortId < $1.sortId }
        return parsed
    }

    // MARK: Private helpers

    private static func backgroundUrlLookup(from meta: [MonitorCardMetaVO]) -> [Int: String] {
        var map: [Int: String] = [:]
        for item in meta {
            guard let type = item.cardType, let url = nonempty(item.backgroundUrl) else { continue }
            map[type] = url
        }
        return map
    }

    private static func defaultLabel(for key: String) -> String {
        switch key {
        case "medication": return "用药"
        case "supplement": return "营养补剂"
        case "blood-lipid": return "血脂"
        case "water-intake": return "饮水"
        default: return H5Config.metricTitle(for: key)
        }
    }

    private static func nonempty(_ s: String?) -> String? {
        let t = (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// `monitorData.color`，如 `#FFB32C`。非法色值忽略。
    private static func resultColorHex(in data: [String: HealthJSONValue]?) -> String? {
        guard let data, let raw = string(in: data, keys: ["color"]) else { return nil }
        let hex = raw.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard hex.count == 6, UInt64(hex, radix: 16) != nil else { return nil }
        return "#\(hex.uppercased())"
    }

    /// 用药 / 营养补剂无 result 时不伪造「正常」
    private static func displayStatus(raw: String, value: String, cardType: Int) -> String {
        if !raw.isEmpty { return raw }
        if value == "--" { return "" }
        if cardType == 11 || cardType == 12 { return "" }
        return "正常"
    }

    /// 血脂：`abnormalCount > 0` 展示「N项异常」，否则用 `result` / 「正常」
    private static func lipidStatus(raw: String, bloodLipid: BloodLipidCardDisplay?) -> String? {
        guard let bloodLipid else { return nil }
        guard bloodLipid.hasData else { return "" }
        if bloodLipid.abnormalCount > 0 {
            return "\(bloodLipid.abnormalCount)项异常"
        }
        if !raw.isEmpty { return raw }
        return "正常"
    }

    private static func statusType(for resultType: Int?, result: String, hasValue: Bool) -> String {
        guard hasValue else { return "success" }
        switch resultType {
        case 2, 3: return "warning"
        case 4: return "info"
        default: break
        }
        if result.contains("偏") || result.contains("异常") {
            return "warning"
        }
        return "success"
    }

    private struct SpecialCardFields {
        let value: String
        let unit: String
        let status: String
        let statusType: String
        let time: String
    }

    /// 饮水 / 炎症仪 / 炎菌仪 / 鹰瞳的主内容、标签和日期。其它类型返回 nil。
    private static func specialFields(for card: MonitorHealthCardVO) -> SpecialCardFields? {
        switch card.cardType {
        case 18: return waterFields(card)
        case 16: return deviceFields(card, statusType: "success")
        case 17: return deviceFields(card, statusType: "device")
        case 15: return fundusFields(card)
        default: return nil
        }
    }

    /// 饮水：有 `waterAmount`（含 0）才展示单位、`result` 和日期；日期优先 `recordDay`。
    private static func waterFields(_ card: MonitorHealthCardVO) -> SpecialCardFields {
        let data = card.monitorData ?? [:]
        guard let amount = ceilingIntegerString(in: data, keys: ["waterAmount"]) else {
            return SpecialCardFields(value: "--", unit: "", status: "", statusType: "success", time: "")
        }
        let unit = string(in: data, keys: ["unit"]) ?? "mL"
        let result = (card.result ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return SpecialCardFields(
            value: amount,
            unit: unit,
            status: result,
            statusType: statusType(for: card.resultType, result: result, hasValue: true),
            time: recordDay(in: data) ?? formatTime(card.monitorTime)
        )
    }

    /// 炎症仪 / 炎菌仪：仅数字 `status == 3` 为已完成。不展示右上角标签。
    private static func deviceFields(_ card: MonitorHealthCardVO, statusType: String) -> SpecialCardFields {
        let completed = integerStatus(in: card.monitorData) == 3
        return SpecialCardFields(
            value: completed ? "已完成检测" : "暂无检测记录",
            unit: "",
            status: "",
            statusType: statusType,
            time: completed ? formatTime(card.monitorTime) : ""
        )
    }

    /// 鹰瞳：`status` 1 报告未出、2 报告已出；空状态和异常未完成都是「暂无检测记录」。不使用 `result`。
    private static func fundusFields(_ card: MonitorHealthCardVO) -> SpecialCardFields {
        let text: String
        switch integerStatus(in: card.monitorData) {
        case 1: text = "报告生成中"
        case 2: text = "已完成检测"
        default: text = "暂无检测记录"
        }
        let recognized = text != "暂无检测记录"
        return SpecialCardFields(
            value: text,
            unit: "",
            status: "",
            statusType: "success",
            time: recognized ? formatTime(card.monitorTime) : ""
        )
    }

    private static func recordDay(in data: [String: HealthJSONValue]) -> String? {
        string(in: data, keys: ["recordDay"])
    }

    /// `monitorData.status` 的整数。非整数或缺失返回 nil。
    private static func integerStatus(in data: [String: HealthJSONValue]?) -> Int? {
        guard let data, let value = number(in: data, keys: ["status"]), value.isFinite else { return nil }
        let rounded = value.rounded()
        guard abs(value - rounded) < 0.000_1, rounded >= Double(Int.min), rounded <= Double(Int.max) else { return nil }
        return Int(rounded)
    }

    /// Hub 体征卡时间固定 `yyyy-MM-dd`，不带时分；场景文案不拼在时间后。
    private static func formatTime(_ ms: Int64?) -> String {
        guard let ms, ms > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(ms) / 1000)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// 场景文案（如空腹）跟在类型名后：`血糖 空腹`
    private static func displayTitle(name: String, metricKey: String, scene: String?) -> String {
        let base = name.isEmpty ? defaultLabel(for: metricKey) : name
        let sceneText = (scene ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sceneText.isEmpty else { return base }
        if base.contains(sceneText) { return base }
        return "\(base) \(sceneText)"
    }

    private static func extractValueUnit(from card: MonitorHealthCardVO) -> (value: String, unit: String) {
        let data = card.monitorData ?? [:]
        let diet = card.dietSportData ?? [:]

        switch card.cardType {
        case 11, 12:
            if let count = ceilingIntegerString(in: data, keys: ["count"]) {
                let unit = string(in: data, keys: ["unit"]) ?? "次"
                return (count, unit)
            }
        case 13:
            if let oxygen = ceilingIntegerString(in: data, keys: ["oxygen", "spo2", "value"]) {
                let unit = string(in: data, keys: ["unit"]) ?? "%"
                return (oxygen, unit)
            }
        case 14:
            let lipid = extractBloodLipidDisplay(data)
            if lipid.hasData {
                let unit = string(in: data, keys: ["unit"]) ?? "mmol/L"
                return (lipid.tc, unit)
            }
        case 10:
            if let mapped = extractDietSport(diet) {
                return mapped
            }
        default:
            break
        }

        // 血压：highBloodPressure / lowBloodPressure
        if let sys = ceilingIntegerString(in: data, keys: ["highBloodPressure", "systolic", "sbp", "high"]),
           let dia = ceilingIntegerString(in: data, keys: ["lowBloodPressure", "diastolic", "dbp", "low"]) {
            let unit = string(in: data, keys: ["unit"]) ?? "mmHg"
            return ("\(sys)/\(dia)", unit)
        }

        // 体重
        if let w = ceilingIntegerString(in: data, keys: ["weight"]) {
            let unit = string(in: data, keys: ["unit"]) ?? "kg"
            return (w, unit)
        }

        // 体温
        if let t = ceilingIntegerString(in: data, keys: ["temperature", "temp"]) {
            let unit = string(in: data, keys: ["unit"]) ?? "℃"
            return (t, unit)
        }

        // 血氧（无 cardType 或走通用路径）
        if let oxygen = ceilingIntegerString(in: data, keys: ["oxygen", "spo2"]) {
            let unit = string(in: data, keys: ["unit"]) ?? "%"
            return (oxygen, unit)
        }

        // 用药 / 营养补剂次数
        if let count = ceilingIntegerString(in: data, keys: ["count"]) {
            let unit = string(in: data, keys: ["unit"]) ?? "次"
            return (count, unit)
        }

        // 通用 value（血糖等）
        if let v = ceilingIntegerString(in: data, keys: ["value", "monitorValue", "resultValue", "dataValue"]) {
            let unit = string(in: data, keys: ["unit", "monitorUnit"]) ?? ""
            return (v, unit)
        }

        if let mapped = extractDietSport(diet) {
            return mapped
        }

        return ("--", "")
    }

    /// 血脂四项；缺省展示 `--`。`abnormalCount` 用于徽标「N项异常」
    private static func extractBloodLipidDisplay(_ data: [String: HealthJSONValue]) -> BloodLipidCardDisplay {
        guard !data.isEmpty else { return .empty }
        let count = max(0, Int(number(in: data, keys: ["abnormalCount"]) ?? 0))
        return BloodLipidCardDisplay(
            tc: ceilingIntegerString(in: data, keys: ["totalCholesterol"]) ?? "--",
            tg: ceilingIntegerString(in: data, keys: ["triglycerides"]) ?? "--",
            hdl: ceilingIntegerString(in: data, keys: ["highDensityLipoprotein"]) ?? "--",
            ldl: ceilingIntegerString(in: data, keys: ["lowDensityLipoprotein"]) ?? "--",
            abnormalCount: count
        )
    }

    /// 饮食运动：优先已摄入热量 `intake`，否则推荐/总量
    private static func extractDietSport(_ diet: [String: HealthJSONValue]) -> (value: String, unit: String)? {
        let display = extractDietSportDisplay(diet)
        if display.intakeText != "--" { return (display.intakeText, "kcal") }
        if display.remainingText != "--" { return (display.remainingText, "kcal") }
        return nil
    }

    /// 三列热量；还可摄入下限 0；圆环进度 = 1 − clamp(还可摄入 / 推荐摄入, 0…1)
    private static func extractDietSportDisplay(_ diet: [String: HealthJSONValue]) -> DietSportCardDisplay {
        guard !diet.isEmpty else { return .empty }

        let nested = diet["calculateCaloricVo"]?.objectValue ?? [:]
        let sport = diet["sport"]?.objectValue ?? [:]

        let intake = number(in: diet, keys: ["intake"])
            ?? number(in: nested, keys: ["intake"])
            ?? 0
        let consume = number(in: sport, keys: ["consumeNum"])
            ?? number(in: diet, keys: ["consumeNum"])
            ?? number(in: nested, keys: ["consumeNum"])
            ?? 0
        /// 推荐摄入：`calculateCaloricVo.finalIntake`
        let recommended = number(in: nested, keys: ["finalIntake"])
            ?? number(in: diet, keys: ["totalCalories"])
            ?? 0

        let rawRemaining = number(in: diet, keys: ["remainingIntake"])
            ?? (recommended - intake)
        let remaining = max(0, rawRemaining)

        // progress = 1 − clamp(remaining / recommended, 0…1)；推荐为 0 则环全灰
        let progress: CGFloat
        if recommended > 0 {
            let ratio = min(1, max(0, remaining / recommended))
            progress = CGFloat(1 - ratio)
        } else {
            progress = 0
        }

        return DietSportCardDisplay(
            intakeText: calorieText(intake),
            remainingText: calorieText(remaining),
            consumeText: calorieText(consume),
            progress: progress
        )
    }

    private static func number(in dict: [String: HealthJSONValue], keys: [String]) -> Double? {
        for k in keys {
            if let d = dict[k]?.doubleValue { return d }
        }
        return nil
    }

    /// 体征卡外部数字：向上取整。已经是整数的保持不变。圆环进度仍用原始值。
    private static func ceilingIntegerText(_ value: Double) -> String {
        guard value.isFinite else { return "--" }
        let nearest = value.rounded()
        let adjusted = abs(value - nearest) < 0.000_001 ? nearest : value.rounded(.up)
        guard adjusted >= Double(Int.min), adjusted <= Double(Int.max) else { return "--" }
        return String(Int(adjusted))
    }

    private static func calorieText(_ value: Double) -> String {
        ceilingIntegerText(value)
    }

    private static func ceilingIntegerString(in dict: [String: HealthJSONValue], keys: [String]) -> String? {
        for key in keys {
            guard let raw = dict[key] else { continue }
            if let number = raw.doubleValue, number.isFinite {
                return ceilingIntegerText(number)
            }
            if let text = raw.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return text
            }
        }
        return nil
    }

    private static func string(in dict: [String: HealthJSONValue], keys: [String]) -> String? {
        for k in keys {
            if let s = dict[k]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                return s
            }
        }
        return nil
    }
}
