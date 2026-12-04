import Foundation

/// `GET /v1/medicalReport/getMedicalReportStatistics` 响应 `data`
/// Apifox: https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657297e0.md
struct MedicalReportStatisticsVO: Decodable, Equatable {
    /// 上传报告数
    let reportNum: Int?
    /// 异常报告数
    let abnormalReportNum: Int?
    /// 待解读份数
    let pendingInterpretNum: Int?
    /// 最近上传体检日期（月-日）
    let reportTime: String?
    /// 最近上传体检机构
    let medicalInstitutions: String?

    /// 「我的」健康管理 — 体检报告单行右侧文案
    var hubDetailText: String? {
        let uploaded = max(0, reportNum ?? 0)
        if uploaded > 0 {
            return "\(uploaded)份已上传"
        }
        let pending = max(0, pendingInterpretNum ?? 0)
        if pending > 0 {
            return "\(pending)份待解读"
        }
        return nil
    }
}

// MARK: - 列表 / 详情

/// 体检报告状态。详情字段：0 未上传完成，1 解析中，2 解析完成，3 待解读，4 已解读，5 解析失败。
enum MedicalReportStatus: Int {
    case incomplete = 0
    case parsing = 1
    case parsed = 2
    case awaitingInterpret = 3
    case interpreted = 4
    case parseFailed = 5
}

struct MedicalReportIndicator: Decodable, Equatable {
    let name: String?
    let value: String?
    let unit: String?
    let referenceRange: String?
    let categoryName: String?
    /// HIGH 偏高 / LOW 偏低 / ABNORMAL 异常
    let abnormalLevel: String?
    let resultStatus: String?

    var levelText: String? {
        switch abnormalLevel?.uppercased() {
        case "HIGH": return "偏高"
        case "LOW": return "偏低"
        case "ABNORMAL": return "异常"
        default:
            switch resultStatus?.uppercased() {
            case "NORMAL": return "正常"
            case "UNDETERMINED": return "无法判断"
            default: return nil
            }
        }
    }

    var isAbnormal: Bool {
        let level = abnormalLevel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !level.isEmpty { return true }
        return resultStatus?.uppercased() == "ABNORMAL"
    }
}

struct MedicalReportFile: Decodable, Equatable {
    let id: Int64?
    let fileName: String?
    let fileUrl: String?
    let fileSuffix: String?

    enum CodingKeys: String, CodingKey {
        case id, fileName, fileUrl, fileSuffix
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.medicalReportInt64(forKey: .id)
        fileName = try c.decodeIfPresent(String.self, forKey: .fileName)
        fileUrl = try c.decodeIfPresent(String.self, forKey: .fileUrl)
        fileSuffix = try c.decodeIfPresent(String.self, forKey: .fileSuffix)
    }

    var resolvedSuffix: String {
        let raw = fileSuffix?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        if !raw.isEmpty { return raw.replacingOccurrences(of: ".", with: "") }
        let ext = URL(string: fileUrl ?? "")?.pathExtension.lowercased() ?? ""
        return ext
    }

    var isImage: Bool {
        ["jpg", "jpeg", "png", "gif", "webp", "heic"].contains(resolvedSuffix)
    }
}

struct MedicalReport: Decodable, Equatable {
    let id: Int64?
    let reportTitle: String?
    let medicalInstitutions: String?
    let reportTime: String?
    let uploadTime: String?
    let abnormalNum: Int?
    let fileNum: Int?
    let checkProjectNum: Int?
    let status: Int?
    let extractErrorMessage: String?
    let aiInterpret: String?
    let manualInterpret: String?
    let abnormalIndicators: [MedicalReportIndicator]?
    let normalIndicators: [MedicalReportIndicator]?
    let fileList: [MedicalReportFile]?

    enum CodingKeys: String, CodingKey {
        case id, reportTitle, medicalInstitutions, reportTime, uploadTime
        case abnormalNum, fileNum, checkProjectNum, status, extractErrorMessage
        case aiInterpret, manualInterpret, abnormalIndicators, normalIndicators, fileList
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.medicalReportInt64(forKey: .id)
        reportTitle = try c.decodeIfPresent(String.self, forKey: .reportTitle)
        medicalInstitutions = try c.decodeIfPresent(String.self, forKey: .medicalInstitutions)
        reportTime = try c.decodeIfPresent(String.self, forKey: .reportTime)
        uploadTime = try c.decodeIfPresent(String.self, forKey: .uploadTime)
        abnormalNum = c.medicalReportInt(forKey: .abnormalNum)
        fileNum = c.medicalReportInt(forKey: .fileNum)
        checkProjectNum = c.medicalReportInt(forKey: .checkProjectNum)
        status = c.medicalReportInt(forKey: .status)
        extractErrorMessage = try c.decodeIfPresent(String.self, forKey: .extractErrorMessage)
        aiInterpret = try c.decodeIfPresent(String.self, forKey: .aiInterpret)
        manualInterpret = try c.decodeIfPresent(String.self, forKey: .manualInterpret)
        abnormalIndicators = try c.decodeIfPresent([MedicalReportIndicator].self, forKey: .abnormalIndicators)
        normalIndicators = try c.decodeIfPresent([MedicalReportIndicator].self, forKey: .normalIndicators)
        fileList = try c.decodeIfPresent([MedicalReportFile].self, forKey: .fileList)
    }

    var reportStatus: MedicalReportStatus? {
        status.flatMap(MedicalReportStatus.init(rawValue:))
    }

    var displayTitle: String {
        let title = reportTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? "体检报告" : title
    }

    var displayDate: String {
        let raw = (reportTime?.isEmpty == false ? reportTime : uploadTime) ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "--" }
        if let t = trimmed.firstIndex(of: "T") { return String(trimmed[..<t]) }
        if trimmed.count >= 10 { return String(trimmed.prefix(10)) }
        return trimmed
    }

    var statusText: String {
        switch reportStatus {
        case .incomplete: return "未上传完成"
        case .parsing: return "正在解析体检报告中"
        case .parsed: return "解析完成"
        case .awaitingInterpret: return "待解读"
        case .interpreted: return "已解读"
        case .parseFailed: return "解析失败"
        case nil: return ""
        }
    }

    /// 列表「解读状态」。接口没有单独的解读状态，用报告 status 对应。
    var interpretLine: String {
        switch reportStatus {
        case .parsed: return "未解读"
        case .awaitingInterpret: return "待解读"
        case .interpreted: return "解读已完成"
        default: return statusText
        }
    }
}

struct MedicalReportPage: Decodable, Equatable {
    let totalRecords: Int?
    let records: [MedicalReport]?

    enum CodingKeys: String, CodingKey {
        case totalRecords = "totalCount"
        case totalRecordsCN = "总记录数"
        case total
        case records = "list"
        case recordsCN = "数据集合"
        case rows
        case recordsEN = "records"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalRecords = c.medicalReportInt(forKey: .totalRecords)
            ?? c.medicalReportInt(forKey: .totalRecordsCN)
            ?? c.medicalReportInt(forKey: .total)
        records = (try? c.decodeIfPresent([MedicalReport].self, forKey: .records))
            ?? (try? c.decodeIfPresent([MedicalReport].self, forKey: .recordsCN))
            ?? (try? c.decodeIfPresent([MedicalReport].self, forKey: .rows))
            ?? (try? c.decodeIfPresent([MedicalReport].self, forKey: .recordsEN))
    }

    var items: [MedicalReport] { records ?? [] }

    var hasReports: Bool {
        !items.isEmpty || (totalRecords ?? 0) > 0
    }
}

struct MedicalReportInterpretEligibility: Decodable, Equatable {
    /// 1 无服务管理群，2 有群且次数为 0，3 有群且次数大于 0
    let state: Int?
    let remainingQuantity: Int?

    enum CodingKeys: String, CodingKey {
        case state, remainingQuantity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = c.medicalReportInt(forKey: .state)
        remainingQuantity = c.medicalReportInt(forKey: .remainingQuantity)
    }
}

private extension KeyedDecodingContainer {
    func medicalReportInt64(forKey key: Key) -> Int64? {
        if let value = try? decodeIfPresent(Int64.self, forKey: key) { return value }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            return Int64(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    func medicalReportInt(forKey key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Int64.self, forKey: key) { return Int(value) }
        if let text = try? decodeIfPresent(String.self, forKey: key) {
            return Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }
}
