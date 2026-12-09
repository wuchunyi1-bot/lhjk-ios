import SnapKit
import UIKit

/// 首页四个页签：推荐、健康服务、富德优选、健康知识。
final class HomeShelfBar: UIView {

    var onSelect: ((HomeShelf) -> Void)?

    private var buttons: [HomeShelf: ShelfTabButton] = [:]
    private let tabRow = UIStackView()
    private let indicator = UIView()
    private var selectedShelf: HomeShelf = .home

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .fdPrimary
        indicator.backgroundColor = .white
        indicator.layer.cornerRadius = 2

        tabRow.axis = .horizontal
        tabRow.alignment = .fill
        tabRow.distribution = .equalSpacing
        addSubview(tabRow)
        addSubview(indicator)
        tabRow.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalToSuperview().offset(16)
            make.trailing.equalToSuperview().offset(-16)
        }

        for shelf in HomeShelf.allCases {
            let button = ShelfTabButton(type: .system)
            button.setTitle(shelf.title, for: .normal)
            button.tag = HomeShelf.allCases.firstIndex(of: shelf) ?? 0
            button.addTarget(self, action: #selector(tapped(_:)), for: .touchUpInside)
            tabRow.addArrangedSubview(button)
            buttons[shelf] = button
        }
        setSelected(.home)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func frameOfButton(for shelf: HomeShelf) -> CGRect? {
        guard let button = buttons[shelf] else { return nil }
        layoutIfNeeded()
        return button.convert(button.bounds, to: self)
    }

    /// 页签文字的胶囊范围，停在导航条内部，不把下面的内容算进去。
    func frameOfTitleCapsule(for shelf: HomeShelf) -> CGRect? {
        guard let button = buttons[shelf] else { return nil }
        layoutIfNeeded()
        button.layoutIfNeeded()
        guard let title = button.titleLabel, title.bounds.width > 1, title.bounds.height > 1 else {
            return frameOfButton(for: shelf)
        }
        var rect = title.convert(title.bounds, to: self).insetBy(dx: -12, dy: -5)
        let limit = bounds.insetBy(dx: 0, dy: 4)
        rect = rect.intersection(limit)
        guard rect.width > 2, rect.height > 2 else { return nil }
        return rect
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        placeIndicator()
    }

    func setSelected(_ shelf: HomeShelf) {
        selectedShelf = shelf
        applyTabFonts()
        setNeedsLayout()
    }

    /// 横线跟在选中文字下面，不贴页签底边。18×4，与文字间距 1pt。
    private func placeIndicator() {
        guard let button = buttons[selectedShelf] else { return }
        button.layoutIfNeeded()
        guard let title = button.titleLabel, title.bounds.width > 1 else { return }
        let titleFrame = title.convert(title.bounds, to: self)
        let size = CGSize(width: 18, height: 4)
        indicator.bounds.size = size
        indicator.center = CGPoint(x: titleFrame.midX, y: titleFrame.maxY + 1 + size.height / 2)
    }

    /// 选中与未选中都是 16pt，只改字重。
    private func applyTabFonts() {
        for (item, button) in buttons {
            let selected = item == selectedShelf
            button.setTitleColor(selected ? .white : UIColor.white.withAlphaComponent(0.6), for: .normal)
            button.usesSelectedStyle = selected
        }
    }

    @objc private func tapped(_ sender: UIButton) {
        let index = sender.tag
        guard HomeShelf.allCases.indices.contains(index) else { return }
        let shelf = HomeShelf.allCases[index]
        setSelected(shelf)
        onSelect?(shelf)
    }
}

/// 系统按钮会在布局时把 `titleLabel.font` 收回默认字号，这里在布局后再写回。
private final class ShelfTabButton: UIButton {
    var usesSelectedStyle = false {
        didSet { applyShelfFont() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyShelfFont()
    }

    private func applyShelfFont() {
        let font: UIFont = usesSelectedStyle
            ? .fdFont(ofSize: 16, weight: .medium)
            : .fdFont(ofSize: 16, weight: .regular)
        guard let current = titleLabel?.font else {
            titleLabel?.font = font
            return
        }
        if current.fontName == font.fontName, abs(current.pointSize - font.pointSize) < 0.5 {
            return
        }
        titleLabel?.font = font
        invalidateIntrinsicContentSize()
    }
}
