import Combine
import SnapKit
import UIKit

/// 体重 H5 顶部体脂秤蓝牙横条 — 安装、状态刷新与会话生命周期
final class WeightScaleBleStatusCoordinator {

    static var topContentInset: CGFloat {
        WeightScaleBleStatusBarView.preferredHeight + 8
    }

    private weak var hostViewController: UIViewController?
    private let bleStatusBar = WeightScaleBleStatusBarView()
    private var cancellables = Set<AnyCancellable>()
    private let scaleService = ScaleBleSessionService.shared
    private let equipmentBindService: EquipmentBindService
    private var appearTask: Task<Void, Never>?
    private var lastNavigatedMonitorId: String?
    /// 体重首页还在，离开绑定页或回到前台后要恢复扫描
    private var wantsScan = false
    private(set) var isVisible: Bool = true

    init(equipmentBindService: EquipmentBindService = AppContainer.shared.equipmentBindService) {
        self.equipmentBindService = equipmentBindService
    }

    func install(in host: UIViewController) {
        hostViewController = host
        guard let hostView = host.view else { return }

        hostView.addSubview(bleStatusBar)
        bleStatusBar.isHidden = !isVisible
        bleStatusBar.snp.makeConstraints { make in
            make.top.equalTo(hostView.safeAreaLayoutGuide)
            make.leading.trailing.equalTo(hostView).inset(16)
            make.height.equalTo(WeightScaleBleStatusBarView.preferredHeight)
        }
        bleStatusBar.onPrimaryAction = { [weak self] in
            self?.handleStatusBarTap()
        }
        bleStatusBar.onRetryAction = { [weak self] in
            self?.handleRetryTap()
        }

        scaleService.statusPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isVisible else { return }
                self.refreshBleStatusBar()
            }
            .store(in: &cancellables)

        AppContainer.shared.bluetoothManager.statePublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self, self.isVisible else { return }
                if state == .poweredOn {
                    self.resumeScanIfWanted()
                }
                self.refreshBleStatusBar()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.wantsScan else { return }
                self.scaleService.stopWeightHostScanIfActive()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.resumeScanIfWanted()
            }
            .store(in: &cancellables)

        scaleService.syncedPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] payload in
                guard let self, self.isVisible else { return }
                self.handleBleSynced(payload)
            }
            .store(in: &cancellables)

        if isVisible {
            refreshBleStatusBar()
            bringStatusBarToFront(on: hostView)
        }
    }

    func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
        bleStatusBar.isHidden = !visible
        if visible {
            bringStatusBarToFront()
            onAppear()
        } else {
            onDisappear(isLeaving: false, stopScan: true)
        }
    }

    func bringStatusBarToFront(on hostView: UIView? = nil) {
        guard isVisible else { return }
        let container = hostView ?? hostViewController?.view
        container?.bringSubviewToFront(bleStatusBar)
    }

    func onAppear() {
        guard isVisible else { return }
        wantsScan = true
        appearTask?.cancel()
        appearTask = Task { @MainActor [weak self] in
            guard let self, self.isVisible, self.wantsScan else { return }
            guard !self.isBindPageCoveringHost() else { return }
            await self.scaleService.prepareWeightHostSession { [weak self] in
                guard let self else { return false }
                return self.isVisible
                    && self.wantsScan
                    && !self.isBindPageCoveringHost()
                    && UIApplication.shared.applicationState == .active
            }
            guard !Task.isCancelled, self.isVisible, self.wantsScan else { return }
            self.refreshBleStatusBar()
        }
    }

    /// 绑定页关掉后，体重页还在导航栈里就恢复按 MAC 扫描
    func resumeAfterBindPage() {
        resumeScanIfWanted()
    }

    /// - Parameters:
    ///   - stopScan: 关掉体重页、离开体重首页，或进入绑定页时停扫
    ///   - keepResumeRequest: 进入绑定页时先停扫，返回后还要恢复
    func onDisappear(isLeaving: Bool, stopScan: Bool = true, keepResumeRequest: Bool = false) {
        guard stopScan else { return }
        appearTask?.cancel()
        appearTask = nil
        if !keepResumeRequest {
            wantsScan = false
        }
        scaleService.stopWeightHostScanIfActive()
        guard isLeaving else { return }
        lastNavigatedMonitorId = nil
        scaleService.clearAutoScanPause()
    }

    // MARK: - Private

    private func handleBleSynced(_ payload: [String: Any]) {
        guard let monitorId = payload["monitorId"] as? String else { return }
        let trimmed = monitorId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != lastNavigatedMonitorId else { return }
        lastNavigatedMonitorId = trimmed

        let hasImpedance = Self.impedanceValue(from: payload) > 0

        Task { @MainActor [weak self] in
            guard let self, let host = self.hostViewController else { return }
            do {
                let data = try await self.equipmentBindService.fetchWeightHomePageData(monitorId: trimmed)
                guard self.hostViewController === host else { return }
                if hasImpedance {
                    guard let data else {
                        self.lastNavigatedMonitorId = nil
                        host.showToastAlert("暂无测量数据")
                        return
                    }
                    let vc = WeightScaleResultViewController(monitorId: trimmed, preloaded: data)
                    if let nav = host.navigationController {
                        nav.pushViewController(vc, animated: true)
                    } else {
                        Router.shared.push(
                            "/health/metrics/weight/scale/result",
                            params: ["monitorId": trimmed],
                            from: host
                        )
                    }
                } else {
                    Router.shared.push(
                        "/health/metrics/weight/detail",
                        params: ["monitorId": trimmed],
                        from: host
                    )
                }
            } catch {
                self.lastNavigatedMonitorId = nil
                host.showToastAlert(error.localizedDescription)
            }
        }
    }

    private static func impedanceValue(from payload: [String: Any]) -> Double {
        if let value = payload["impedance"] as? Double { return value }
        if let value = payload["impedance"] as? NSNumber { return value.doubleValue }
        if let value = payload["impedance"] as? Int { return Double(value) }
        if let value = payload["impedance"] as? String,
           let parsed = Double(value.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return parsed
        }
        return 0
    }

    private func refreshBleStatusBar() {
        let bluetooth = AppContainer.shared.bluetoothManager
        let status = scaleService.currentStatus(metric: "weight")

        switch bluetooth.state {
        case .poweredOff:
            bleStatusBar.configure(
                style: .bluetoothUnavailable,
                message: "请打开手机蓝牙后使用体脂秤",
                actionTitle: nil
            )
        case .unauthorized, .unsupported:
            bleStatusBar.configure(
                style: .bluetoothUnavailable,
                message: "请在系统设置中允许使用蓝牙",
                actionTitle: nil
            )
        case .poweredOn:
            if !status.bound {
                bleStatusBar.configure(
                    style: .unbound,
                    message: "您尚未绑定体脂秤",
                    actionTitle: "去绑定"
                )
            } else if status.reached {
                let name = status.deviceName.isEmpty ? "体脂秤" : status.deviceName
                bleStatusBar.configure(
                    style: .linked,
                    message: "\(name)·已连接",
                    actionTitle: nil
                )
            } else {
                bleStatusBar.configure(
                    style: .listening,
                    message: "正在连接，请轻踩唤醒设备",
                    actionTitle: nil
                )
            }
        default:
            bleStatusBar.configure(
                style: .bluetoothUnavailable,
                message: "蓝牙暂不可用",
                actionTitle: nil
            )
        }
    }

    private func handleStatusBarTap() {
        guard isVisible else { return }
        guard let host = hostViewController else { return }
        guard AppContainer.shared.bluetoothManager.state == .poweredOn else { return }
        Router.shared.push("/health/scale/devices", from: host)
    }

    private func resumeScanIfWanted() {
        guard wantsScan, isVisible else { return }
        guard !isBindPageCoveringHost() else { return }
        onAppear()
    }

    private func isBindPageCoveringHost() -> Bool {
        hostViewController?.navigationController?.topViewController is ScaleDeviceBindViewController
    }

    private func handleRetryTap() {
        guard isVisible else { return }
        let bluetooth = AppContainer.shared.bluetoothManager
        guard bluetooth.state == .poweredOn else { return }

        appearTask?.cancel()
        appearTask = Task { @MainActor [weak self] in
            guard let self, self.isVisible else { return }
            await self.scaleService.resumeScanAfterUserRetry()
            guard !Task.isCancelled, self.isVisible else { return }
            self.refreshBleStatusBar()
        }
    }
}
