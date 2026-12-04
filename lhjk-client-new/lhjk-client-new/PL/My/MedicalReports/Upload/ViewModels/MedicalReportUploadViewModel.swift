import Foundation
import UIKit

struct MedicalReportUploadDraft: Equatable {
    let name: String
    let ext: String
    let mimeType: String
    let data: Data
}

@MainActor
final class MedicalReportUploadViewModel: ObservableObject {

    @Published private(set) var drafts: [MedicalReportUploadDraft] = []
    @Published private(set) var isSubmitting = false
    @Published private(set) var message: String?

    let existingReportId: Int64?
    private let service: MedicalReportService

    init(existingReportId: Int64?, service: MedicalReportService = .shared) {
        self.existingReportId = existingReportId
        self.service = service
    }

    func add(name: String, ext: String, mimeType: String, data: Data) {
        guard !data.isEmpty else { return }
        drafts.append(MedicalReportUploadDraft(name: name, ext: ext, mimeType: mimeType, data: data))
    }

    func remove(at index: Int) {
        guard drafts.indices.contains(index) else { return }
        drafts.remove(at: index)
    }

    func hasExistingReports() async throws -> Bool {
        let page = try await service.getPage(pageNum: 1, pageSize: 1)
        return page.hasReports
    }

    func submit() async -> Bool {
        guard !drafts.isEmpty else {
            message = "请先上传报告内容"
            return false
        }
        isSubmitting = true
        message = nil
        do {
            var files: [[String: Any]] = []
            for draft in drafts {
                let url = try await OSSManager.shared.upload(
                    data: draft.data,
                    folderName: "common",
                    ext: draft.ext,
                    mimeType: draft.mimeType
                )
                files.append([
                    "fileName": draft.name,
                    "fileUrl": url,
                    "fileSize": Double(draft.data.count),
                    "fileSuffix": draft.ext,
                ])
            }
            let saved = try await service.save(reportId: existingReportId, files: files)
            guard let reportId = saved.id ?? existingReportId else {
                throw MedicalReportService.MedicalReportServiceError.requestFailed("保存体检报告失败")
            }
            try await service.confirmUpload(reportId: reportId)
            isSubmitting = false
            return true
        } catch {
            isSubmitting = false
            message = error.localizedDescription
            return false
        }
    }
}
