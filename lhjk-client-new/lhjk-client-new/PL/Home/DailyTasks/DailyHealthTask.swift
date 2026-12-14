import UIKit

/// 今日健康任务展示模型 — 首页卡片 / 详情页共用
struct DailyHealthTask: Equatable {
    struct Row: Equatable {
        let label: String
        let value: String
    }

    let id: String
    let iconKey: String
    let title: String
    let shortTitle: String
    let desc: String
    let done: Bool
    /// 详情列表类型胶囊文案，统一为「监测任务」
    let category: String
    let planTime: String
    let actionRoute: String
    /// 字典 `monitorType.value`，用于「去完成」路由匹配与日志
    let monitorType: Int?
    let detailRows: [Row]
    /// 说明区块标题，接口 `title`（如「本餐食谱」）。正文为空时不展示。
    let instructionTitle: String?
    /// 说明正文，接口 `monitorSpecification`
    let instructions: String?
    let completedAt: String?
    /// 计划时段（详情页「计划时段」行，直接取接口 `mealTypeName`）
    let planPeriod: String?
    /// 首页任务行额外标签（餐次、进度、积分等）
    let extraTags: [String]
    /// 完成单次任务可获得积分（首页 `home_task_goal` 角标，对应接口 `quantity`）
    let rewardPoints: Int?
    /// 该监测 `type` 当天已获得积分（接口 `pointsEarned`，同 type 多条相同）
    let typePointsEarned: Int
    /// 首页列表副标题，如 `07:00｜已到今日血压监测`
    let homeSubtitle: String
    /// 详情页卡片主文案（白色信息区内）
    let detailMessage: String

    init(
        id: String,
        iconKey: String,
        title: String,
        shortTitle: String,
        desc: String,
        done: Bool,
        category: String,
        planTime: String,
        actionRoute: String,
        monitorType: Int? = nil,
        detailRows: [Row],
        instructionTitle: String? = nil,
        instructions: String?,
        completedAt: String?,
        planPeriod: String? = nil,
        extraTags: [String] = [],
        rewardPoints: Int? = nil,
        typePointsEarned: Int = 0,
        homeSubtitle: String = "",
        detailMessage: String = ""
    ) {
        self.id = id
        self.iconKey = iconKey
        self.title = title
        self.shortTitle = shortTitle
        self.desc = desc
        self.done = done
        self.category = category
        self.planTime = planTime
        self.actionRoute = actionRoute
        self.monitorType = monitorType
        self.detailRows = detailRows
        self.instructionTitle = instructionTitle
        self.instructions = instructions
        self.completedAt = completedAt
        self.planPeriod = planPeriod
        self.extraTags = extraTags
        self.rewardPoints = rewardPoints
        self.typePointsEarned = typePointsEarned
        self.homeSubtitle = homeSubtitle
        self.detailMessage = detailMessage
    }

    /// 是否存在可跳转的路由（与 `done` / isComplete 无关；无路由时「去完成」仍展示，点击不跳转）
    var hasNavigableRoute: Bool {
        !actionRoute.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    struct IconStyle {
        let systemName: String
        let background: UIColor
        let tint: UIColor
    }

    var iconStyle: IconStyle {
        Self.iconStyles[iconKey] ?? IconStyle(
            systemName: "checklist",
            background: UIColor(hexString: "#FFF3EE"),
            tint: .fdPrimary
        )
    }

    private static let iconStyles: [String: IconStyle] = [
        "pressure": .init(systemName: "heart", background: UIColor(hexString: "#FFF3DC"), tint: UIColor(hexString: "#B47300")),
        "glucose": .init(systemName: "drop", background: UIColor(hexString: "#FCE9E6"), tint: UIColor(hexString: "#E5564B")),
        "weight": .init(systemName: "scalemass", background: UIColor(hexString: "#E6F7EF"), tint: UIColor(hexString: "#1F9A6B")),
        "diet": .init(systemName: "fork.knife", background: UIColor(hexString: "#EBF1FA"), tint: UIColor(hexString: "#3D6FB8")),
        "exercise": .init(systemName: "figure.walk", background: UIColor(hexString: "#FFF3EE"), tint: .fdPrimary),
        "medicine": .init(systemName: "pills", background: UIColor(hexString: "#F3EEFF"), tint: UIColor(hexString: "#7C5CC4")),
        "supplement": .init(systemName: "cross.vial", background: UIColor(hexString: "#FFF3EE"), tint: UIColor(hexString: "#E55A2E")),
        "oxygen": .init(systemName: "lungs", background: UIColor(hexString: "#EAF3FF"), tint: UIColor(hexString: "#3D6FB8")),
        "sleep": .init(systemName: "moon.zzz.fill", background: UIColor(hexString: "#EEF0FF"), tint: UIColor(hexString: "#5B6FD8")),
        "water": .init(systemName: "drop.fill", background: UIColor(hexString: "#EAF3FF"), tint: UIColor(hexString: "#3D6FB8")),
        "temperature": .init(systemName: "thermometer", background: UIColor(hexString: "#E6F7EF"), tint: UIColor(hexString: "#2DB983")),
        "heart-rate": .init(systemName: "waveform.path.ecg", background: UIColor(hexString: "#FCE9E6"), tint: UIColor(hexString: "#E5564B")),
    ]
}

// MARK: - 「去完成」跳转（字典 monitorType 优先，本地路由表兜底）

extension DailyHealthTask {

    /// 点击「去完成」：打 log 区分「按钮无响应」与「路由匹配失败」
    func pushMonitorTaskRoute(source: String) {
        let tag = "[TodayMonitorTask][\(source)]"
        print("\(tag) tap taskId=\(id) type=\(monitorType.map(String.init) ?? "nil") done=\(done) actionRoute=\"\(actionRoute)\"")
        guard !done else {
            print("\(tag) skip: task already done")
            return
        }
        let route = actionRoute.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !route.isEmpty else {
            print("\(tag) skip: empty actionRoute — check dict monitorType match for type=\(monitorType.map(String.init) ?? "nil")")
            return
        }
        if FundePageURL.canOpen(route) {
            print("\(tag) FundePageURL.open \(route)")
            Task { @MainActor in
                FundePageURL.open(route, from: Self.topViewController())
            }
            return
        }
        print("\(tag) Router.push \(route)")
        Router.shared.push(route)
    }

    private static func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let root = base ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController
        if let nav = root as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = root as? UITabBarController, let selected = tab.selectedViewController {
            return topViewController(base: selected)
        }
        if let presented = root?.presentedViewController {
            return topViewController(base: presented)
        }
        return root
    }
}
