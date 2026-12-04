import UIKit
import SnapKit
import Combine

/// 体检报告列表。有报告时先授权并解锁，没有报告时直接进入。
final class MedicalReportsViewController: BaseViewController, MedicalReportFlow {

    private let viewModel = MedicalReportsViewModel()
    private var cancellables = Set<AnyCancellable>()
    private var prepareToken = 0
    private var needsGate = false

    private lazy var tableView: UITableView = {
        let table = UITableView(frame: .zero, style: .plain)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 120
        table.dataSource = self
        table.delegate = self
        table.register(MedicalReportCardCell.self, forCellReuseIdentifier: MedicalReportCardCell.reuseID)
        table.contentInset = UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0)
        return table
    }()

    private lazy var emptyView: FDEmptyStateView = {
        let view = FDEmptyStateView(
            style: .page,
            message: "暂无体检报告，可将体检报告拍照上传"
        )
        view.isHidden = true
        return view
    }()

    private lazy var loadingIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.color = .fdPrimary
        indicator.hidesWhenStopped = true
        return indicator
    }()

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        prepareToken += 1
        let token = prepareToken
        Task { await self.prepare(token) }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard needsGate else { return }
        needsGate = false
        Task { await self.runGate() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        lockMedicalReportsIfLeavingFlow()
    }

    override func setupUI() {
        title = "体检报告单"
        view.backgroundColor = .fdBg
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "plus"),
            style: .plain,
            target: self,
            action: #selector(openUpload)
        )
        navigationItem.rightBarButtonItem?.isEnabled = false

        view.addSubview(tableView)
        tableView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        view.addSubview(emptyView)
        emptyView.snp.makeConstraints { $0.edges.equalTo(tableView) }
        view.addSubview(loadingIndicator)
        loadingIndicator.snp.makeConstraints { $0.center.equalTo(tableView) }
    }

    override func bindViewModel() {
        viewModel.$phase
            .receive(on: DispatchQueue.main)
            .sink { [weak self] phase in
                self?.apply(phase)
            }
            .store(in: &cancellables)

        viewModel.$reports
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.tableView.reloadData()
            }
            .store(in: &cancellables)
    }

    private func prepare(_ token: Int) async {
        if MedicalReportAccessSession.shared.isUnlocked {
            await viewModel.load()
            return
        }
        loadingIndicator.startAnimating()
        tableView.isHidden = true
        emptyView.isHidden = true
        do {
            let hasReports = try await viewModel.hasAnyReport()
            guard token == prepareToken else { return }
            if !hasReports {
                MedicalReportAccessSession.shared.unlock()
                await viewModel.load()
                return
            }
            if view.window == nil {
                needsGate = true
                return
            }
            await runGate()
        } catch {
            guard token == prepareToken else { return }
            loadingIndicator.stopAnimating()
            showRetry(error.localizedDescription)
        }
    }

    private func runGate() async {
        let session = MedicalReportAccessSession.shared
        if !session.isAuthorizationGranted() {
            let allowed = await session.askAuthorization(from: self)
            guard allowed else {
                leave()
                return
            }
            session.grantAuthorization()
        }
        switch await session.evaluateDeviceOwner() {
        case .passed:
            session.unlock()
            await viewModel.load()
        case .cancelled:
            leave()
        case .unavailable:
            showAlert(title: nil, message: "请先在系统设置中设置锁屏密码") { [weak self] in
                self?.leave()
            }
        case .failed:
            showToastAlert("验证失败") { [weak self] in
                self?.leave()
            }
        }
    }

    private func apply(_ phase: MedicalReportsViewModel.Phase) {
        switch phase {
        case .checking:
            loadingIndicator.startAnimating()
            tableView.isHidden = true
            emptyView.isHidden = true
        case .empty:
            loadingIndicator.stopAnimating()
            tableView.isHidden = true
            emptyView.isHidden = false
            navigationItem.rightBarButtonItem?.isEnabled = true
        case .content:
            loadingIndicator.stopAnimating()
            emptyView.isHidden = true
            tableView.isHidden = false
            navigationItem.rightBarButtonItem?.isEnabled = true
        case .failed(let message):
            loadingIndicator.stopAnimating()
            tableView.isHidden = true
            emptyView.isHidden = true
            showRetry(message)
        }
    }

    private func showRetry(_ message: String) {
        let retry = UIAlertAction(title: "重试", style: .default) { [weak self] _ in
            self?.prepareToken += 1
            let token = self?.prepareToken ?? 0
            Task { await self?.prepare(token) }
        }
        let back = UIAlertAction(title: "返回", style: .cancel) { [weak self] _ in
            self?.leave()
        }
        showAlert(title: nil, message: message.isEmpty ? "加载失败，请重试" : message, actions: [back, retry])
    }

    private func showAlert(title: String?, message: String, then completion: @escaping () -> Void) {
        let action = UIAlertAction(title: "确定", style: .default) { _ in completion() }
        showAlert(title: title, message: message, actions: [action])
    }

    private func leave() {
        navigationController?.popViewController(animated: true)
    }

    @objc private func openUpload() {
        Router.shared.push("/me/medical-reports/upload", from: self)
    }

    private func open(_ report: MedicalReport) {
        switch report.reportStatus {
        case .incomplete, .parseFailed:
            guard let id = report.id else { return }
            Router.shared.push(
                "/me/medical-reports/upload",
                params: ["reportId": String(id)],
                from: self
            )
        default:
            guard let id = report.id else { return }
            Router.shared.push(
                "/me/medical-reports/detail",
                params: ["reportId": String(id)],
                from: self
            )
        }
    }
}

extension MedicalReportsViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.reports.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: MedicalReportCardCell.reuseID,
            for: indexPath
        ) as? MedicalReportCardCell else {
            return UITableViewCell()
        }
        let report = viewModel.reports[indexPath.row]
        cell.configure(report)
        cell.onAction = { [weak self] in
            self?.open(report)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        open(viewModel.reports[indexPath.row])
    }
}
