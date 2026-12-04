import Foundation

@MainActor
final class MedicalReportDetailViewModel: ObservableObject {

    @Published private(set) var report: MedicalReport?
    @Published private(set) var isLoading = false
    @Published private(set) var message: String?

    let reportId: Int64
    private let service: MedicalReportService

    init(reportId: Int64, service: MedicalReportService = .shared) {
        self.reportId = reportId
        self.service = service
    }

    func load() async {
        isLoading = report == nil
        message = nil
        do {
            report = try await service.getDetail(id: reportId)
            isLoading = false
        } catch {
            isLoading = false
            message = error.localizedDescription
        }
    }

    func requestInterpretation() async -> InterpretationRequest {
        do {
            let eligibility = try await service.interpretationEligibility()
            switch eligibility.state {
            case 1:
                return .needService
            case 2:
                return .exhausted
            case 3:
                return .confirm(eligibility.remainingQuantity ?? 0)
            default:
                return .message("暂时无法申请解读")
            }
        } catch {
            return .message(error.localizedDescription)
        }
    }

    func confirmInterpretation() async -> String? {
        do {
            try await service.applyInterpretation(reportId: reportId)
            await load()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    enum InterpretationRequest {
        case needService
        case exhausted
        case confirm(Int)
        case message(String)
    }
}
