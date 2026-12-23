import AppKit
import Foundation
import WebKit
import BrowseCore

@MainActor
final class WebViewPool {
    private var views: [UUID: WKWebView] = [:]
    private var delegates: [UUID: SiteWebViewCoordinator] = [:]
    private var textOnlySiteIDs: Set<UUID> = []
    private let contentBlocker: ContentBlockerManager
    private let extensionManager: ExtensionRuntimeManager

    var onNavigationMetadataChanged: ((UUID, String?, String?) -> Void)?
    var onHistoryStateChanged: ((UUID, Bool, Bool) -> Void)?
    var onOpenNewTabRequested: ((URL) -> Void)?
    var onFocusRequested: ((UUID) -> Void)?

    init(contentBlocker: ContentBlockerManager, extensionManager: ExtensionRuntimeManager) {
        self.contentBlocker = contentBlocker
        self.extensionManager = extensionManager
    }

    func webView(for site: SiteTab) -> WKWebView {
        if site.isTextOnlyMode {
            textOnlySiteIDs.insert(site.id)
        } else {
            textOnlySiteIDs.remove(site.id)
        }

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

        syncTextOnlyUserScript(on: webView, enabled: site.isTextOnlyMode)

        let coordinator = SiteWebViewCoordinator(
            siteID: site.id,
            onMetadataChanged: { [weak self] id, title, urlString in
                self?.onNavigationMetadataChanged?(id, title, urlString)
            },
            onHistoryChanged: { [weak self] id, canBack, canForward in
                self?.onHistoryStateChanged?(id, canBack, canForward)
            },
            onDidFinishLoad: { [weak self] id, wv in
                guard let self else { return }
                if self.textOnlySiteIDs.contains(id) {
                    wv.evaluateJavaScript(NewspaperModeScript.applyScript, completionHandler: nil)
                }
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

    func setTextOnlyMode(siteID: UUID, enabled: Bool) {
        if enabled {
            textOnlySiteIDs.insert(siteID)
        } else {
            textOnlySiteIDs.remove(siteID)
        }
        guard let webView = views[siteID] else { return }
        syncTextOnlyUserScript(on: webView, enabled: enabled)
        let script = enabled ? NewspaperModeScript.applyScript : NewspaperModeScript.removeScript
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    private func syncTextOnlyUserScript(on webView: WKWebView, enabled: Bool) {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        if enabled {
            let preloadScript = WKUserScript(
                source: NewspaperModeScript.documentStartPreloadScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
            ucc.addUserScript(preloadScript)
            webView.underPageBackgroundColor = NSColor(
                red: 0xF5 / 255.0,
                green: 0xF1 / 255.0,
                blue: 0xE8 / 255.0,
                alpha: 1.0
            )
        } else {
            webView.underPageBackgroundColor = nil
        }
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
        textOnlySiteIDs.remove(siteID)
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
    let onHistoryChanged: (UUID, Bool, Bool) -> Void
    let onDidFinishLoad: (UUID, WKWebView) -> Void
    let onOpenNewTab: (URL) -> Void

    init(
        siteID: UUID,
        onMetadataChanged: @escaping (UUID, String?, String?) -> Void,
        onHistoryChanged: @escaping (UUID, Bool, Bool) -> Void,
        onDidFinishLoad: @escaping (UUID, WKWebView) -> Void,
        onOpenNewTab: @escaping (URL) -> Void
    ) {
        self.siteID = siteID
        self.onMetadataChanged = onMetadataChanged
        self.onHistoryChanged = onHistoryChanged
        self.onDidFinishLoad = onDidFinishLoad
        self.onOpenNewTab = onOpenNewTab
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onMetadataChanged(siteID, webView.title, webView.url?.absoluteString)
        onHistoryChanged(siteID, webView.canGoBack, webView.canGoForward)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onMetadataChanged(siteID, webView.title, webView.url?.absoluteString)
        onHistoryChanged(siteID, webView.canGoBack, webView.canGoForward)
        onDidFinishLoad(siteID, webView)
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
