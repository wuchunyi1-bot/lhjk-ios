import Foundation

// MARK: - H5 页面配置

/// H5 页面路由配置 — 健康体征监测等内嵌页
///
/// 健康模块体征监测由 H5 承载；打开时按宿主文档拼接 `token` + `platform=ios` + `senior`（1 开启 / 0 关闭）+ `versionCode`（Build）。
/// 其它 WebView（协议页等）不在此扩展鉴权逻辑。
enum H5Config {

    /// 当前 H5 环境，与接口环境同一套选择。
    static var environment: H5Environment {
        switch APIManager.shared.environment {
        case .development: return .development
        case .pre: return .pre
        case .production: return .production
        }
    }

    /// 体征监测指标 key 与导航栏标题（与 Hub / MetricsView 一致）
    static let metricKeys: [(key: String, title: String)] = [
        ("blood-pressure", "血压"),
        ("blood-sugar", "血糖"),
        ("weight", "体重"),
        ("temperature", "体温"),
        ("heart-rate", "心率"),
        ("sleep", "睡眠"),
        ("ecg", "心电"),
        ("fundus", "鹰瞳眼底"),
        ("respiratory-inflammation", "呼吸道炎症仪检测"),
        ("gut-flora", "消化道菌群失衡检测"),
        ("exercise", "饮食运动"),
        ("spo2", "血氧"),
        ("digestive", "消化道"),
        ("blood-lipid", "血脂"),
    ]

    private static let metricRootPathOverrides: [String: String] = [
        "exercise": "exercise-food",
    ]

    /// 原生子路由 suffix → H5 子路径（空字符串表示回指标首页）
    private static let nativeSuffixToH5Subpath: [String: [String: String]] = [
        "blood-pressure": [
            "add": "add",
            "manual": "add",
            "history": "records",
            "detail": "detail",
            "service": "",
        ],
        "blood-sugar": [
            "add": "add",
            "manual": "add",
            "history": "records",
            "detail": "detail",
            "service": "",
        ],
        "weight": [
            "add": "add",
            "manual": "add",
            "history": "records",
            "detail": "detail",
            "scale/result": "scale/result",
            "service": "",
        ],
        "heart-rate": [
            "add": "add",
            "manual": "add",
        ],
        "temperature": [
            "add": "add",
        ],
        "spo2": [
            "add": "add",
        ],
        "exercise": [
            "home": "",
            "add-diet": "add",
            "add-motion": "check-in",
            "search": "",
        ],
    ]

    /// 指标 H5 入口（兼容旧调用，等同首页鉴权 URL）
    static func metricPageURL(for key: String) -> URL {
        authenticatedMetricURL(metricKey: key)
    }

    /// 指标中文标题；未知 key 时回退为「体征监测」
    static func metricTitle(for key: String) -> String {
        metricKeys.first { $0.key == key }?.title ?? "体征监测"
    }

    /// 健康档案 H5：`#/health/record?token&platform=ios`
    /// 参考宿主文档 `h5接入文档`；「我的」`/me/health-profile` 与健康 Tab `/health/record` 共用。
    static var healthRecordPageURL: URL {
        authenticatedPageURL(path: "health/record")
    }

    /// 健康报告列表 H5：`#/health/report?token&platform=ios`
    static var healthReportPageURL: URL {
        authenticatedPageURL(path: "health/report")
    }

    /// 健康报告详情 H5：`#/health/report/detail?token&platform=ios&id=`（`id` 为报告 id）
    static func healthReportDetailPageURL(id: String) -> URL {
        var extra: [String: String] = [:]
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            extra["id"] = trimmed
        }
        return authenticatedPageURL(path: "health/report/detail", extraQuery: extra)
    }

    /// 体检报告单列表 H5：`#/medical-reports?token&platform=ios`
    static var medicalReportsPageURL: URL {
        authenticatedPageURL(path: "medical-reports")
    }

    /// 上传体检报告 H5：`#/medical-reports/upload?token&platform=ios`，继续上传时带 `reportId`
    static func medicalReportsUploadPageURL(reportId: String? = nil) -> URL {
        var extra: [String: String] = [:]
        if let reportId = reportId?.trimmingCharacters(in: .whitespacesAndNewlines), !reportId.isEmpty {
            extra["reportId"] = reportId
        }
        return authenticatedPageURL(path: "medical-reports/upload", extraQuery: extra)
    }

    /// 体检报告详情 H5：`#/medical-reports/detail?token&platform=ios&reportId=`
    /// `tab=result` 时附带该参数，供 H5 打开「人工解读」。
    static func medicalReportsDetailPageURL(reportId: String?, tab: String? = nil) -> URL {
        var extra: [String: String] = [:]
        let trimmed = reportId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            extra["reportId"] = trimmed
        }
        if tab == "result" {
            extra["tab"] = "result"
        }
        return authenticatedPageURL(path: "medical-reports/detail", extraQuery: extra)
    }

    /// 监测方案 H5：`#/monitoring-plan?token&platform=ios`
    static var monitoringPlanPageURL: URL {
        authenticatedPageURL(path: "monitoring-plan")
    }

    /// 健康评估 H5：`#/health-assessment?token&platform=ios`
    static var healthAssessmentPageURL: URL {
        authenticatedPageURL(path: "health-assessment")
    }

    /// 健康测评 H5：`#/health-evaluations?token&platform=ios`
    static var healthEvaluationsPageURL: URL {
        authenticatedPageURL(path: "health-evaluations")
    }

    /// 饮食方案 H5：`#/diet-plan?token&platform=ios&date=yyyy-MM-dd`
    /// `date` 可选；缺省或格式非法时使用当天。
    static func dietPlanPageURL(date: String? = nil) -> URL {
        authenticatedPageURL(path: "diet-plan", extraQuery: ["date": resolvedDateYYYYMMDD(date)])
    }

    /// 用药 H5：`#/medication?token&platform=ios`
    static var medicationPageURL: URL {
        authenticatedPageURL(path: "medication")
    }

    /// 营养补剂列表 H5：`#/supplement?token&platform=ios`
    static var supplementPageURL: URL {
        authenticatedPageURL(path: "supplement")
    }

    /// 营养补剂录入 H5：`#/supplement/add?token&platform=ios&taskId=`
    static func supplementAddPageURL(taskId: String? = nil) -> URL {
        var extra: [String: String] = [:]
        if let taskId = taskId?.trimmingCharacters(in: .whitespacesAndNewlines), !taskId.isEmpty {
            extra["taskId"] = taskId
        }
        return authenticatedPageURL(path: "supplement/add", extraQuery: extra)
    }

    /// 运动打卡 H5：`#/exercise-food/check-in?token&platform=ios&taskId=`
    static func exerciseFoodCheckInPageURL(taskId: String? = nil) -> URL {
        var extra: [String: String] = [:]
        if let taskId = taskId?.trimmingCharacters(in: .whitespacesAndNewlines), !taskId.isEmpty {
            extra["taskId"] = taskId
        }
        return authenticatedPageURL(path: "exercise-food/check-in", extraQuery: extra)
    }

    /// 血氧 H5：`#/spo2?token&platform=ios`（与 `/health/metrics/spo2` 相同）
    static var spo2PageURL: URL {
        authenticatedPageURL(path: "spo2")
    }

    /// 健康陪伴列表 H5：`#/companion?token&platform=ios`（首页「更多 ›」）
    static var companionPageURL: URL {
        authenticatedPageURL(path: "companion")
    }

    /// 成长任务 / 健康积分 H5：`#/todoTask`
    static var todoTaskPageURL: URL {
        authenticatedPageURL(path: "todoTask")
    }

    /// 会员等级 / 健康币 H5：`#/myVip`
    static var myVipPageURL: URL {
        authenticatedPageURL(path: "myVip")
    }

    /// 会员兑换商城 H5：`#/exchangeMall`
    static var exchangeMallPageURL: URL {
        authenticatedPageURL(path: "exchangeMall")
    }

    /// 构建任意 H5 鉴权 URL：`{base}#/{path}?token&platform=ios&...`
    /// 含套餐中间页 `package/bridge`（点击后经 `FundeBridge` 打开原生套餐详情）。
    static func authenticatedPageURL(path: String, extraQuery: [String: String] = [:]) -> URL {
        buildAuthenticatedURL(h5Path: path, extraQuery: extraQuery)
    }

    /// 规范化 H5 URL 字符串（预留入口；当前不做额外 query 拼接）。
    static func normalizedH5URLString(_ raw: String) -> String {
        raw
    }

    /// 协议静态页：`{base}/agreements/user-app/{file}.html`。不拼 token。
    static func agreementPageURL(docType: String) -> URL {
        let file = agreementFiles[docType] ?? agreementFiles["user"]!
        let urlString = "\(h5OriginBaseURLString())/agreements/user-app/\(file)"
        return URL(string: urlString) ?? environment.baseURL
    }

    static func agreementTitle(docType: String) -> String {
        agreementTitles[docType] ?? agreementTitles["user"]!
    }

    private static let agreementFiles: [String: String] = [
        "user": "user.html",
        "privacy": "privacy.html",
        "consent": "consent.html",
        "member-service": "member-service.html",
        "benefit-card": "benefit-card.html",
    ]

    private static let agreementTitles: [String: String] = [
        "user": "用户协议",
        "privacy": "隐私政策",
        "consent": "健康管理服务知情同意书",
        "member-service": "会员服务协议",
        "benefit-card": "权益卡使用规则",
    ]

    /// 资讯详情 H5：`#/content/detail?id={内容ID}&platform=ios`（本页接口无需登录，token 可选）
    static func contentDetailPageURL(contentId: String) -> URL {
        var extra: [String: String] = [:]
        let trimmed = contentId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            extra["id"] = trimmed
        }
        return authenticatedPageURL(path: "content/detail", extraQuery: extra)
    }

    /// 构建健康体征 H5 鉴权 URL：`{base}#/{path}?token&platform=ios&...`
    static func authenticatedMetricURL(
        metricKey: String,
        nativeSuffix: String? = nil,
        routeParams: [String: Any] = [:]
    ) -> URL {
        let h5Path = resolvedH5Path(metricKey: metricKey, nativeSuffix: nativeSuffix)
        let businessQuery = businessQueryItems(
            metricKey: metricKey,
            nativeSuffix: nativeSuffix,
            routeParams: routeParams
        )
        return buildAuthenticatedURL(h5Path: h5Path, extraQuery: businessQuery)
    }

    // MARK: - Private

    private static func resolvedH5Path(metricKey: String, nativeSuffix: String?) -> String {
        let root = metricRootPathOverrides[metricKey] ?? metricKey
        guard let nativeSuffix, !nativeSuffix.isEmpty else { return root }

        let mapped = nativeSuffixToH5Subpath[metricKey]?[nativeSuffix] ?? ""
        guard !mapped.isEmpty else { return root }
        return "\(root)/\(mapped)"
    }

    private static func businessQueryItems(
        metricKey: String,
        nativeSuffix: String?,
        routeParams: [String: Any]
    ) -> [String: String] {
        var query: [String: String] = [:]

        if nativeSuffix == "detail" || nativeSuffix == "scale/result" {
            if let monitorId = stringParam(routeParams["monitorId"]) {
                query["monitorId"] = monitorId
            }
            if metricKey == "blood-sugar", let sugarId = stringParam(routeParams["sugarId"]) {
                query["sugarId"] = sugarId
            }
        }

        if metricKey == "exercise", nativeSuffix == "add-diet" {
            let meal = stringParam(routeParams["meal"]) ?? "breakfast"
            query["meal"] = meal
        }

        if metricKey == "exercise", nativeSuffix == "add-motion",
           let monitorId = stringParam(routeParams["monitorId"]) {
            query["monitorId"] = monitorId
        }

        if nativeSuffix == "detail", metricKey == "exercise" {
            for key in ["foodId", "name", "showCalorie", "notice", "description", "imgUrl"] {
                if let value = stringParam(routeParams[key]) {
                    query[key] = value
                }
            }
        }

        if let activityId = stringParam(routeParams["activityId"]) {
            query["activityId"] = activityId
        }

        return query
    }

    private static func buildAuthenticatedURL(h5Path: String, extraQuery: [String: String]) -> URL {
        var queryItems: [(String, String)] = []
        if let token = accessToken() {
            queryItems.append(("token", token))
        }
        queryItems.append(("platform", "ios"))
        queryItems.append(("senior", UserDefaults.standard.bool(forKey: "fd_senior_mode") ? "1" : "0"))
        queryItems.append(("versionCode", String(AppVersionService.shared.localVersionCode)))
        for (key, value) in extraQuery where !value.isEmpty && key != "senior" && key != "versionCode" {
            queryItems.append((key, value))
        }

        let normalizedPath = h5Path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let origin = h5OriginBaseURLString()
        let queryString = queryItems
            .map { key, value in
                let encodedKey = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? key
                let encodedValue = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
                return "\(encodedKey)=\(encodedValue)"
            }
            .joined(separator: "&")

        let urlString: String
        if queryString.isEmpty {
            urlString = "\(origin)#/\(normalizedPath)"
        } else {
            urlString = "\(origin)#/\(normalizedPath)?\(queryString)"
        }
        print("[H5Config] open path=#/\(normalizedPath) query=\(queryString)")
        return URL(string: urlString) ?? environment.baseURL
    }

    /// `yyyy-MM-dd`；非法或空则回当天
    private static func resolvedDateYYYYMMDD(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil {
            return trimmed
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }

    private static func h5OriginBaseURLString() -> String {
        let raw = environment.baseURL.absoluteString
        return raw.hasSuffix("/") ? String(raw.dropLast()) : raw
    }

    private static func accessToken() -> String? {
        guard let token = UserDefaults.standard.string(forKey: authAccessTokenKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty else {
            return nil
        }
        return token
    }

    private static let authAccessTokenKey = "auth_access_token"

    private static func stringParam(_ value: Any?) -> String? {
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber {
            return number.stringValue
        }
        if let int = value as? Int {
            return String(int)
        }
        if let int64 = value as? Int64 {
            return String(int64)
        }
        return nil
    }
}

enum H5Environment: String {
    case development
    case pre
    case production

    var baseURL: URL {
        switch self {
        case .development:
            return URL(string: "https://h5-dev.lianhaojiankang.com")!
        case .pre:
            return URL(string: "https://h5-pre.lianhaojiankang.com")!
        case .production:
            return URL(string: "https://h5.lianhaojiankang.com")!
        }
    }
}
