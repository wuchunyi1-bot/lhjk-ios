import LocalAuthentication
import UIKit
import WebKit

/// 底部铺到屏幕底，不再把 Home 指示条的安全区交给网页。
private final class EdgeBottomWebView: WKWebView {
    override var safeAreaInsets: UIEdgeInsets {
        var insets = super.safeAreaInsets
        insets.bottom = 0
        return insets
    }
}

/// 通用 WebView 页面 — 加载指定 URL，并注入 FundeBridge / FundeNative
class WebViewController: BaseViewController {

    private let urlString: String
    private let pageTitle: String?
    private let enablesWeightBle: Bool
    /// 打开后盖住网页，直到 `setWebContentCovered(false)`。
    private let coversWebContent: Bool
    /// 先不加载网页，等调用 `loadInitialRequest()`。体检报告用来先做门禁。
    private let defersInitialLoad: Bool
    private var didStartLoad = false
    /// 健康知识详情。有值时导航栏右侧展示功能按钮（分享 / 复制链接）。
    private let knowledgeShare: KnowledgeShareContext?
    private var isSharingKnowledge = false
    private weak var knowledgeMoreButton: UIButton?
    private var knowledgeShareReturnObserver: NSObjectProtocol?
    /// WebView 顶部预留高度（如体重蓝牙横条），不含 safe area
    var topContentInset: CGFloat = 0
    private weak var previousPopGestureDelegate: UIGestureRecognizerDelegate?

    private var bridge: FundeNativeBridge?
    private var weightBleCoordinator: WeightScaleBleStatusCoordinator?
    private var scriptHandlerProxy: WeakScriptMessageHandler?
    private var didLogInitialLayout = false
    private var chromeLocalizationTokens: [NSObjectProtocol] = []

    // MARK: - UI

    private lazy var webView: WKWebView = {
        let userContent = WKUserContentController()
        let proxy = WeakScriptMessageHandler(target: self)
        self.scriptHandlerProxy = proxy
        userContent.add(proxy, name: FundeNativeBridge.packageHandlerName)
        userContent.add(proxy, name: FundeNativeBridge.handlerName)

        let routeScriptSource = """
        (function() {
            function notifyRouteChange() {
                try {
                    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.FundeNative) {
                        window.webkit.messageHandlers.FundeNative.postMessage({
                            action: 'routeChanged',
                            params: { url: window.location.href }
                        });
                    }
                } catch(e) {}
            }
            window.addEventListener('hashchange', notifyRouteChange);
            window.addEventListener('popstate', notifyRouteChange);
            var originalPushState = history.pushState;
            if (originalPushState) {
                history.pushState = function() {
                    var result = originalPushState.apply(this, arguments);
                    notifyRouteChange();
                    return result;
                };
            }
            var originalReplaceState = history.replaceState;
            if (originalReplaceState) {
                history.replaceState = function() {
                    var result = originalReplaceState.apply(this, arguments);
                    notifyRouteChange();
                    return result;
                };
            }
            document.addEventListener('focusin', function(e) {
                var target = e.target;
                if (!target || !target.getAttribute) { return; }
                var type = (target.getAttribute('type') || '').toLowerCase();
                if (type === 'time' || type === 'date' || type === 'datetime-local') {
                    try {
                        if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.FundeNative) {
                            window.webkit.messageHandlers.FundeNative.postMessage({
                                action: 'localizeDateTimeChrome'
                            });
                        }
                    } catch (err) {}
                }
            }, true);
        })();
        """
        let userScript = WKUserScript(
            source: routeScriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        userContent.addUserScript(userScript)

        let config = WKWebViewConfiguration()
        config.userContentController = userContent
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        let wv = EdgeBottomWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = self
        wv.allowsBackForwardNavigationGestures = true
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        return wv
    }()

    private let progressView: UIProgressView = {
        let p = UIProgressView(progressViewStyle: .default)
        p.trackTintColor = .clear
        p.progressTintColor = .fdPrimary
        return p
    }()

    private let indicator: UIActivityIndicatorView = {
        let i: UIActivityIndicatorView
        i = UIActivityIndicatorView(style: .medium)
        i.hidesWhenStopped = true
        return i
    }()

    private let contentCover: UIView = {
        let view = UIView()
        view.backgroundColor = .fdBg
        view.isHidden = true
        return view
    }()

    private let contentCoverIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.hidesWhenStopped = true
        return indicator
    }()

    // MARK: - Init

    init(
        urlString: String,
        title: String? = nil,
        enablesWeightBle: Bool = false,
        knowledgeShare: KnowledgeShareContext? = nil,
        coversWebContent: Bool = false,
        defersInitialLoad: Bool = false
    ) {
        self.urlString = H5Config.normalizedH5URLString(urlString)
        self.pageTitle = title
        self.coversWebContent = coversWebContent
        self.defersInitialLoad = defersInitialLoad
        self.knowledgeShare = knowledgeShare
        let impliesWeight = Self.urlImpliesWeightMetric(self.urlString)
        self.enablesWeightBle = enablesWeightBle || impliesWeight
        super.init(nibName: nil, bundle: nil)
        if self.enablesWeightBle {
            let isInitialWeightHome = Self.isWeightHomePageURL(URL(string: self.urlString))
            topContentInset = isInitialWeightHome ? WeightScaleBleStatusCoordinator.topContentInset : 0
            let coordinator = WeightScaleBleStatusCoordinator()
            coordinator.setVisible(isInitialWeightHome)
            weightBleCoordinator = coordinator
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = pageTitle
        setupBackNavigation()
        setupKnowledgeShareButton()
        bridge = FundeNativeBridge(
            webView: webView,
            hostViewController: self,
            enablesWeightBle: enablesWeightBle
        )
        webView.addObserver(self, forKeyPath: #keyPath(WKWebView.estimatedProgress), options: .new, context: nil)
        webView.addObserver(self, forKeyPath: #keyPath(WKWebView.url), options: [.new, .old], context: nil)
        webView.addObserver(self, forKeyPath: #keyPath(WKWebView.canGoBack), options: .new, context: nil)
        installSystemChromeLocalization()
    }

    private func installSystemChromeLocalization() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            UIResponder.keyboardWillShowNotification,
            UIResponder.keyboardDidShowNotification,
            UITextField.textDidBeginEditingNotification,
        ]
        chromeLocalizationTokens = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                WebViewSystemChromeLocalizer.localizeVisibleChrome()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    WebViewSystemChromeLocalizer.localizeVisibleChrome()
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    WebViewSystemChromeLocalizer.localizeVisibleChrome()
                }
            }
        }
    }

    private func refreshSystemChromeLocalization() {
        WebViewSystemChromeLocalizer.localizeVisibleChrome()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        installPopGestureDelegateIfNeeded()
        weightBleCoordinator?.onAppear()
        refreshSystemChromeLocalization()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // 授权弹窗也走消失回调。这时停掉加载，体检报告 H5 就无法回传门禁结果。
        if !(presentedViewController is UIAlertController) {
            webView.stopLoading()
        }
        restorePopGestureDelegateIfNeeded()
        let leaving = isMovingFromParent || isBeingDismissed
        let enteringBind = isEnteringScaleBindPage
        weightBleCoordinator?.onDisappear(
            isLeaving: leaving,
            stopScan: leaving || enteringBind,
            keepResumeRequest: enteringBind && !leaving
        )
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if enablesWeightBle {
            weightBleCoordinator?.bringStatusBarToFront(on: view)
        }
        if coversWebContent, !contentCover.isHidden {
            view.bringSubviewToFront(contentCover)
        }
        guard !didLogInitialLayout else { return }
        didLogInitialLayout = true
        logNavigationEvent(
            "initialLayout",
            params: [
                "viewBounds": "\(view.bounds)",
                "webViewFrame": "\(webView.frame)",
                "safeAreaInsets": "\(view.safeAreaInsets)",
            ]
        )
    }

    override func setupUI() {
        view.backgroundColor = .fdBg

        view.addSubview(webView)
        view.addSubview(progressView)
        view.addSubview(indicator)

        webView.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalToSuperview()
            make.top.equalTo(view.safeAreaLayoutGuide).offset(topContentInset)
        }
        progressView.snp.makeConstraints { make in
            if enablesWeightBle {
                make.top.equalTo(view.safeAreaLayoutGuide).offset(topContentInset)
            } else {
                make.top.equalTo(view.safeAreaLayoutGuide)
            }
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.height.equalTo(2)
        }
        indicator.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        if coversWebContent {
            view.addSubview(contentCover)
            contentCover.addSubview(contentCoverIndicator)
            contentCover.snp.makeConstraints { make in
                make.edges.equalTo(webView)
            }
            contentCoverIndicator.snp.makeConstraints { make in
                make.center.equalToSuperview()
            }
            setWebContentCovered(true)
        }

        if enablesWeightBle {
            weightBleCoordinator?.install(in: self)
        }

        if !defersInitialLoad {
            loadInitialRequest()
        }
    }

    /// 延迟加载时，门禁通过或确认没有报告后再调用。
    func loadInitialRequest() {
        guard !didStartLoad else { return }
        guard let url = URL(string: urlString) else {
            logNavigationEvent(
                "invalidURL",
                params: ["rawLength": urlString.count]
            )
            return
        }
        didStartLoad = true
        logNavigationEvent(
            "loadRequest",
            url: url,
            params: [
                "webViewFrame": "\(webView.frame)",
                "allowsJavaScript": webView.configuration.defaultWebpagePreferences.allowsContentJavaScript,
            ]
        )
        indicator.startAnimating()
        var request = URLRequest(url: url)
        if Self.shouldBypassCache(for: url) {
            request.cachePolicy = .reloadIgnoringLocalCacheData
            logNavigationEvent(
                "loadRequestBypassCache",
                url: url,
                params: ["reason": "h5-host"]
            )
        }
        webView.load(request)
    }

    func setPageIndicatorAnimating(_ animating: Bool) {
        if animating {
            indicator.startAnimating()
        } else {
            indicator.stopAnimating()
        }
    }

    /// 盖住或露出网页。盖住时拦截点击，导航栏返回仍然可用。
    func setWebContentCovered(_ covered: Bool) {
        guard coversWebContent else { return }
        contentCover.isHidden = !covered
        if covered {
            view.bringSubviewToFront(contentCover)
            contentCoverIndicator.startAnimating()
        } else {
            contentCoverIndicator.stopAnimating()
        }
    }

    /// H5 部署后 hash 文件名会变；WKWebView 若缓存旧 index.html 会引用已删除的 JS，nginx 回退 HTML 导致白屏。
    private static func shouldBypassCache(for url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host.contains("lianhaojiankang.com") || host.hasSuffix(".lhjk.com")
    }

    deinit {
        if let knowledgeShareReturnObserver {
            NotificationCenter.default.removeObserver(knowledgeShareReturnObserver)
        }
        chromeLocalizationTokens.forEach { NotificationCenter.default.removeObserver($0) }
        bridge?.detach()
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: FundeNativeBridge.packageHandlerName)
        controller.removeScriptMessageHandler(forName: FundeNativeBridge.handlerName)
        webView.removeObserver(self, forKeyPath: #keyPath(WKWebView.estimatedProgress))
        webView.removeObserver(self, forKeyPath: #keyPath(WKWebView.url))
        webView.removeObserver(self, forKeyPath: #keyPath(WKWebView.canGoBack))
    }

    private static func urlImpliesWeightMetric(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return false }
        let fragment = url.fragment ?? ""
        let path = fragment.split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
        return FundePageURL.isWeightH5Path(path)
    }

    func resumeWeightHostScanAfterBindPage() {
        weightBleCoordinator?.resumeAfterBindPage()
    }

    private var isEnteringScaleBindPage: Bool {
        if navigationController?.topViewController is ScaleDeviceBindViewController { return true }
        if transitionCoordinator?.viewController(forKey: .to) is ScaleDeviceBindViewController { return true }
        return false
    }

    /// 判断 URL 是否为体重 H5 首页（`#/weight`）
    static func isWeightHomePageURL(_ url: URL?) -> Bool {
        guard let url = url else { return false }
        let rawPath: String
        if let fragment = url.fragment, !fragment.isEmpty {
            let withoutHash = fragment.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
            rawPath = withoutHash.components(separatedBy: "?").first ?? ""
        } else {
            rawPath = url.path
        }
        let normalized = rawPath
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return normalized == "weight"
    }

    func handleURLChanged(_ url: URL?) {
        updateWeightBleVisibility(for: url)
    }

    /// 根据当前 web 页面路由动态控制体重蓝牙横条显示/隐藏及蓝牙开关
    func updateWeightBleVisibility(for url: URL?) {
        guard enablesWeightBle, let coordinator = weightBleCoordinator else { return }
        let isWeightHome = Self.isWeightHomePageURL(url)
        coordinator.setVisible(isWeightHome)

        let targetInset: CGFloat = isWeightHome ? WeightScaleBleStatusCoordinator.topContentInset : 0
        guard topContentInset != targetInset else { return }
        topContentInset = targetInset

        guard isViewLoaded else { return }
        webView.snp.updateConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(targetInset)
        }
        progressView.snp.updateConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(targetInset)
        }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    // MARK: - Back Navigation

    private func setupKnowledgeShareButton() {
        guard knowledgeShare != nil else { return }
        let button = UIButton(type: .system)
        let image = UIImage(systemName: "ellipsis")?
            .withConfiguration(UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold))
        button.setImage(image, for: .normal)
        button.tintColor = .fdText
        button.accessibilityLabel = "更多"
        button.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
        button.addTarget(self, action: #selector(handleKnowledgeMoreTapped), for: .touchUpInside)
        knowledgeMoreButton = button
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: button)
        guard knowledgeShareReturnObserver == nil else { return }
        knowledgeShareReturnObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.finishKnowledgeShareIfNeeded()
            }
        }
    }

    @objc private func handleKnowledgeMoreTapped() {
        guard knowledgeShare != nil, !isSharingKnowledge else { return }
        let sheet = KnowledgeArticleActionSheet()
        sheet.onShare = { [weak self] in
            self?.handleKnowledgeShareTapped()
        }
        sheet.onCopyLink = { [weak self] in
            self?.copyKnowledgeLink()
        }
        present(sheet, animated: true)
    }

    private func copyKnowledgeLink() {
        guard let share = knowledgeShare else { return }
        let link = Self.shareWebpageURL(contentId: share.contentId)
        guard !link.isEmpty else { return }
        UIPasteboard.general.string = link
        showToastAlert("链接已复制")
    }

    @objc private func handleKnowledgeShareTapped() {
        guard let share = knowledgeShare, !isSharingKnowledge else { return }
        guard WeChatSDKManager.shared.isWeChatInstalled else {
            showToastAlert("请先安装微信")
            return
        }
        isSharingKnowledge = true
        knowledgeMoreButton?.isEnabled = false
        let contentId = share.contentId
        Task { await self.recordKnowledgeShare(contentId: contentId) }
        let imageUrl = share.imageUrl
        Task { [weak self] in
            let thumb = await Self.loadShareThumb(from: imageUrl)
            await MainActor.run {
                self?.sendKnowledgeShare(share, thumb: thumb)
            }
        }
    }

    private func sendKnowledgeShare(_ share: KnowledgeShareContext, thumb: UIImage?) {
        let title = share.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = WeChatMiniProgramSharePayload(
            webpageURL: Self.shareWebpageURL(contentId: share.contentId),
            path: share.miniProgramPath,
            title: title.isEmpty ? "健康知识" : title,
            hdImage: thumb,
            miniProgramType: WeChatConfig.knowledgeShareMiniProgramType
        )
        WeChatSDKManager.shared.shareMiniProgram(payload) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success:
                Task { @MainActor in self.finishKnowledgeShare() }
            case .failure(let error):
                Task { @MainActor in
                    self.finishKnowledgeShare()
                    if error != .userCancelled {
                        self.showToastAlert(error.localizedDescription)
                    }
                }
            }
        }
    }

    /// 点击「分享」立刻累计次数，不等微信回调，也不等回到 App。
    private func recordKnowledgeShare(contentId: String) async {
        do {
            try await ColumnContentService.shared.recordShare(contentId: contentId)
        } catch {
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            await MainActor.run {
                self.showToastAlert(message.isEmpty ? "记录分享失败" : message)
            }
        }
    }

    /// 微信 `onResp` 有时在回到 App 后不会再到。回到前台即恢复按钮，避免一直点不动。
    @MainActor
    private func finishKnowledgeShareIfNeeded() {
        guard isSharingKnowledge else { return }
        finishKnowledgeShare()
    }

    @MainActor
    private func finishKnowledgeShare() {
        isSharingKnowledge = false
        knowledgeMoreButton?.isEnabled = true
        knowledgeMoreButton?.isUserInteractionEnabled = true
    }

    /// 低版本微信打开的网页不带登录 token。
    private static func shareWebpageURL(contentId: String) -> String {
        let raw = H5Config.contentDetailPageURL(contentId: contentId).absoluteString
        guard var components = URLComponents(string: raw) else { return raw }
        let fragment = components.fragment ?? ""
        let parts = fragment.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = String(parts.first ?? "")
        let query = parts.count > 1 ? String(parts[1]) : ""
        let kept = query
            .split(separator: "&")
            .filter { !$0.hasPrefix("token=") }
            .joined(separator: "&")
        components.fragment = kept.isEmpty ? path : "\(path)?\(kept)"
        return components.string ?? raw
    }

    private static func loadShareThumb(from rawURL: String?) async -> UIImage? {
        guard let raw = rawURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw) else { return nil }
        return await withCheckedContinuation { continuation in
            URLSession.shared.dataTask(with: url) { data, _, _ in
                let image = data.flatMap { UIImage(data: $0) }
                continuation.resume(returning: image)
            }.resume()
        }
    }

    private func setupBackNavigation() {
        navigationItem.hidesBackButton = true
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: .fdNavBack,
            style: .plain,
            target: self,
            action: #selector(handleBackTapped)
        )
    }

    private func installPopGestureDelegateIfNeeded() {
        guard let gesture = navigationController?.interactivePopGestureRecognizer else { return }
        if previousPopGestureDelegate == nil {
            previousPopGestureDelegate = gesture.delegate
        }
        gesture.delegate = self
        syncInteractivePopGesture()
    }

    private func restorePopGestureDelegateIfNeeded() {
        guard let gesture = navigationController?.interactivePopGestureRecognizer else { return }
        guard gesture.delegate === self else { return }
        gesture.isEnabled = true
        gesture.delegate = previousPopGestureDelegate
        previousPopGestureDelegate = nil
    }

    /// H5 还有历史时关掉原生右滑，让网页自己的边缘返回跟手；到入口页再打开原生右滑。
    private func syncInteractivePopGesture() {
        guard let gesture = navigationController?.interactivePopGestureRecognizer else { return }
        guard gesture.delegate === self else { return }
        gesture.isEnabled = !webView.canGoBack
    }

    @objc private func handleBackTapped() {
        handleBackNavigation()
    }

    private func handleBackNavigation() {
        if webView.canGoBack {
            webView.goBack()
            return
        }
        leaveWebViewContainer()
    }

    private func leaveWebViewContainer() {
        if let navigationController,
           navigationController.viewControllers.count > 1,
           navigationController.topViewController === self {
            navigationController.popViewController(animated: true)
            return
        }
        if presentingViewController != nil {
            dismiss(animated: true)
            return
        }
        navigationController?.popViewController(animated: true)
    }

    // MARK: - KVO

    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        if keyPath == #keyPath(WKWebView.estimatedProgress) {
            let progress = Float(webView.estimatedProgress)
            progressView.progress = progress
            progressView.isHidden = progress >= 1.0
        } else if keyPath == #keyPath(WKWebView.url) {
            updateWeightBleVisibility(for: webView.url)
        } else if keyPath == #keyPath(WKWebView.canGoBack) {
            syncInteractivePopGesture()
        } else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
        }
    }
}

// MARK: - WKScriptMessageHandler

extension WebViewController: WKScriptMessageHandler {

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == FundeNativeBridge.packageHandlerName
                || message.name == FundeNativeBridge.handlerName else { return }
        bridge?.handle(message: message.body)
        if let body = message.body as? [String: Any],
           (body["action"] as? String) == "routeChanged" {
            DispatchQueue.main.async { [weak self] in
                self?.syncInteractivePopGesture()
            }
        }
    }
}

// MARK: - WKNavigationDelegate

extension WebViewController: WKNavigationDelegate {

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        logNavigationEvent("didStartProvisionalNavigation", url: webView.url)
    }

    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        logNavigationEvent("didReceiveServerRedirect", url: webView.url)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        logNavigationEvent(
            "decidePolicyForAction",
            url: navigationAction.request.url,
            params: ["navigationType": navigationAction.navigationType.rawValue]
        )
        updateWeightBleVisibility(for: navigationAction.request.url ?? webView.url)
        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        let response = navigationResponse.response
        var params: [String: Any?] = [
            "mimeType": response.mimeType ?? "nil",
            "expectedContentLength": response.expectedContentLength,
            "isForMainFrame": navigationResponse.isForMainFrame,
            "webViewURL": Self.redactedURLString(webView.url?.absoluteString),
        ]
        if let httpResponse = response as? HTTPURLResponse {
            params["statusCode"] = httpResponse.statusCode
            params["contentType"] = httpResponse.value(forHTTPHeaderField: "Content-Type") ?? "nil"
        }
        logNavigationEvent(
            "decidePolicyForResponse",
            url: response.url,
            params: params
        )
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        logNavigationEvent("didCommit", url: webView.url)
        updateWeightBleVisibility(for: webView.url)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        indicator.stopAnimating()
        logNavigationEvent(
            "didFinish",
            url: webView.url,
            params: [
                "estimatedProgress": webView.estimatedProgress,
                "title": webView.title ?? "nil",
            ]
        )
        updateWeightBleVisibility(for: webView.url)
        syncInteractivePopGesture()
        refreshSystemChromeLocalization()
        if enablesWeightBle {
            ScaleBleSessionService.shared.publishStatus()
        }
        runDomDiagnostics(webView: webView, label: "domDiagnostics")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.isViewLoaded else { return }
            self.runDomDiagnostics(webView: webView, label: "domDiagnosticsDelayed")
        }
        if title == nil {
            webView.evaluateJavaScript("document.title") { [weak self] result, _ in
                guard let self, let t = result as? String, !t.isEmpty else { return }
                self.title = t
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        indicator.stopAnimating()
        logNavigationFailure("didFail", webView: webView, error: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        indicator.stopAnimating()
        logNavigationFailure("didFailProvisionalNavigation", webView: webView, error: error)
    }

    func webView(
        _ webView: WKWebView,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        logNavigationEvent(
            "didReceiveAuthenticationChallenge",
            params: [
                "host": challenge.protectionSpace.host,
                "authenticationMethod": challenge.protectionSpace.authenticationMethod,
            ]
        )
        completionHandler(.performDefaultHandling, nil)
    }
}

// MARK: - UIGestureRecognizerDelegate

extension WebViewController: UIGestureRecognizerDelegate {

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === navigationController?.interactivePopGestureRecognizer else {
            return true
        }

        if webView.canGoBack {
            return false
        }

        let stackCount = navigationController?.viewControllers.count ?? 0
        return stackCount > 1
    }
}

// MARK: - Diagnostics

private extension WebViewController {

    func runDomDiagnostics(webView: WKWebView, label: String) {
        let diagnosticsScript = """
        (function() {
            var app = document.querySelector('#app');
            var hashPath = (location.hash || '').split('?')[0];
            var scripts = Array.from(document.scripts || []);
            var scriptInfos = scripts.map(function(s) {
                return {
                    src: s.src || '(inline)',
                    type: s.type || 'text/javascript',
                    async: !!s.async,
                    defer: !!s.defer
                };
            });
            var failedScripts = [];
            scripts.forEach(function(s) {
                if (!s.src) return;
                try {
                    if (s.src && !s.src.includes('inline') && document.querySelector('link[href="' + s.src + '"]')) {
                        return;
                    }
                } catch (e) {}
            });
            return {
                readyState: document.readyState,
                title: document.title,
                href: location.href.split('?')[0],
                route: location.origin + location.pathname + hashPath,
                bodyTextLength: document.body ? document.body.innerText.length : 0,
                bodyHTMLLength: document.body ? document.body.innerHTML.length : 0,
                appHTMLLength: app ? app.innerHTML.length : 0,
                appChildCount: app ? app.childElementCount : 0,
                scriptCount: scripts.length,
                scriptSrcs: scripts.map(function(s) { return s.src || '(inline)'; }).join('|'),
                scriptInfos: scriptInfos,
                hasBootSkeleton: !!(document.querySelector('.boot-skeleton')),
                userAgent: navigator.userAgent
            };
        })();
        """
        webView.evaluateJavaScript(diagnosticsScript) { [weak self] result, error in
            guard let self else { return }
            if let error {
                self.logNavigationEvent(
                    "\(label)Failed",
                    url: webView.url,
                    params: ["error": error.localizedDescription]
                )
                return
            }
            self.logNavigationEvent(
                label,
                url: webView.url,
                params: ["result": String(describing: result)]
            )
            self.detectStaleH5Bundle(webView: webView, diagnostics: result, label: label)
        }
    }

    func detectStaleH5Bundle(webView: WKWebView, diagnostics: Any?, label: String) {
        guard let dict = diagnostics as? [String: Any] else { return }
        let appChildCount = dict["appChildCount"] as? Int ?? 0
        let bodyTextLength = dict["bodyTextLength"] as? Int ?? 0
        let hasBootSkeleton = dict["hasBootSkeleton"] as? Bool ?? false
        let scriptSrcs = dict["scriptSrcs"] as? String ?? ""

        guard appChildCount == 0, bodyTextLength == 0, hasBootSkeleton || scriptSrcs.contains(".js") else {
            return
        }

        guard let firstScript = scriptSrcs.split(separator: "|").first(where: { $0.contains(".js") }),
              let scriptURL = URL(string: String(firstScript)) else {
            return
        }

        URLSession.shared.dataTask(with: scriptURL) { [weak self] data, response, error in
            guard let self else { return }
            let mime = (response as? HTTPURLResponse)?.allHeaderFields["Content-Type"] as? String ?? "nil"
            let prefix = data.flatMap { String(data: $0.prefix(32), encoding: .utf8) } ?? "nil"
            let looksLikeHTML = prefix.contains("<!DOCTYPE") || prefix.contains("<html")
            let params: [String: Any?] = [
                "label": label,
                "scriptURL": Self.redactedURLString(scriptURL.absoluteString),
                "contentType": mime,
                "prefix": prefix,
                "looksLikeHTML": looksLikeHTML,
                "hint": looksLikeHTML
                    ? "JS 资源返回了 HTML，多为 H5 发版后缓存了旧 index.html（hash 文件名已失效）"
                    : "SPA 未挂载，请检查 JS 执行错误或 API 失败",
                "sessionError": error?.localizedDescription,
            ]
            DispatchQueue.main.async {
                self.logNavigationEvent("h5BundleSuspect", url: webView.url, params: params)
            }
        }.resume()
    }

    func logNavigationEvent(
        _ event: String,
        url: URL? = nil,
        params: [String: Any?] = [:]
    ) {
        var values = params
        if let url {
            values["url"] = Self.redactedURLString(url.absoluteString)
        }
        DebugLogger.logCall(module: "WebView", function: event, params: values)
    }

    func logNavigationFailure(_ event: String, webView: WKWebView, error: Error) {
        let nsError = error as NSError
        var params: [String: Any?] = [
            "domain": nsError.domain,
            "code": nsError.code,
            "description": nsError.localizedDescription,
            "webViewURL": Self.redactedURLString(webView.url?.absoluteString),
        ]
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            params["underlyingDomain"] = underlying.domain
            params["underlyingCode"] = underlying.code
            params["underlyingDescription"] = underlying.localizedDescription
        }
        logNavigationEvent(event, params: params)
    }

    static func redactedURLString(_ rawURL: String?) -> String {
        guard let rawURL, let url = URL(string: rawURL) else {
            return "<invalid-or-nil-url>"
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return "\(url.scheme ?? "unknown")://\(url.host ?? "unknown")"
        }

        components.queryItems = nil

        if let fragment = components.fragment {
            let pathOnly = fragment
                .split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
                .first
                .map(String.init)
            if pathOnly != fragment {
                components.fragment = "\(pathOnly ?? fragment)?<redacted>"
            } else {
                components.fragment = pathOnly
            }
        }
        return components.string ?? "\(url.scheme ?? "unknown")://\(url.host ?? "unknown")"
    }
}

/// 健康知识详情功能菜单：分享、复制链接。
private final class KnowledgeArticleActionSheet: UIViewController {

    var onShare: (() -> Void)?
    var onCopyLink: (() -> Void)?

    private let dimView = UIView()
    private let panel = UIView()

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        dimView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(dismissSheet)))
        view.addSubview(dimView)
        dimView.snp.makeConstraints { $0.edges.equalToSuperview() }

        panel.backgroundColor = .fdSurface
        panel.layer.cornerRadius = 16
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.clipsToBounds = true
        view.addSubview(panel)

        let actions = UIStackView()
        actions.axis = .vertical
        actions.backgroundColor = .fdSurface
        actions.addArrangedSubview(makeActionButton(title: "分享", action: #selector(tapShare)))
        actions.addArrangedSubview(makeSeparator())
        actions.addArrangedSubview(makeActionButton(title: "复制链接", action: #selector(tapCopy)))

        let spacer = UIView()
        spacer.backgroundColor = .fdBg

        let cancel = makeActionButton(title: "取消", action: #selector(dismissSheet))

        panel.addSubview(actions)
        panel.addSubview(spacer)
        panel.addSubview(cancel)
        panel.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
        }
        actions.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
        }
        spacer.snp.makeConstraints { make in
            make.top.equalTo(actions.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(8)
        }
        cancel.snp.makeConstraints { make in
            make.top.equalTo(spacer.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide)
        }
    }

    private func makeActionButton(title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.fdText, for: .normal)
        button.titleLabel?.font = .fdFont(ofSize: 16, weight: .regular)
        button.backgroundColor = .fdSurface
        button.addTarget(self, action: action, for: .touchUpInside)
        button.snp.makeConstraints { $0.height.equalTo(56) }
        return button
    }

    private func makeSeparator() -> UIView {
        let line = UIView()
        line.backgroundColor = .fdBorder
        line.snp.makeConstraints { $0.height.equalTo(0.5) }
        return line
    }

    @objc private func tapShare() {
        let callback = onShare
        dismiss(animated: true) { callback?() }
    }

    @objc private func tapCopy() {
        let callback = onCopyLink
        dismiss(animated: true) { callback?() }
    }

    @objc private func dismissSheet() {
        dismiss(animated: true)
    }
}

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

    /// 手机没有人脸、指纹，也没有锁屏密码时，系统无法核验本人。
    func canAuthenticateDeviceOwner() -> Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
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

/// 体检报告 H5。有报告时先完成门禁，通过后再加载网页。不与 H5 交换门禁结果。
final class MedicalReportWebViewController: WebViewController, MedicalReportFlow {

    private var didPrepare = false
    private var didLeaveFlow = false

    init(urlString: String, title: String) {
        super.init(urlString: urlString, title: title, defersInitialLoad: true)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func list() -> MedicalReportWebViewController {
        MedicalReportWebViewController(
            urlString: H5Config.medicalReportsPageURL.absoluteString,
            title: "体检报告单"
        )
    }

    static func upload(reportId: String?) -> MedicalReportWebViewController {
        MedicalReportWebViewController(
            urlString: H5Config.medicalReportsUploadPageURL(reportId: reportId).absoluteString,
            title: "上传体检报告"
        )
    }

    static func detail(reportId: String?, tab: String?) -> MedicalReportWebViewController {
        MedicalReportWebViewController(
            urlString: H5Config.medicalReportsDetailPageURL(reportId: reportId, tab: tab).absoluteString,
            title: "报告详情"
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didPrepare else { return }
        didPrepare = true
        Task { await self.prepare() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard isMovingFromParent || isBeingDismissed else { return }
        didLeaveFlow = true
        lockMedicalReportsIfLeavingFlow()
    }

    private func prepare() async {
        let session = MedicalReportAccessSession.shared
        if session.isUnlocked {
            loadInitialRequest()
            return
        }
        setPageIndicatorAnimating(true)
        do {
            let manage = try await UserService.shared.getUserCenterHealthManage()
            guard !didLeaveFlow else { return }
            setPageIndicatorAnimating(false)
            if !manage.hasMedicalReports || !session.canAuthenticateDeviceOwner() {
                session.unlock()
                loadInitialRequest()
                return
            }
            await runGate()
        } catch {
            guard !didLeaveFlow else { return }
            setPageIndicatorAnimating(false)
            let retry = UIAlertAction(title: "重试", style: .default) { [weak self] _ in
                Task { await self?.prepare() }
            }
            let back = UIAlertAction(title: "返回", style: .cancel) { [weak self] _ in
                self?.leave()
            }
            showAlert(
                title: nil,
                message: error.localizedDescription.isEmpty ? "加载失败，请重试" : error.localizedDescription,
                actions: [back, retry]
            )
        }
    }

    private func runGate() async {
        let session = MedicalReportAccessSession.shared
        if !session.isAuthorizationGranted() {
            let allowed = await session.askAuthorization(from: self)
            guard !didLeaveFlow else { return }
            guard allowed else {
                leave()
                return
            }
            session.grantAuthorization()
        }
        guard !didLeaveFlow else { return }
        switch await session.evaluateDeviceOwner() {
        case .passed:
            guard !didLeaveFlow else { return }
            session.unlock()
            loadInitialRequest()
        case .cancelled:
            leave()
        case .unavailable:
            guard !didLeaveFlow else { return }
            session.unlock()
            loadInitialRequest()
        case .failed:
            showToastAlert("验证失败") { [weak self] in
                self?.leave()
            }
        }
    }

    private func leave() {
        didLeaveFlow = true
        if let navigationController, navigationController.viewControllers.count > 1 {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}
