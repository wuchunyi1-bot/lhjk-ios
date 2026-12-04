import UIKit
import SnapKit

final class MedicalReportCardCell: UITableViewCell {

    static let reuseID = "MedicalReportCardCell"

    var onAction: (() -> Void)?

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .fdSurface
        view.layer.cornerRadius = 12
        return view
    }()

    private let titleLabel = MedicalReportCardCell.makeLabel(size: 16, weight: .medium, color: .fdText)
    private let hospitalLabel = MedicalReportCardCell.makeLabel(size: 13, weight: .regular, color: .fdSubtext)
    private let badgeLabel: UILabel = {
        let label = UILabel()
        label.font = .fdFont(designSize: 12, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = 4
        label.clipsToBounds = true
        return label
    }()

    private let leftKey = MedicalReportCardCell.makeLabel(size: 12, weight: .regular, color: .fdMuted)
    private let leftValue = MedicalReportCardCell.makeLabel(size: 14, weight: .medium, color: .fdText)
    private let rightKey = MedicalReportCardCell.makeLabel(size: 12, weight: .regular, color: .fdMuted)
    private let rightValue = MedicalReportCardCell.makeLabel(size: 14, weight: .medium, color: .fdText)
    private let footerKey = MedicalReportCardCell.makeLabel(size: 12, weight: .regular, color: .fdMuted)
    private let footerValue = MedicalReportCardCell.makeLabel(size: 14, weight: .regular, color: .fdText)

    private let actionButton: UIButton = {
        let button = UIButton(type: .system)
        button.titleLabel?.font = .fdFont(designSize: 14, weight: .medium)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .fdPrimary
        button.layer.cornerRadius = 16
        button.contentEdgeInsets = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)
        return button
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        actionButton.addTarget(self, action: #selector(handleAction), for: .touchUpInside)

        let who = UIStackView(arrangedSubviews: [titleLabel, hospitalLabel])
        who.axis = .vertical
        who.spacing = 4

        let head = UIStackView(arrangedSubviews: [who, badgeLabel])
        head.axis = .horizontal
        head.alignment = .top
        head.spacing = 8

        let meta = UIStackView(arrangedSubviews: [
            metaColumn(leftKey, leftValue),
            metaColumn(rightKey, rightValue),
        ])
        meta.axis = .horizontal
        meta.distribution = .fillEqually
        meta.spacing = 12

        let footerText = UIStackView(arrangedSubviews: [footerKey, footerValue])
        footerText.axis = .vertical
        footerText.spacing = 4
        let footer = UIStackView(arrangedSubviews: [footerText, actionButton])
        footer.axis = .horizontal
        footer.alignment = .center
        footer.spacing = 12

        let stack = UIStackView(arrangedSubviews: [head, meta, footer])
        stack.axis = .vertical
        stack.spacing = 12

        contentView.addSubview(cardView)
        cardView.addSubview(stack)
        cardView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(16)
            make.bottom.equalToSuperview().offset(-12)
        }
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(16)
        }
        badgeLabel.snp.makeConstraints { make in
            make.height.equalTo(22)
        }
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        actionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func prepareForReuse() {
        super.prepareForReuse()
        onAction = nil
        actionButton.isEnabled = true
        actionButton.alpha = 1
    }

    func configure(_ report: MedicalReport) {
        titleLabel.text = report.displayTitle
        let hospital = report.medicalInstitutions?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        hospitalLabel.text = hospital.isEmpty ? "本地上传" : hospital

        switch report.reportStatus {
        case .incomplete:
            applyBadge("未上传完成", text: .fdWarning, background: .fdWarningSoft)
            setMeta(left: ("上传状态", "未上传完成"), right: ("已传页数", "\(report.fileNum ?? 0) 份"))
            setFooter(key: "提示", value: "请继续上传完整体检报告", action: "继续上传", enabled: true)
        case .parsing:
            applyBadge("正在解析体检报告中", text: .fdInfo, background: .fdInfoSoft)
            setMeta(left: ("上传状态", "正在解析体检报告中"), right: ("已传页数", "\(report.fileNum ?? 0) 份"))
            setFooter(key: "提示", value: "系统正在识别报告内容，请稍候", action: "解析中", enabled: false)
        case .parseFailed:
            applyBadge("解析失败", text: .fdDanger, background: .fdDangerSoft)
            setMeta(left: ("上传状态", "解析失败"), right: ("已传页数", "\(report.fileNum ?? 0) 份"))
            let hint = report.extractErrorMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
            setFooter(
                key: "提示",
                value: (hint?.isEmpty == false) ? hint! : "解析失败，请重新上传清晰完整的报告",
                action: "重新上传",
                enabled: true
            )
        default:
            let abnormal = report.abnormalNum ?? 0
            if abnormal > 0 {
                applyBadge("\(abnormal)项异常", text: .fdDanger, background: .fdDangerSoft)
            } else {
                applyBadge("未见异常", text: .fdSuccess, background: .fdSuccessSoft)
            }
            setMeta(
                left: ("体检日期", report.displayDate),
                right: ("检查项目", "\(report.checkProjectNum ?? 0)项")
            )
            setFooter(key: "解读状态", value: report.interpretLine, action: "查看详情", enabled: true)
        }
        let width = badgeLabel.intrinsicContentSize.width + 16
        badgeLabel.snp.remakeConstraints { make in
            make.height.equalTo(22)
            make.width.equalTo(width)
        }
    }

    private func setMeta(left: (String, String), right: (String, String)) {
        leftKey.text = left.0
        leftValue.text = left.1
        rightKey.text = right.0
        rightValue.text = right.1
    }

    private func setFooter(key: String, value: String, action: String, enabled: Bool) {
        footerKey.text = key
        footerValue.text = value
        actionButton.setTitle(action, for: .normal)
        actionButton.isEnabled = enabled
        actionButton.alpha = enabled ? 1 : 0.5
    }

    private func applyBadge(_ text: String, text color: UIColor, background: UIColor) {
        badgeLabel.text = text
        badgeLabel.textColor = color
        badgeLabel.backgroundColor = background
    }

    private func metaColumn(_ key: UILabel, _ value: UILabel) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [key, value])
        stack.axis = .vertical
        stack.spacing = 4
        return stack
    }

    @objc private func handleAction() {
        onAction?()
    }

    private static func makeLabel(size: CGFloat, weight: UIFont.Weight, color: UIColor) -> UILabel {
        let label = UILabel()
        label.font = .fdFont(designSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}
