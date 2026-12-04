import LocalAuthentication
import UIKit

/// 体检报告本次访问是否已解锁。回到「我的」后失效。授权是否允许记在本机当前账号下。
@MainActor
final class MedicalReportAccessSession {

    static let shared = MedicalReportAccessSession()

    private(set) var isUnlocked = false
    private let defaults = UserDefaults.standard

    private init() {}

    func unlock() {
        isUnlocked = true
    }

    func lock() {
        isUnlocked = false
    }

    func isAuthorizationGranted() -> Bool {
        guard let userId = currentUserId else { return false }
        return defaults.bool(forKey: storageKey(userId))
    }

    func grantAuthorization() {
        guard let userId = currentUserId else { return }
        defaults.set(true, forKey: storageKey(userId))
    }

    /// 调起系统的人脸、指纹或锁屏密码。取消视为未通过。
    func evaluateDeviceOwner() async -> MedicalReportLockResult {
        let context = LAContext()
        context.localizedCancelTitle = "取消"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return .unavailable
        }
        do {
            let passed = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "打开体检报告前，请使用手机的人脸、指纹或系统密码"
            )
            return passed ? .passed : .cancelled
        } catch let laError as LAError {
            switch laError.code {
            case .userCancel, .appCancel, .systemCancel:
                return .cancelled
            case .passcodeNotSet, .biometryNotEnrolled, .biometryNotAvailable:
                return .unavailable
            default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    func askAuthorization(from viewController: UIViewController) async -> Bool {
        await withCheckedContinuation { continuation in
            let alert = UIAlertController(
                title: "授权系统密码",
                message: "查看体检报告需要确认是您本人。「富德健康」想使用手机的人脸、指纹或系统密码。",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "不允许", style: .cancel) { _ in
                continuation.resume(returning: false)
            })
            alert.addAction(UIAlertAction(title: "允许", style: .default) { _ in
                continuation.resume(returning: true)
            })
            viewController.present(alert, animated: true)
        }
    }

    private var currentUserId: String? {
        UserManager.shared.resolvedUserId
    }

    private func storageKey(_ userId: String) -> String {
        "fd_medical_report_system_auth.\(userId)"
    }
}

enum MedicalReportLockResult {
    case passed
    case cancelled
    case unavailable
    case failed
}

protocol MedicalReportFlow: AnyObject {}

extension MedicalReportFlow where Self: UIViewController {
    @MainActor
    func lockMedicalReportsIfLeavingFlow() {
        guard isMovingFromParent || isBeingDismissed else { return }
        let remains = navigationController?.viewControllers.contains { vc in
            vc !== self && vc is MedicalReportFlow
        } ?? false
        if !remains {
            MedicalReportAccessSession.shared.lock()
        }
    }
}
