import UIKit
import SnapKit

/// 发货记录 / 自提记录列表（对齐 funde OrderShipmentRecordsView）
final class OrderShipmentRecordsViewController: BaseViewController {

    private let orderId: Int64
    private let isPickup: Bool

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let loadingIndicator = UIActivityIndicatorView(style: .medium)
    private let emptyView = FDEmptyStateView(style: .page, message: "暂无发货记录")

    private var detail: AppOrderDetailBO?
    private var dictionaryObserver: NSObjectProtocol?

    init(orderId: Int64, isPickup: Bool) {
        self.orderId = orderId
        self.isPickup = isPickup
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func setupUI() {
        title = isPickup ? "自提记录" : "发货记录"
        view.backgroundColor = .fdBg

        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.isLayoutMarginsRelativeArrangement = true
        contentStack.layoutMargins = UIEdgeInsets(top: 12, left: 16, bottom: 24, right: 16)
        scrollView.addSubview(contentStack)
        contentStack.snp.makeConstraints {
            $0.edges.equalToSuperview()
            $0.width.equalTo(scrollView.frameLayoutGuide)
        }
        scrollView.snp.makeConstraints { $0.edges.equalToSuperview() }

        loadingIndicator.hidesWhenStopped = true
        loadingIndicator.color = .fdPrimary
        view.addSubview(loadingIndicator)
        loadingIndicator.snp.makeConstraints { $0.center.equalToSuperview() }

        emptyView.isHidden = true
        view.addSubview(emptyView)
        emptyView.snp.makeConstraints { $0.edges.equalToSuperview() }
    }

    override func bindViewModel() {
        dictionaryObserver = NotificationCenter.default.addObserver(
            forName: DictionaryCacheService.didUpdateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard self?.detail != nil else { return }
            self?.render()
        }
        loadData()
    }

    deinit {
        if let dictionaryObserver {
            NotificationCenter.default.removeObserver(dictionaryObserver)
        }
    }

    private func loadData() {
        loadingIndicator.startAnimating()
        emptyView.isHidden = true
        scrollView.isHidden = true

        Task {
            do {
                let data = try await AppContainer.shared.orderService.getAppOrderDetail(orderId: orderId)
                await MainActor.run {
                    self.detail = data
                    self.loadingIndicator.stopAnimating()
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.loadingIndicator.stopAnimating()
                    self.emptyView.isHidden = false
                    self.emptyView.configure(message: "加载失败，请返回重试")
                }
            }
        }
    }

    private func render() {
        contentStack.arrangedSubviews.forEach {
            contentStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        guard let detail else {
            emptyView.isHidden = false
            emptyView.configure(message: isPickup ? "暂无自提记录" : "暂无发货记录")
            return
        }

        let lines = detail.logisticsLines
        guard !lines.isEmpty else {
            emptyView.isHidden = false
            emptyView.configure(message: isPickup ? "暂无自提记录" : "暂无发货记录")
            scrollView.isHidden = true
            return
        }

        scrollView.isHidden = false
        emptyView.isHidden = true
        for line in lines {
            let card = OrderDetailCardView()
            let taskView = OrderDetailShipmentTaskCardView()
            taskView.backgroundColor = .white
            taskView.configure(
                line: line,
                isPickup: isPickup,
                orderVendor: detail.logisticsVendor,
                orderChineseName: detail.logisticsChineseName
            )
            taskView.onCopyTracking = { [weak self] trackingNo in
                UIPasteboard.general.string = trackingNo
                self?.showToast("物流单号已复制")
            }
            taskView.onOpenTracking = { [weak self] in
                guard let self else { return }
                OrderLogisticsTracking.open(line: line, isPickup: self.isPickup, from: self)
            }
            card.addSubview(taskView)
            taskView.snp.makeConstraints { $0.edges.equalToSuperview() }
            contentStack.addArrangedSubview(card)
        }
    }

    private func showToast(_ message: String) {
        FDToast.show(message, duration: 1.2)
    }
}
