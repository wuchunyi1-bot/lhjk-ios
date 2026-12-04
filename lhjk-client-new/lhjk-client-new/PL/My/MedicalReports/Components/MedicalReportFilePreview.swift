import UIKit
import SnapKit
import Kingfisher
import QuickLook

@MainActor
final class MedicalReportFilePreviewPresenter {

    private var documentCoordinator: MedicalReportDocumentPreviewCoordinator?

    func present(_ file: MedicalReportFile, from viewController: UIViewController) {
        guard let raw = file.fileUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            viewController.showToastAlert("文件暂时无法预览")
            return
        }
        if file.isImage {
            let preview = MedicalReportImagePreviewController(url: url, title: file.fileName ?? "报告原件")
            viewController.navigationController?.pushViewController(preview, animated: true)
            return
        }
        let coordinator = MedicalReportDocumentPreviewCoordinator(fileName: file.fileName, suffix: file.resolvedSuffix)
        documentCoordinator = coordinator
        coordinator.start(url: url, from: viewController)
    }
}

private final class MedicalReportImagePreviewController: BaseViewController {

    private let imageURL: URL

    init(url: URL, title: String) {
        self.imageURL = url
        super.init(nibName: nil, bundle: nil)
        self.title = title
    }

    required init?(coder: NSCoder) { fatalError() }

    override func setupUI() {
        view.backgroundColor = .black
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        view.addSubview(imageView)
        imageView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        imageView.kf.setImage(with: imageURL)
    }
}

private final class MedicalReportDocumentPreviewCoordinator: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {

    private let fileName: String
    private let suffix: String
    private var localURL: URL?
    private weak var host: UIViewController?

    init(fileName: String?, suffix: String) {
        self.fileName = fileName?.isEmpty == false ? fileName! : "报告原件"
        self.suffix = suffix.isEmpty ? "pdf" : suffix
    }

    func start(url: URL, from viewController: UIViewController) {
        host = viewController
        Task { await self.download(url) }
    }

    private func download(_ url: URL) async {
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let safeName = fileName
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: ":", with: "_")
            let filename = safeName.lowercased().hasSuffix(".\(suffix)") ? safeName : "\(safeName).\(suffix)"
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
            try data.write(to: destination, options: .atomic)
            localURL = destination
            await MainActor.run { self.present() }
        } catch {
            await MainActor.run {
                self.host?.showToastAlert("文件暂时无法预览")
            }
        }
    }

    private func present() {
        guard let host, let localURL else { return }
        let item = MedicalReportPreviewItem(fileURL: localURL, title: fileName)
        guard QLPreviewController.canPreview(item) else {
            host.showToastAlert("文件暂时无法预览")
            return
        }
        let preview = QLPreviewController()
        preview.dataSource = self
        preview.delegate = self
        host.present(preview, animated: true)
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { localURL == nil ? 0 : 1 }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        MedicalReportPreviewItem(fileURL: localURL!, title: fileName)
    }

    func previewControllerDidDismiss(_ controller: QLPreviewController) {
        if let localURL {
            try? FileManager.default.removeItem(at: localURL)
        }
        localURL = nil
    }
}

private final class MedicalReportPreviewItem: NSObject, QLPreviewItem {
    let fileURL: URL
    let itemTitle: String
    init(fileURL: URL, title: String) {
        self.fileURL = fileURL
        self.itemTitle = title
    }
    var previewItemURL: URL? { fileURL }
    var previewItemTitle: String? { itemTitle }
}
