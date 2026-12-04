import UIKit
import SnapKit
import Combine

final class MedicalReportDetailViewController: BaseViewController, MedicalReportFlow {

    private let viewModel: MedicalReportDetailViewModel
    private let opensInterpretation: Bool
    private var cancellables = Set<AnyCancellable>()
    private var didChooseInitialTab = false
    private let filePreview = MedicalReportFilePreviewPresenter()
    private var selectedTab = 0

    private let scrollView = UIScrollView()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        return stack
    }()

    private let titleLabel = MedicalReportDetailViewController.makeLabel(size: 18, weight: .medium, color: .fdText)
    private let metaLabel = MedicalReportDetailViewController.makeLabel(size: 13, weight: .regular, color: .fdSubtext)
    private let tagStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 8
        stack.alignment = .center
        return stack
    }()
    private let tabControl: UISegmentedControl = {
        let control = UISegmentedControl(items: ["数据指标", "AI解读"])
        control.selectedSegmentIndex = 0
        return control
    }()
    private let sectionTitle = MedicalReportDetailViewController.makeLabel(size: 18, weight: .medium, color: .fdText)
    private let sectionHint = MedicalReportDetailViewController.makeLabel(size: 12, weight: .regular, color: .fdSubtext)
    private let bodyStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        return stack
    }()
    private let disclaimerLabel = MedicalReportDetailViewController.makeLabel(size: 12, weight: .regular, color: .fdDanger)

    private let bottomButton: UIButton = {
        let button = UIButton(type: .system)
        button.titleLabel?.font = .fdFont(designSize: 16, weight: .medium)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .fdPrimary
        button.layer.cornerRadius = 22
        return button
    }()

    private let fileButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("查看原件", for: .normal)
        button.titleLabel?.font = .fdFont(designSize: 16, weight: .medium)
        button.setTitleColor(.fdPrimary, for: .normal)
        button.backgroundColor = .fdPrimarySoft
        button.layer.cornerRadius = 22
        return button
    }()

    init(reportId: Int64, opensInterpretation: Bool) {
        self.viewModel = MedicalReportDetailViewModel(reportId: reportId)
        self.opensInterpretation = opensInterpretation
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        Task { await self.prepare() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        lockMedicalReportsIfLeavingFlow()
    }

    override func setupUI() {
        title = "报告详情"
        view.backgroundColor = .fdBg
        disclaimerLabel.numberOfLines = 0
        disclaimerLabel.text = "以上内容由人工智能自动生成，仅供健康管理参考，不能作为疾病诊断或治疗依据。如有不适，请及时就医。"
        tabControl.addTarget(self, action: #selector(tabChanged), for: .valueChanged)
        bottomButton.addTarget(self, action: #selector(bottomTapped), for: .touchUpInside)
        fileButton.addTarget(self, action: #selector(showFiles), for: .touchUpInside)

        let hero = UIView()
        hero.backgroundColor = .fdSurface
        hero.layer.cornerRadius = 12
        let heroStack = UIStackView(arrangedSubviews: [titleLabel, metaLabel, tagStack])
        heroStack.axis = .vertical
        heroStack.spacing = 8
        hero.addSubview(heroStack)
        heroStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        contentStack.addArrangedSubview(hero)
        contentStack.addArrangedSubview(tabControl)
        contentStack.addArrangedSubview(sectionTitle)
        contentStack.addArrangedSubview(sectionHint)
        contentStack.addArrangedSubview(bodyStack)
        contentStack.addArrangedSubview(disclaimerLabel)
        contentStack.setCustomSpacing(4, after: sectionTitle)

        let bottom = UIStackView(arrangedSubviews: [fileButton, bottomButton])
        bottom.axis = .horizontal
        bottom.spacing = 12
        bottom.distribution = .fillEqually
        view.addSubview(bottom)
        bottom.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(16)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-12)
            make.height.equalTo(44)
        }
        scrollView.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(bottom.snp.top).offset(-12)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16))
            make.width.equalTo(scrollView).offset(-32)
        }
    }

    override func bindViewModel() {
        viewModel.$report
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.render() }
            .store(in: &cancellables)
        viewModel.$message
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] message in
                self?.showToastAlert(message)
            }
            .store(in: &cancellables)
    }

    private var preparing = false

    private func prepare() async {
        if preparing { return }
        preparing = true
        defer { preparing = false }
        if !MedicalReportAccessSession.shared.isUnlocked {
            let session = MedicalReportAccessSession.shared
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
            case .cancelled:
                navigationController?.popViewController(animated: true)
                return
            case .unavailable:
                showToastAlert("请先在系统设置中设置锁屏密码") { [weak self] in
                    self?.navigationController?.popViewController(animated: true)
                }
                return
            case .failed:
                showToastAlert("验证失败") { [weak self] in
                    self?.navigationController?.popViewController(animated: true)
                }
                return
            }
        }
        await viewModel.load()
    }

    private func render() {
        guard let report = viewModel.report else {
            titleLabel.text = "未找到该体检报告"
            metaLabel.text = nil
            sectionTitle.text = nil
            sectionHint.isHidden = true
            bottomButton.isHidden = true
            fileButton.isHidden = true
            return
        }
        titleLabel.text = report.displayTitle
        let hospital = report.medicalInstitutions?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        metaLabel.text = [hospital, report.displayDate].filter { !$0.isEmpty }.joined(separator: " · ")
        rebuildTags(report)
        updateTabs(report)
        renderBody(report)
        renderBottom(report)
    }

    private func updateTabs(_ report: MedicalReport) {
        let showManual = report.reportStatus == .interpreted
        let titles = showManual ? ["数据指标", "AI解读", "人工解读"] : ["数据指标", "AI解读"]
        if tabControl.numberOfSegments != titles.count {
            tabControl.removeAllSegments()
            for (index, title) in titles.enumerated() {
                tabControl.insertSegment(withTitle: title, at: index, animated: false)
            }
        }
        if !didChooseInitialTab {
            didChooseInitialTab = true
            selectedTab = (opensInterpretation && showManual) ? 2 : 0
        }
        if selectedTab >= tabControl.numberOfSegments { selectedTab = 0 }
        tabControl.selectedSegmentIndex = selectedTab
    }

    private func renderBody(_ report: MedicalReport) {
        bodyStack.arrangedSubviews.forEach {
            bodyStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        disclaimerLabel.isHidden = selectedTab != 1
        switch selectedTab {
        case 1:
            sectionTitle.text = "AI解读"
            sectionHint.text = "根据本次体检指标自动生成"
            sectionHint.isHidden = false
            let text = report.aiInterpret?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.isEmpty {
                bodyStack.addArrangedSubview(emptyCard(aiEmptyText(report)))
            } else {
                bodyStack.addArrangedSubview(textCard(label: "总体情况", body: text, tip: nil))
            }
        case 2:
            sectionTitle.text = "人工解读"
            sectionHint.isHidden = true
            let text = report.manualInterpret?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            bodyStack.addArrangedSubview(textCard(
                label: "医师解读意见",
                body: text.isEmpty ? "暂无人工解读" : text,
                tip: "解读内容仅供健康管理参考，不作为诊疗依据"
            ))
        default:
            sectionTitle.text = "数据指标"
            sectionHint.text = "异常指标优先展示"
            sectionHint.isHidden = false
            renderIndicators(report)
        }
    }

    private func renderIndicators(_ report: MedicalReport) {
        switch report.reportStatus {
        case .parsing:
            bodyStack.addArrangedSubview(emptyCard("正在解析体检报告中，识别完成后将展示指标"))
            return
        case .parseFailed:
            let message = report.extractErrorMessage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            bodyStack.addArrangedSubview(emptyCard(
                message.isEmpty ? "解析失败，请重新上传清晰完整的体检报告" : message
            ))
            return
        default:
            break
        }
        let abnormal = report.abnormalIndicators ?? []
        let normal = report.normalIndicators ?? []
        if abnormal.isEmpty && normal.isEmpty {
            bodyStack.addArrangedSubview(emptyCard("暂无结构化指标，可查看原件了解详情"))
            return
        }
        if !abnormal.isEmpty {
            bodyStack.addArrangedSubview(groupLabel("异常指标", color: .fdDanger))
            abnormal.forEach { bodyStack.addArrangedSubview(indicatorCard($0, abnormal: true)) }
        }
        if !normal.isEmpty {
            bodyStack.addArrangedSubview(groupLabel("正常指标", color: .fdSubtext))
            normal.forEach { bodyStack.addArrangedSubview(indicatorCard($0, abnormal: false)) }
        }
    }

    private func rebuildTags(_ report: MedicalReport) {
        tagStack.arrangedSubviews.forEach {
            tagStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        switch report.reportStatus {
        case .parsing:
            tagStack.addArrangedSubview(tag("正在解析体检报告中", text: .fdInfo, background: .fdInfoSoft))
        case .parseFailed:
            tagStack.addArrangedSubview(tag("解析失败", text: .fdDanger, background: .fdDangerSoft))
        default:
            let abnormal = report.abnormalNum ?? 0
            if abnormal > 0 {
                tagStack.addArrangedSubview(tag("\(abnormal)项异常", text: .fdDanger, background: .fdDangerSoft))
            } else {
                tagStack.addArrangedSubview(tag("未见异常", text: .fdSuccess, background: .fdSuccessSoft))
            }
            tagStack.addArrangedSubview(tag("\(report.checkProjectNum ?? 0)项检查", text: .fdInfo, background: .fdInfoSoft))
        }
        let spacer = UIView()
        tagStack.addArrangedSubview(spacer)
    }

    private func indicatorCard(_ item: MedicalReportIndicator, abnormal: Bool) -> UIView {
        let card = UIView()
        card.backgroundColor = .fdSurface
        card.layer.cornerRadius = 12
        card.clipsToBounds = true

        let name = MedicalReportDetailViewController.makeLabel(size: 16, weight: .medium, color: .fdText)
        name.text = item.name?.isEmpty == false ? item.name : "指标"
        let category = MedicalReportDetailViewController.makeLabel(size: 12, weight: .regular, color: .fdSubtext)
        let categoryText = item.categoryName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        category.text = categoryText
        category.isHidden = categoryText.isEmpty

        let badgeWrap = UIView()
        badgeWrap.layer.cornerRadius = 10
        badgeWrap.clipsToBounds = true
        let badge = UILabel()
        badge.font = .fdFont(designSize: 14, weight: .medium)
        badge.textAlignment = .center
        badge.text = item.levelText
        let level = item.levelText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        badgeWrap.isHidden = level.isEmpty
        if abnormal {
            badge.textColor = UIColor(hexString: "#DF0340")
            badgeWrap.backgroundColor = UIColor(hexString: "#FFEDED")
        } else if item.resultStatus?.uppercased() == "UNDETERMINED" {
            badge.textColor = UIColor(hexString: "#FF6637")
            badgeWrap.backgroundColor = UIColor(hexString: "#FFF0E0")
        } else {
            badge.textColor = UIColor(hexString: "#2EBA83")
            badgeWrap.backgroundColor = UIColor(hexString: "#E9F6F2")
        }
        badgeWrap.addSubview(badge)
        badge.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 2, left: 8, bottom: 2, right: 8))
        }

        let reading = item.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let numeric = Self.isNumericReading(reading)
        let value = MedicalReportDetailViewController.makeLabel(size: numeric ? 18 : 15, weight: numeric ? .medium : .regular, color: .fdText)
        let unitText = item.unit?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let unit = MedicalReportDetailViewController.makeLabel(size: 12, weight: .regular, color: .fdSubtext)
        unit.numberOfLines = 1
        if numeric {
            value.numberOfLines = 1
            value.setContentHuggingPriority(.required, for: .horizontal)
            value.text = reading.isEmpty ? "--" : reading
            unit.text = unitText
            unit.isHidden = unitText.isEmpty
        } else {
            value.numberOfLines = 0
            value.lineBreakMode = .byCharWrapping
            let body = NSMutableAttributedString(
                string: reading.isEmpty ? "--" : reading,
                attributes: [
                    .font: UIFont.fdFont(designSize: 15, weight: .regular),
                    .foregroundColor: UIColor.fdText,
                ]
            )
            if !unitText.isEmpty {
                body.append(NSAttributedString(
                    string: " \(unitText)",
                    attributes: [
                        .font: UIFont.fdFont(designSize: 12, weight: .regular),
                        .foregroundColor: UIColor.fdSubtext,
                    ]
                ))
            }
            value.attributedText = body
            unit.isHidden = true
        }

        let range = MedicalReportDetailViewController.makeLabel(size: 12, weight: .regular, color: .fdSubtext)
        let reference = item.referenceRange?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        range.text = reference.isEmpty ? nil : "参考范围 \(reference)"
        range.isHidden = reference.isEmpty

        let names = UIStackView(arrangedSubviews: [name, category])
        names.axis = .vertical
        names.spacing = 2
        card.addSubview(names)
        card.addSubview(badgeWrap)
        card.addSubview(value)
        card.addSubview(unit)
        card.addSubview(range)

        names.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.leading.equalToSuperview().offset(12)
            if badgeWrap.isHidden {
                make.trailing.lessThanOrEqualToSuperview().offset(-12)
            } else {
                make.trailing.lessThanOrEqualTo(badgeWrap.snp.leading).offset(-6)
            }
        }
        badgeWrap.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.trailing.equalToSuperview().offset(-8)
            make.height.greaterThanOrEqualTo(20)
        }
        value.snp.makeConstraints { make in
            make.top.equalTo(names.snp.bottom).offset(10)
            make.leading.equalToSuperview().offset(12)
            if !numeric {
                make.trailing.equalToSuperview().offset(-12)
            }
        }
        unit.snp.makeConstraints { make in
            make.leading.equalTo(value.snp.trailing).offset(4)
            make.lastBaseline.equalTo(value)
            make.trailing.lessThanOrEqualToSuperview().offset(-12)
        }
        if reference.isEmpty {
            value.snp.makeConstraints { make in
                make.bottom.equalToSuperview().offset(-12)
            }
        } else {
            range.snp.makeConstraints { make in
                make.top.equalTo(value.snp.bottom).offset(8)
                make.leading.equalToSuperview().offset(12)
                make.trailing.equalToSuperview().offset(-12)
                make.bottom.equalToSuperview().offset(-12)
            }
        }
        return card
    }

    /// 8.00、48.3、138/88 这类读数用数字字号；含中文的检查结论用正文字号并换行展示全文。
    private static func isNumericReading(_ text: String) -> Bool {
        guard !text.isEmpty else { return true }
        let pattern = #"^[<>≤≥]?\s*[+-]?\d+(\.\d+)?(\s*[/]\s*[+-]?\d+(\.\d+)?)?$"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    private func textCard(label: String, body: String, tip: String?) -> UIView {
        let card = UIView()
        card.backgroundColor = .fdSurface
        card.layer.cornerRadius = 12
        let title = MedicalReportDetailViewController.makeLabel(size: 13, weight: .medium, color: .fdSubtext)
        title.text = label
        title.isHidden = label.isEmpty
        let content = MedicalReportDetailViewController.makeLabel(size: 15, weight: .regular, color: .fdText)
        content.text = body
        var views: [UIView] = [title, content]
        if let tip {
            let tipLabel = MedicalReportDetailViewController.makeLabel(size: 12, weight: .regular, color: .fdMuted)
            tipLabel.text = tip
            views.append(tipLabel)
        }
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = 8
        card.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(14)
        }
        return card
    }

    private func emptyCard(_ text: String) -> UIView {
        textCard(label: "", body: text, tip: nil)
    }

    private func groupLabel(_ text: String, color: UIColor) -> UILabel {
        let label = MedicalReportDetailViewController.makeLabel(size: 13, weight: .medium, color: color)
        label.text = text
        return label
    }

    private func tag(_ text: String, text color: UIColor, background: UIColor) -> UILabel {
        let label = UILabel()
        label.font = .fdFont(designSize: 12, weight: .medium)
        label.textColor = color
        label.backgroundColor = background
        label.text = "  \(text)  "
        label.layer.cornerRadius = 10
        label.clipsToBounds = true
        return label
    }

    private func aiEmptyText(_ report: MedicalReport) -> String {
        switch report.reportStatus {
        case .parsing: return "正在解析体检报告中"
        case .parseFailed: return "解析失败，请重新上传清晰完整的体检报告"
        default: return "暂无 AI 解读"
        }
    }

    private func renderBottom(_ report: MedicalReport) {
        let files = report.fileList ?? []
        fileButton.isHidden = files.isEmpty
        switch report.reportStatus {
        case .incomplete:
            bottomButton.isHidden = false
            bottomButton.isEnabled = true
            bottomButton.setTitle("继续上传", for: .normal)
        case .parsing:
            bottomButton.isHidden = false
            bottomButton.isEnabled = false
            bottomButton.setTitle("解析中", for: .normal)
            bottomButton.alpha = 0.5
        case .parseFailed:
            bottomButton.isHidden = false
            bottomButton.isEnabled = true
            bottomButton.alpha = 1
            bottomButton.setTitle("重新上传", for: .normal)
        case .parsed, .awaitingInterpret:
            bottomButton.isHidden = false
            bottomButton.isEnabled = true
            bottomButton.alpha = 1
            bottomButton.setTitle("人工解读", for: .normal)
        case .interpreted:
            bottomButton.isHidden = false
            bottomButton.isEnabled = false
            bottomButton.alpha = 0.5
            bottomButton.setTitle("解读已完成", for: .normal)
        case nil:
            bottomButton.isHidden = true
        }
    }

    @objc private func tabChanged() {
        selectedTab = tabControl.selectedSegmentIndex
        if let report = viewModel.report { renderBody(report) }
    }

    @objc private func bottomTapped() {
        guard let report = viewModel.report else { return }
        switch report.reportStatus {
        case .incomplete, .parseFailed:
            Router.shared.push(
                "/me/medical-reports/upload",
                params: ["reportId": String(viewModel.reportId)],
                from: self
            )
        case .parsed, .awaitingInterpret:
            Task { await self.startInterpretation() }
        default:
            break
        }
    }

    private func startInterpretation() async {
        switch await viewModel.requestInterpretation() {
        case .needService:
            let buy = UIAlertAction(title: "去购买", style: .default) { [weak self] _ in
                guard let self else { return }
                Router.shared.push("/services", from: self)
            }
            let cancel = UIAlertAction(title: "我知道了", style: .cancel)
            showAlert(
                title: "请先购买健康管理服务",
                message: "您还没有服务管理群。购买健康管理服务后，即可申请人工解读。",
                actions: [cancel, buy]
            )
        case .exhausted:
            showAlert(
                title: "权益次数已用完",
                message: "当前人工解读权益次数已用完，暂时无法继续申请。",
                actions: [UIAlertAction(title: "我知道了", style: .default)]
            )
        case .confirm(let remaining):
            let name = viewModel.report?.displayTitle ?? "体检报告"
            let ok = UIAlertAction(title: "确认扣除", style: .default) { [weak self] _ in
                Task { await self?.submitInterpretation() }
            }
            let cancel = UIAlertAction(title: "取消", style: .cancel)
            showAlert(
                title: "扣除权益次数",
                message: "将把「\(name)」发送到服务管理群，由医师人工解读，并扣除 1 次权益。\n当前剩余 \(remaining) 次。",
                actions: [cancel, ok]
            )
        case .message(let text):
            showToastAlert(text)
        }
    }

    private func submitInterpretation() async {
        if let error = await viewModel.confirmInterpretation() {
            showToastAlert(error)
        } else {
            showToastAlert("已扣除 1 次权益")
        }
    }

    @objc private func showFiles() {
        let files = viewModel.report?.fileList ?? []
        guard !files.isEmpty else { return }
        if files.count == 1 {
            filePreview.present(files[0], from: self)
            return
        }
        let sheet = UIAlertController(title: "查看原件", message: nil, preferredStyle: .actionSheet)
        for file in files {
            sheet.addAction(UIAlertAction(title: file.fileName ?? "报告原件", style: .default) { [weak self] _ in
                guard let self else { return }
                self.filePreview.present(file, from: self)
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(sheet, animated: true)
    }

    private static func makeLabel(size: CGFloat, weight: UIFont.Weight, color: UIColor) -> UILabel {
        let label = UILabel()
        label.font = .fdFont(designSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}
