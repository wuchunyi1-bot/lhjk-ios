import UIKit

/// 登录失效弹窗展示（PL）：由 `SceneDelegate` 注入 `SessionExpiryCoordinator.presentExpiredUI`
enum SessionExpiryPresenter {

    static func present(message: String, onRelogin: @escaping () -> Void) {
        guard let host = topViewController() else {
            onRelogin()
            return
        }

        if host is LoginViewController {
            onRelogin()
            return
        }

        if host is SessionExpirySheet || host.presentedViewController is SessionExpirySheet {
            return
        }

        let sheet = SessionExpirySheet(message: message)
        sheet.onRelogin = onRelogin
        host.present(sheet, animated: true)
    }

    private static func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let base = base ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController
        if let nav = base as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = base as? UITabBarController, let selected = tab.selectedViewController {
            return topViewController(base: selected)
        }
        if let presented = base?.presentedViewController {
            return topViewController(base: presented)
        }
        return base
    }
}

/// 融云 App Key 无法在当前进程更换时，提示用户重新打开应用。
enum RongCloudRelaunchPresenter {

    private static var isPresented = false

    static func present(message: String) {
        DispatchQueue.main.async {
            guard !isPresented else { return }
            guard let host = topViewController() else {
                exit(0)
            }
            isPresented = true
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in
                exit(0)
            })
            host.present(alert, animated: true)
        }
    }

    private static func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let base = base ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController
        if let nav = base as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = base as? UITabBarController, let selected = tab.selectedViewController {
            return topViewController(base: selected)
        }
        if let presented = base?.presentedViewController {
            return topViewController(base: presented)
        }
        return base
    }
}
