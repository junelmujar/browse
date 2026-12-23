import AppKit
import Foundation
import WebKit
import BrowseCore

@MainActor
final class WebViewPool {
    private var views: [UUID: WKWebView] = [:]
    private var delegates: [UUID: SiteWebViewCoordinator] = [:]
    private let contentBlocker: ContentBlockerManager
    private let extensionManager: ExtensionRuntimeManager

    var onNavigationMetadataChanged: ((UUID, String?, String?) -> Void)?
    var onOpenNewTabRequested: ((URL) -> Void)?
    var onFocusRequested: ((UUID) -> Void)?

    init(contentBlocker: ContentBlockerManager, extensionManager: ExtensionRuntimeManager) {
        self.contentBlocker = contentBlocker
        self.extensionManager = extensionManager
    }

    func webView(for site: SiteTab) -> WKWebView {
        if let existing = views[site.id] {
            return existing
        }

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.upgradeKnownHostsToHTTPS = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.preferences.isElementFullscreenEnabled = true

        contentBlocker.register(userContentController: config.userContentController)
        extensionManager.attach(to: config)

        let webView = FocusNotifyingWebView(frame: .zero, configuration: config)
        webView.siteID = site.id
        webView.onMouseDownFocus = { [weak self] id in
            self?.onFocusRequested?(id)
        }
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.isInspectable = true
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15"

        let coordinator = SiteWebViewCoordinator(
            siteID: site.id,
            onMetadataChanged: { [weak self] id, title, urlString in
                self?.onNavigationMetadataChanged?(id, title, urlString)
            },
            onOpenNewTab: { [weak self] url in
                self?.onOpenNewTabRequested?(url)
            }
        )
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
        delegates[site.id] = coordinator
        views[site.id] = webView

        if let url = URL(string: site.urlString) {
            webView.load(URLRequest(url: url))
        }

        return webView
    }

    func navigate(siteID: UUID, to url: URL) {
        if let webView = views[siteID] {
            webView.load(URLRequest(url: url))
        }
    }

    func reload(siteID: UUID) {
        views[siteID]?.reload()
    }

    func goBack(siteID: UUID) {
        if let webView = views[siteID], webView.canGoBack {
            webView.goBack()
        }
    }

    func goForward(siteID: UUID) {
        if let webView = views[siteID], webView.canGoForward {
            webView.goForward()
        }
    }

    func remove(siteID: UUID) {
        if let webView = views.removeValue(forKey: siteID) {
            webView.stopLoading()
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
        }
        delegates.removeValue(forKey: siteID)
    }

    func removeAll(except activeIDs: Set<UUID>) {
        for id in Array(views.keys) where !activeIDs.contains(id) {
            remove(siteID: id)
        }
    }
}

private final class FocusNotifyingWebView: WKWebView {
    var siteID: UUID?
    var onMouseDownFocus: ((UUID) -> Void)?

    override func mouseDown(with event: NSEvent) {
        if let siteID {
            onMouseDownFocus?(siteID)
        }
        super.mouseDown(with: event)
    }
}

@MainActor
private final class SiteWebViewCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
    let siteID: UUID
    let onMetadataChanged: (UUID, String?, String?) -> Void
    let onOpenNewTab: (URL) -> Void

    init(
        siteID: UUID,
        onMetadataChanged: @escaping (UUID, String?, String?) -> Void,
        onOpenNewTab: @escaping (URL) -> Void
    ) {
        self.siteID = siteID
        self.onMetadataChanged = onMetadataChanged
        self.onOpenNewTab = onOpenNewTab
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onMetadataChanged(siteID, webView.title, webView.url?.absoluteString)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onMetadataChanged(siteID, webView.title, webView.url?.absoluteString)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            onOpenNewTab(url)
        }
        return nil
    }
}
