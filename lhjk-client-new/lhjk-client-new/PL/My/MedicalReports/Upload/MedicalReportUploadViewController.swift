import UIKit
import SnapKit
import Combine
import UniformTypeIdentifiers

final class MedicalReportUploadViewController: BaseViewController, MedicalReportFlow, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIDocumentPickerDelegate {

    private let viewModel: MedicalReportUploadViewModel
    private var cancellables = Set<AnyCancellable>()
    private var didCheckAccess = false

    private let scrollView = UIScrollView()
    private let draftStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        return stack
    }()

    private let hintLabel: UILabel = {
        let label = UILabel()
        label.font = .fdFont(designSize: 14, weight: .regular)
        label.textColor = .fdSubtext
        label.numberOfLines = 0
        label.text = "请先拍照或选择要上传的体检报告"
        return label
    }()

    private let confirmButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("确认已上传完成体检报告", for: .normal)
        button.titleLabel?.font = .fdFont(designSize: 16, weight: .medium)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .fdPrimary
        button.layer.cornerRadius = 22
        return button
    }()

    init(reportId: Int64?) {
        self.viewModel = MedicalReportUploadViewModel(existingReportId: reportId)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        guard !didCheckAccess else { return }
        didCheckAccess = true
        Task { await self.ensureAccess() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        lockMedicalReportsIfLeavingFlow()
    }

    override func setupUI() {
        title = "上传体检报告"
        view.backgroundColor = .fdBg
        confirmButton.addTarget(self, action: #selector(confirmUpload), for: .touchUpInside)

        let actions = UIStackView(arrangedSubviews: [
            makeAction("拍照", action: #selector(takePhoto)),
            makeAction("上传图片", action: #selector(pickImage)),
            makeAction("上传文件", action: #selector(pickFile)),
        ])
        actions.axis = .horizontal
        actions.spacing = 8
        actions.distribution = .fillEqually

        view.addSubview(confirmButton)
        confirmButton.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(16)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-12)
            make.height.equalTo(44)
        }
        view.addSubview(scrollView)
        scrollView.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(confirmButton.snp.top).offset(-12)
        }
        let content = UIStackView(arrangedSubviews: [actions, hintLabel, draftStack])
        content.axis = .vertical
        content.spacing = 16
        scrollView.addSubview(content)
        content.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
            make.width.equalTo(scrollView).offset(-32)
        }
        updateConfirm()
    }

    private func ensureAccess() async {
        let session = MedicalReportAccessSession.shared
        if session.isUnlocked { return }
        view.isUserInteractionEnabled = false
        do {
            let hasReports = try await viewModel.hasExistingReports()
            if !hasReports {
                session.unlock()
                view.isUserInteractionEnabled = true
                return
            }
            if !session.isAuthorizationGranted() {
                let allowed = await session.askAuthorization(from: self)
                guard allowed else {
                    navigationController?.popViewController(animated: true)
                    return
                }
                session.grantAuthorization()
            }
            switch await session.evaluateDeviceOwner() {
            case .passed:
                session.unlock()
                view.isUserInteractionEnabled = true
            case .cancelled:
                navigationController?.popViewController(animated: true)
            case .unavailable:
                showToastAlert("请先在系统设置中设置锁屏密码") { [weak self] in
                    self?.navigationController?.popViewController(animated: true)
                }
            case .failed:
                showToastAlert("验证失败") { [weak self] in
                    self?.navigationController?.popViewController(animated: true)
                }
            }
        } catch {
            showToastAlert(error.localizedDescription) { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            }
        }
    }

    override func bindViewModel() {
        viewModel.$drafts
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reloadDrafts() }
            .store(in: &cancellables)
        viewModel.$message
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] message in
                self?.showToastAlert(message)
            }
            .store(in: &cancellables)
        viewModel.$isSubmitting
            .receive(on: DispatchQueue.main)
            .sink { [weak self] submitting in
                self?.confirmButton.isEnabled = !submitting && !(self?.viewModel.drafts.isEmpty ?? true)
                self?.confirmButton.alpha = self?.confirmButton.isEnabled == true ? 1 : 0.5
            }
            .store(in: &cancellables)
    }

    private func makeAction(_ title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .fdFont(designSize: 14, weight: .medium)
        button.setTitleColor(.fdPrimary, for: .normal)
        button.backgroundColor = .fdPrimarySoft
        button.layer.cornerRadius = 12
        button.snp.makeConstraints { $0.height.equalTo(44) }
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func reloadDrafts() {
        draftStack.arrangedSubviews.forEach {
            draftStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        hintLabel.isHidden = !viewModel.drafts.isEmpty
        for (index, draft) in viewModel.drafts.enumerated() {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 8
            let name = UILabel()
            name.font = .fdFont(designSize: 14, weight: .regular)
            name.textColor = .fdText
            name.text = draft.name
            name.numberOfLines = 2
            let remove = UIButton(type: .system)
            remove.setTitle("移除", for: .normal)
            remove.setTitleColor(.fdDanger, for: .normal)
            remove.titleLabel?.font = .fdFont(designSize: 14, weight: .regular)
            remove.tag = index
            remove.addTarget(self, action: #selector(removeDraft(_:)), for: .touchUpInside)
            row.addArrangedSubview(name)
            row.addArrangedSubview(remove)
            draftStack.addArrangedSubview(row)
        }
        updateConfirm()
    }

    private func updateConfirm() {
        let enabled = !viewModel.drafts.isEmpty && !viewModel.isSubmitting
        confirmButton.isEnabled = enabled
        confirmButton.alpha = enabled ? 1 : 0.5
    }

    @objc private func takePhoto() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            showToastAlert("当前设备无法拍照")
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func pickImage() {
        guard UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else { return }
        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func pickFile() {
        var types: [UTType] = [.pdf]
        if let doc = UTType(filenameExtension: "doc") { types.append(doc) }
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func removeDraft(_ sender: UIButton) {
        viewModel.remove(at: sender.tag)
    }

    @objc private func confirmUpload() {
        guard !viewModel.drafts.isEmpty else {
            showToastAlert("请先上传报告内容")
            return
        }
        Task {
            let ok = await viewModel.submit()
            guard ok else { return }
            showToastAlert("报告已上传，正在解析中") { [weak self] in
                self?.navigationController?.popViewController(animated: true)
            }
        }
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage
        guard let data = image?.jpegData(compressionQuality: 0.8) else { return }
        viewModel.add(name: "体检报告.jpg", ext: "jpg", mimeType: "image/jpeg", data: data)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        guard let data = try? Data(contentsOf: url) else {
            showToastAlert("文件暂时无法读取")
            return
        }
        let ext = url.pathExtension.lowercased()
        let mime: String
        switch ext {
        case "pdf": mime = "application/pdf"
        case "doc": mime = "application/msword"
        case "docx": mime = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        default: mime = "application/octet-stream"
        }
        viewModel.add(name: url.lastPathComponent, ext: ext.isEmpty ? "pdf" : ext, mimeType: mime, data: data)
    }
}
