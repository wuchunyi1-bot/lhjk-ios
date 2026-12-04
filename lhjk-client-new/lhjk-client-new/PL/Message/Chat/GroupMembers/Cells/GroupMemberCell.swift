import UIKit
import SnapKit
import Kingfisher

/// 群成员行 — 对齐 Figma 4565:9708：独立白卡 + 48 头像 + 姓名 + 角色标签
final class GroupMemberCell: UITableViewCell {

    static let reuseID = "GroupMemberCell"

    private let cardView: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 12
        v.clipsToBounds = true
        return v
    }()

    private let avatarBackground: UIView = {
        let v = UIView()
        v.clipsToBounds = true
        v.layer.cornerRadius = 24
        return v
    }()

    private let avatarGradient: CAGradientLayer = {
        let g = CAGradientLayer()
        g.colors = [
            UIColor(hexString: "#FFE2D6").cgColor,
            UIColor(hexString: "#FFEFE8").cgColor,
        ]
        g.startPoint = CGPoint(x: 0.5, y: 0)
        g.endPoint = CGPoint(x: 0.5, y: 1)
        return g
    }()

    private let avatarView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFill
        iv.clipsToBounds = true
        iv.layer.cornerRadius = 24
        iv.image = ChatBubbleStyle.defaultAvatarImage
        return iv
    }()

    private let nameLabel: UILabel = {
        let l = UILabel()
        l.font = .fdFont(designSize: 16, weight: .medium)
        l.textColor = UIColor(hexString: "#1F2430")
        return l
    }()

    private let selfRoleLabel: UILabel = {
        let l = UILabel()
        l.font = .fdFont(designSize: 12, weight: .regular)
        l.textColor = UIColor(hexString: "#535D72")
        l.text = "我"
        return l
    }()

    private let roleBadge = GroupMemberRoleBadgeView()

    /// 裁切容器。标签本身保持全文高度，只动画容器高度，避免文字被压扁或立刻重排。
    private let summaryClip: UIView = {
        let v = UIView()
        v.clipsToBounds = true
        v.isHidden = true
        return v
    }()

    private let summaryLabel: UILabel = {
        let l = UILabel()
        l.font = .fdFont(designSize: 14, weight: .regular)
        l.textColor = UIColor(hexString: "#535D72")
        l.numberOfLines = 0
        return l
    }()

    private var summaryHeightConstraint: Constraint?
    private var collapsedSummaryHeight: CGFloat = 0
    private var expandedSummaryHeight: CGFloat = 0

    private let summaryToggle: UIButton = {
        let b = UIButton(type: .system)
        b.titleLabel?.font = .fdFont(designSize: 14, weight: .regular)
        b.setTitleColor(.fdPrimary, for: .normal)
        b.contentHorizontalAlignment = .leading
        return b
    }()

    private var onToggleSummary: (() -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear

        avatarBackground.layer.insertSublayer(avatarGradient, at: 0)
        summaryToggle.addTarget(self, action: #selector(handleSummaryToggle), for: .touchUpInside)

        summaryClip.addSubview(summaryLabel)
        summaryLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        summaryLabel.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
        }

        let textStack = UIStackView(arrangedSubviews: [
            nameLabel, selfRoleLabel, roleBadge, summaryClip, summaryToggle
        ])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 8
        textStack.setCustomSpacing(8, after: nameLabel)

        contentView.addSubview(cardView)
        cardView.addSubview(avatarBackground)
        avatarBackground.addSubview(avatarView)
        cardView.addSubview(textStack)

        cardView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(16)
            make.bottom.equalToSuperview().offset(-12)
            make.height.greaterThanOrEqualTo(72)
        }

        avatarBackground.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(12)
            make.top.equalToSuperview().offset(12)
            make.size.equalTo(48)
            make.bottom.lessThanOrEqualToSuperview().inset(12)
        }
        avatarView.snp.makeConstraints { $0.edges.equalToSuperview() }

        textStack.snp.makeConstraints { make in
            make.leading.equalTo(avatarBackground.snp.trailing).offset(14)
            make.trailing.equalToSuperview().inset(12)
            make.top.equalToSuperview().offset(16)
            make.bottom.equalToSuperview().inset(16)
        }
        summaryClip.snp.makeConstraints { make in
            make.width.equalTo(textStack)
            summaryHeightConstraint = make.height.equalTo(0).constraint
        }
        summaryHeightConstraint?.isActive = false
        roleBadge.setContentHuggingPriority(.required, for: .horizontal)
        roleBadge.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        avatarGradient.frame = avatarBackground.bounds
    }

    func configure(
        _ member: ImSessionDetails,
        isSelf: Bool,
        summaryExpanded: Bool,
        textWidth: CGFloat,
        onToggleSummary: (() -> Void)? = nil
    ) {
        nameLabel.font = .fdFont(designSize: 16, weight: .medium)
        selfRoleLabel.font = .fdFont(designSize: 12, weight: .regular)
        summaryLabel.font = .fdFont(designSize: 14, weight: .regular)
        summaryToggle.titleLabel?.font = .fdFont(designSize: 14, weight: .regular)
        nameLabel.text = member.listDisplayName(isSelf: isSelf)
        self.onToggleSummary = onToggleSummary
        ChatBubbleStyle.applyAvatar(
            portraitUrl: member.portraitURL,
            label: UILabel(),
            imageView: avatarView
        )

        if isSelf {
            selfRoleLabel.isHidden = false
            roleBadge.isHidden = true
        } else {
            let role = member.displayRole
            selfRoleLabel.isHidden = true
            roleBadge.isHidden = role.isEmpty
            roleBadge.configure(title: role)
        }

        applySummary(member.summaryText, expanded: summaryExpanded, textWidth: textWidth)
    }

    /// 只改裁切高度和按钮文案。行高动画由列表在外部的动画块里触发布局。
    func setSummaryExpanded(_ expanded: Bool) {
        guard expandedSummaryHeight > 0 else { return }
        let showAll = expanded && !summaryToggle.isHidden
        summaryHeightConstraint?.update(offset: showAll ? expandedSummaryHeight : collapsedSummaryHeight)
        summaryToggle.setTitle(showAll ? "收起" : "查看更多", for: .normal)
    }

    private func applySummary(_ summary: String, expanded: Bool, textWidth: CGFloat) {
        let hasSummary = !summary.isEmpty && textWidth > 1
        summaryClip.isHidden = !hasSummary
        summaryLabel.text = hasSummary ? summary : nil
        summaryLabel.preferredMaxLayoutWidth = textWidth
        guard hasSummary else {
            collapsedSummaryHeight = 0
            expandedSummaryHeight = 0
            summaryHeightConstraint?.update(offset: 0)
            summaryHeightConstraint?.isActive = false
            summaryToggle.isHidden = true
            return
        }

        let font = summaryLabel.font ?? .fdFont(designSize: 14, weight: .regular)
        let collapsed = Self.textHeight(summary, width: textWidth, font: font, lines: 2)
        let expandedHeight = Self.textHeight(summary, width: textWidth, font: font, lines: 0)
        collapsedSummaryHeight = collapsed
        expandedSummaryHeight = max(expandedHeight, collapsed)
        let overflows = expandedHeight > collapsed + 1
        summaryToggle.isHidden = !overflows
        let showAll = expanded && overflows
        summaryToggle.setTitle(showAll ? "收起" : "查看更多", for: .normal)
        summaryHeightConstraint?.update(offset: showAll ? expandedSummaryHeight : collapsedSummaryHeight)
        summaryHeightConstraint?.activate()
    }

    @objc private func handleSummaryToggle() {
        onToggleSummary?()
    }

    private static func textHeight(_ text: String, width: CGFloat, font: UIFont, lines: Int) -> CGFloat {
        let label = UILabel()
        label.font = font
        label.text = text
        label.numberOfLines = lines
        label.lineBreakMode = .byWordWrapping
        return ceil(label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        avatarView.kf.cancelDownloadTask()
        avatarView.image = ChatBubbleStyle.defaultAvatarImage
        nameLabel.text = nil
        roleBadge.configure(title: "")
        roleBadge.isHidden = true
        selfRoleLabel.isHidden = true
        summaryLabel.text = nil
        summaryClip.isHidden = true
        summaryHeightConstraint?.update(offset: 0)
        summaryHeightConstraint?.isActive = false
        collapsedSummaryHeight = 0
        expandedSummaryHeight = 0
        summaryToggle.isHidden = true
        onToggleSummary = nil
    }
}

/// 医护角色标签 — Figma 4565:9818：奶油渐变 + 票券圆角 + `#862804` 字
private final class GroupMemberRoleBadgeView: UIView {

    private let fillGradient: CAGradientLayer = {
        let g = CAGradientLayer()
        g.colors = [
            UIColor(hexString: "#FFECC9").cgColor,
            UIColor(hexString: "#FFF7E3").cgColor,
        ]
        g.startPoint = CGPoint(x: 0, y: 0.5)
        g.endPoint = CGPoint(x: 1, y: 0.5)
        return g
    }()

    private let maskLayer = CAShapeLayer()

    private let label: UILabel = {
        let l = UILabel()
        l.font = .fdFont(designSize: 12, weight: .medium)
        l.textColor = UIColor(hexString: "#862804")
        return l
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.insertSublayer(fillGradient, at: 0)
        layer.mask = maskLayer
        addSubview(label)
        label.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 2, left: 6, bottom: 2, right: 6))
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(title: String) {
        label.font = .fdFont(designSize: 12, weight: .medium)
        label.text = title
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fillGradient.frame = bounds
        maskLayer.frame = bounds
        maskLayer.path = Self.ticketPath(in: bounds).cgPath
    }

    /// 左上 / 右下约 8pt，右上 / 左下约 1pt
    private static func ticketPath(in rect: CGRect) -> UIBezierPath {
        let large: CGFloat = 8
        let small: CGFloat = 1
        let path = UIBezierPath()
        path.move(to: CGPoint(x: rect.minX + large, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - small, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + small),
            controlPoint: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - large))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - large, y: rect.maxY),
            controlPoint: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + small, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - small),
            controlPoint: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + large))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + large, y: rect.minY),
            controlPoint: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.close()
        return path
    }
}
