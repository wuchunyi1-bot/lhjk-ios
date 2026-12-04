import UIKit
import SnapKit
import Combine

/// 群成员列表 — 聊天详情右上角入口
final class GroupMembersViewController: BaseViewController {

    private let viewModel: GroupMembersViewModel
    private var cancellables = Set<AnyCancellable>()
    private var expandedMemberIds = Set<String>()

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.backgroundColor = .clear
        tv.separatorStyle = .none
        tv.showsVerticalScrollIndicator = false
        tv.register(GroupMemberCell.self, forCellReuseIdentifier: GroupMemberCell.reuseID)
        tv.dataSource = self
        tv.delegate = self
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 84
        tv.contentInset = UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0)
        tv.contentInsetAdjustmentBehavior = .never
        return tv
    }()

    private lazy var emptyView: FDEmptyStateView = {
        let v = FDEmptyStateView(style: .page, message: "暂无群成员")
        v.isHidden = true
        return v
    }()

    private lazy var loadingIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.color = .fdPrimary
        indicator.hidesWhenStopped = true
        return indicator
    }()

    init(groupId: String) {
        self.viewModel = GroupMembersViewModel(groupId: groupId)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        Task { await viewModel.loadMembers() }
    }

    override func refreshForSeniorMode() {
        super.refreshForSeniorMode()
        tableView.reloadData()
    }

    override func setupUI() {
        title = "群成员"
        view.backgroundColor = .fdBg

        view.addSubview(tableView)
        tableView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }

        view.addSubview(emptyView)
        emptyView.snp.makeConstraints { $0.edges.equalTo(tableView) }

        view.addSubview(loadingIndicator)
        loadingIndicator.snp.makeConstraints { $0.center.equalToSuperview() }
    }

    override func bindViewModel() {
        viewModel.$isLoading
            .receive(on: DispatchQueue.main)
            .sink { [weak self] loading in
                guard let self else { return }
                if loading {
                    self.loadingIndicator.startAnimating()
                    self.tableView.isHidden = true
                    self.emptyView.isHidden = true
                    self.title = "群成员"
                } else {
                    self.loadingIndicator.stopAnimating()
                    self.tableView.isHidden = self.viewModel.isEmpty
                    self.emptyView.isHidden = !self.viewModel.isEmpty
                    self.updateTitle(count: self.viewModel.members.count)
                }
            }
            .store(in: &cancellables)

        viewModel.$members
            .receive(on: DispatchQueue.main)
            .sink { [weak self] members in
                guard let self else { return }
                self.tableView.reloadData()
                self.updateTitle(count: members.count)
            }
            .store(in: &cancellables)

        viewModel.toastPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] msg in
                self?.showToastAlert(msg)
            }
            .store(in: &cancellables)
    }

    private func updateTitle(count: Int) {
        title = viewModel.isLoading ? "群成员" : "群成员(\(count))"
    }
}

extension GroupMembersViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.members.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: GroupMemberCell.reuseID,
            for: indexPath
        ) as? GroupMemberCell else {
            return UITableViewCell()
        }
        let member = viewModel.members[indexPath.row]
        let key = memberKey(member, row: indexPath.row)
        let textWidth = max(0, tableView.bounds.width - 16 - 16 - 12 - 48 - 14 - 12)
        cell.configure(
            member,
            isSelf: viewModel.isSelf(member),
            summaryExpanded: expandedMemberIds.contains(key),
            textWidth: textWidth
        ) { [weak self] in
            self?.toggleSummary(key: key, at: indexPath)
        }
        return cell
    }

    private func memberKey(_ member: ImSessionDetails, row: Int) -> String {
        let id = member.userId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !id.isEmpty { return id }
        return "row-\(row)-\(member.displayName)"
    }

    private func toggleSummary(key: String, at indexPath: IndexPath) {
        guard indexPath.row < viewModel.members.count else { return }
        let expanded: Bool
        if expandedMemberIds.contains(key) {
            expandedMemberIds.remove(key)
            expanded = false
        } else {
            expandedMemberIds.insert(key)
            expanded = true
        }
        guard let cell = tableView.cellForRow(at: indexPath) as? GroupMemberCell else { return }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
            self.tableView.beginUpdates()
            cell.setSummaryExpanded(expanded)
            cell.contentView.layoutIfNeeded()
            self.tableView.endUpdates()
        }
    }
}
