import Foundation

@MainActor
final class MedicalReportsViewModel: ObservableObject {

    enum Phase: Equatable {
        case checking
        case empty
        case content
        case failed(String)
    }

    @Published private(set) var reports: [MedicalReport] = []
    @Published private(set) var phase: Phase = .checking

    private let service: MedicalReportService

    init(service: MedicalReportService = .shared) {
        self.service = service
    }

    func hasAnyReport() async throws -> Bool {
        let page = try await service.getPage(pageNum: 1, pageSize: 1)
        return page.hasReports
    }

    func load() async {
        phase = reports.isEmpty ? .checking : phase
        do {
            let items = try await fetchAll()
            reports = items
            phase = items.isEmpty ? .empty : .content
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func fetchAll() async throws -> [MedicalReport] {
        var pageNum = 1
        var all: [MedicalReport] = []
        var total = Int.max
        while all.count < total && pageNum <= 20 {
            let page = try await service.getPage(pageNum: pageNum, pageSize: 20)
            if pageNum == 1 {
                total = page.totalRecords ?? page.items.count
            }
            if page.items.isEmpty { break }
            all.append(contentsOf: page.items)
            if page.items.count < 20 { break }
            pageNum += 1
        }
        return all
    }
}
