import Foundation

/// 体检报告 — `GET /v1/medicalReport/getMedicalReportStatistics`
final class MedicalReportService {

    static let shared = MedicalReportService()

    private init() {}

    enum MedicalReportServiceError: LocalizedError {
        case requestFailed(String)

        var errorDescription: String? {
            switch self {
            case .requestFailed(let message): return message
            }
        }
    }

    /// 统计当前用户体检报告
    func getMedicalReportStatistics(userId: String? = nil) async throws -> MedicalReportStatisticsVO {
        var parameters: [String: Any]?
        if let userId {
            let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                parameters = ["userId": trimmed]
            }
        }

        print("[MedicalReportService] getMedicalReportStatistics userId=\(parameters?["userId"] as? String ?? "nil")")

        let response: APIResponse<MedicalReportStatisticsVO> = try await APIManager.shared.getAsync(
            path: "/v1/medicalReport/getMedicalReportStatistics",
            parameters: parameters,
            responseType: APIResponse<MedicalReportStatisticsVO>.self
        )

        guard response.isSuccess, let statistics = response.data else {
            print(
                "[MedicalReportService] getMedicalReportStatistics ✗ code=\(response.code) msg=\(response.msg ?? "")"
            )
            throw MedicalReportServiceError.requestFailed(response.msg ?? "获取体检报告统计失败")
        }

        print(
            "[MedicalReportService] getMedicalReportStatistics ✓ reportNum=\(statistics.reportNum.map(String.init) ?? "nil") "
                + "pending=\(statistics.pendingInterpretNum.map(String.init) ?? "nil")"
        )
        return statistics
    }

    /// 分页列表。不传 userId，由登录 token 识别当前用户。
    func getPage(pageNum: Int, pageSize: Int = 20) async throws -> MedicalReportPage {
        let response: APIResponse<MedicalReportPage> = try await APIManager.shared.getAsync(
            path: "/v1/medicalReport/getMedicalReportPageList",
            parameters: [
                "pageNum": String(pageNum),
                "pageSize": String(pageSize),
            ],
            responseType: APIResponse<MedicalReportPage>.self
        )
        guard response.isSuccess, let page = response.data else {
            throw MedicalReportServiceError.requestFailed(response.msg ?? "获取体检报告失败")
        }
        return page
    }

    func getDetail(id: Int64) async throws -> MedicalReport {
        let response: APIResponse<MedicalReport> = try await APIManager.shared.getAsync(
            path: "/v1/medicalReport/getMedicalReportDetail",
            parameters: ["id": String(id)],
            responseType: APIResponse<MedicalReport>.self
        )
        guard response.isSuccess, let report = response.data else {
            throw MedicalReportServiceError.requestFailed(response.msg ?? "获取体检报告详情失败")
        }
        return report
    }

    func save(reportId: Int64?, files: [[String: Any]]) async throws -> MedicalReport {
        var parameters: [String: Any] = ["fileList": files]
        if let reportId {
            parameters["id"] = reportId
        }
        let response: APIResponse<MedicalReport> = try await APIManager.shared.postAsync(
            path: "/v1/medicalReport/saveOrUpdateMedicalReport",
            parameters: parameters,
            responseType: APIResponse<MedicalReport>.self
        )
        guard response.isSuccess, let report = response.data else {
            throw MedicalReportServiceError.requestFailed(response.msg ?? "保存体检报告失败")
        }
        return report
    }

    func confirmUpload(reportId: Int64) async throws {
        let response: APIResponse<EmptyResponse> = try await APIManager.shared.postAsync(
            path: "/v1/medicalReport/confirmUploadComplete",
            parameters: ["reportId": reportId],
            responseType: APIResponse<EmptyResponse>.self
        )
        guard response.isSuccess else {
            throw MedicalReportServiceError.requestFailed(response.msg ?? "确认上传失败")
        }
    }

    func interpretationEligibility() async throws -> MedicalReportInterpretEligibility {
        let response: APIResponse<MedicalReportInterpretEligibility> = try await APIManager.shared.getAsync(
            path: "/v1/medicalReport/getInterpretationEligibility",
            responseType: APIResponse<MedicalReportInterpretEligibility>.self
        )
        guard response.isSuccess, let eligibility = response.data else {
            throw MedicalReportServiceError.requestFailed(response.msg ?? "查询解读资格失败")
        }
        return eligibility
    }

    func applyInterpretation(reportId: Int64) async throws {
        let response: APIResponse<EmptyResponse> = try await APIManager.shared.postQueryAsync(
            path: "/v1/medicalReport/applyInterpretation",
            parameters: ["reportId": String(reportId)],
            responseType: APIResponse<EmptyResponse>.self
        )
        guard response.isSuccess else {
            throw MedicalReportServiceError.requestFailed(response.msg ?? "申请解读失败")
        }
    }
}
