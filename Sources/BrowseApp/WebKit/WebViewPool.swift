import AppKit
import Foundation
import WebKit
import BrowseCore

@MainActor
final class WebViewPool {
    private var views: [UUID: WKWebView] = [:]
    private var delegates: [UUID: SiteWebViewCoordinator] = [:]
    private var loadObservations: [UUID: [NSKeyValueObservation]] = [:]
    private var textOnlySiteIDs: Set<UUID> = []
    private var mutedSiteIDs: Set<UUID> = []
    private var targetURLs: [UUID: URL] = [:]
    private var failedSiteIDs: Set<UUID> = []
    private var playingAudioSiteIDs: Set<UUID> = []
    private var mediaMonitorTask: Task<Void, Never>?
    private let contentBlocker: ContentBlockerManager
    private let extensionManager: ExtensionRuntimeManager

    var onNavigationMetadataChanged: ((UUID, String?, String?, String?) -> Void)?
    var onHistoryStateChanged: ((UUID, Bool, Bool) -> Void)?
    var onOpenNewTabRequested: ((URL) -> Void)?
    var onFocusRequested: ((UUID) -> Void)?
    var onPlayingAudioSitesChanged: ((Set<UUID>) -> Void)?
    var onLoadingStateChanged: ((UUID, Bool, Double) -> Void)?

    init(contentBlocker: ContentBlockerManager, extensionManager: ExtensionRuntimeManager) {
        self.contentBlocker = contentBlocker
        self.extensionManager = extensionManager
        startMediaPlaybackMonitor()
    }

    private func startMediaPlaybackMonitor() {
        mediaMonitorTask?.cancel()
        mediaMonitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { break }
                await self.pollMediaPlaybackStates()
            }
        }
    }

    private func pollMediaPlaybackStates() async {
        let snapshot = Array(views)
        guard !snapshot.isEmpty else {
            if !playingAudioSiteIDs.isEmpty {
                playingAudioSiteIDs = []
                onPlayingAudioSitesChanged?([])
            }
            return
        }

        var activePlaying = Set<UUID>()
        for (siteID, webView) in snapshot {
            let state = await webView.requestMediaPlaybackState()
            guard views[siteID] != nil else { continue }
            if state == .playing {
                activePlaying.insert(siteID)
            }
        }

        if activePlaying != playingAudioSiteIDs {
            playingAudioSiteIDs = activePlaying
            onPlayingAudioSitesChanged?(activePlaying)
        }
    }

    func setMuted(siteID: UUID, muted: Bool) {
        if muted {
            mutedSiteIDs.insert(siteID)
        } else {
            mutedSiteIDs.remove(siteID)
        }
        guard let webView = views[siteID] else { return }
        applyMuteState(on: webView, muted: muted)
    }

    private func applyMuteState(on webView: WKWebView, muted: Bool) {
        let script = """
        (function() {
            window.__browseMuted = \(muted ? "true" : "false");
            function applyMuteToMedia(el) {
                if (!el || (el.tagName !== 'AUDIO' && el.tagName !== 'VIDEO')) return;
                if (window.__browseMuted) {
                    if (el.dataset.browseMutedByApp !== '1') {
                        el.dataset.browsePrevMuted = el.muted ? '1' : '0';
                        el.dataset.browseMutedByApp = '1';
                    }
                    if (!el.muted) el.muted = true;
                } else if (el.dataset.browseMutedByApp === '1') {
                    el.muted = el.dataset.browsePrevMuted === '1';
                    delete el.dataset.browseMutedByApp;
                    delete el.dataset.browsePrevMuted;
                }
            }
            function applyAll() {
                document.querySelectorAll('audio, video').forEach(applyMuteToMedia);
            }
            if (!window.__browseMuteGuardInstalled) {
                window.__browseMuteGuardInstalled = true;
                document.addEventListener('play', function(e) {
                    if (window.__browseMuted) applyMuteToMedia(e.target);
                }, true);
                document.addEventListener('volumechange', function(e) {
                    if (window.__browseMuted) applyMuteToMedia(e.target);
                }, true);
                const obs = new MutationObserver(function() {
                    if (window.__browseMuted) applyAll();
                });
                if (document.documentElement) {
                    obs.observe(document.documentElement, { childList: true, subtree: true });
                }
            }
            applyAll();
        })();
        """
        webView.evaluateJavaScript(script, completionHandler: nil)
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
        webView.pageZoom = CGFloat(site.pageZoom)
        webView.isInspectable = true
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15"

        syncTextOnlyUserScript(on: webView, enabled: site.isTextOnlyMode)

        let coordinator = SiteWebViewCoordinator(
            siteID: site.id,
            onMetadataChanged: { [weak self] id, title, urlString, faviconURLString in
                self?.onNavigationMetadataChanged?(id, title, urlString, faviconURLString)
            },
            onHistoryChanged: { [weak self] id, canBack, canForward in
                self?.onHistoryStateChanged?(id, canBack, canForward)
            },
            onDidFinishLoad: { [weak self] id, wv in
                guard let self else { return }
                if self.textOnlySiteIDs.contains(id) {
                    wv.evaluateJavaScript(NewspaperModeScript.applyScript, completionHandler: nil)
                }
                if self.mutedSiteIDs.contains(id) {
                    self.applyMuteState(on: wv, muted: true)
                }
            },
            onNavigationSucceeded: { [weak self] id, committedURL in
                guard let self else { return }
                self.failedSiteIDs.remove(id)
                if let committedURL, committedURL.absoluteString != "about:blank" {
                    self.targetURLs[id] = committedURL
                }
            },
            onNavigationFailed: { [weak self] id, _ in
                self?.failedSiteIDs.insert(id)
                self?.onLoadingStateChanged?(id, false, 0)
            },
            onLoadingChanged: { [weak self] id, isLoading, progress in
                self?.onLoadingStateChanged?(id, isLoading, progress)
            },
            onOpenNewTab: { [weak self] url in
                self?.onOpenNewTabRequested?(url)
            }
        )
        webView.navigationDelegate = coordinator
        webView.uiDelegate = coordinator
        delegates[site.id] = coordinator
        views[site.id] = webView

        let siteID = site.id
        let progressObs = webView.observe(\.estimatedProgress, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, self.views[siteID] === webView else { return }
                self.onLoadingStateChanged?(siteID, webView.isLoading, webView.estimatedProgress)
            }
        }
        let loadingObs = webView.observe(\.isLoading, options: [.new]) { [weak self, weak webView] _, _ in
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView, self.views[siteID] === webView else { return }
                self.onLoadingStateChanged?(siteID, webView.isLoading, webView.estimatedProgress)
            }
        }
        loadObservations[siteID] = [progressObs, loadingObs]

        if let url = URL(string: site.urlString) {
            targetURLs[site.id] = url
            webView.load(URLRequest(url: url))
        }

        return webView
    }

    func setPageZoom(siteID: UUID, zoom: Double) {
        views[siteID]?.pageZoom = CGFloat(SiteTab.clampPageZoom(zoom))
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
        targetURLs[siteID] = url
        failedSiteIDs.remove(siteID)
        if let webView = views[siteID] {
            webView.load(URLRequest(url: url))
        }
    }

    func reload(siteID: UUID, fallbackURLString: String? = nil) {
        guard let webView = views[siteID] else { return }
        let intendedURL = targetURLs[siteID] ?? fallbackURLString.flatMap(URL.init(string:))
        let currentURL = webView.url
        let hasNoCommittedPage = (currentURL == nil || currentURL?.absoluteString == "about:blank" || webView.backForwardList.currentItem == nil)

        if (hasNoCommittedPage || failedSiteIDs.contains(siteID)), let intendedURL {
            failedSiteIDs.remove(siteID)
            var request = URLRequest(url: intendedURL)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            webView.load(request)
        } else {
            webView.reloadFromOrigin()
        }
    }

    func reloadAfterReconnect(visibleSites: [SiteTab], allSitesByID: [UUID: SiteTab]) {
        var idsToReload = failedSiteIDs
        for site in visibleSites {
            idsToReload.insert(site.id)
        }
        for id in idsToReload where views[id] != nil {
            reload(siteID: id, fallbackURLString: allSitesByID[id]?.urlString)
        }
    }

    func scrollToTop(siteIDs: [UUID]) {
        let script = """
        (function() {
            window.scrollTo(0, 0);
            if (document.documentElement) document.documentElement.scrollTop = 0;
            if (document.body) document.body.scrollTop = 0;
            const overlay = document.getElementById('\(NewspaperModeScript.overlayElementID)');
            if (overlay) overlay.scrollTop = 0;
        })();
        """
        for id in siteIDs {
            views[id]?.evaluateJavaScript(script, completionHandler: nil)
        }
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
        mutedSiteIDs.remove(siteID)
        targetURLs.removeValue(forKey: siteID)
        failedSiteIDs.remove(siteID)
        loadObservations.removeValue(forKey: siteID)?.forEach { $0.invalidate() }
        onLoadingStateChanged?(siteID, false, 0)
        if playingAudioSiteIDs.remove(siteID) != nil {
            onPlayingAudioSitesChanged?(playingAudioSiteIDs)
        }
        if let webView = views.removeValue(forKey: siteID) {
            webView.pauseAllMediaPlayback(completionHandler: nil)
            webView.stopLoading()
            webView.loadHTMLString("", baseURL: nil)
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
    let onMetadataChanged: (UUID, String?, String?, String?) -> Void
    let onHistoryChanged: (UUID, Bool, Bool) -> Void
    let onDidFinishLoad: (UUID, WKWebView) -> Void
    let onNavigationSucceeded: (UUID, URL?) -> Void
    let onNavigationFailed: (UUID, Error) -> Void
    let onLoadingChanged: (UUID, Bool, Double) -> Void
    let onOpenNewTab: (URL) -> Void

    init(
        siteID: UUID,
        onMetadataChanged: @escaping (UUID, String?, String?, String?) -> Void,
        onHistoryChanged: @escaping (UUID, Bool, Bool) -> Void,
        onDidFinishLoad: @escaping (UUID, WKWebView) -> Void,
        onNavigationSucceeded: @escaping (UUID, URL?) -> Void,
        onNavigationFailed: @escaping (UUID, Error) -> Void,
        onLoadingChanged: @escaping (UUID, Bool, Double) -> Void,
        onOpenNewTab: @escaping (URL) -> Void
    ) {
        self.siteID = siteID
        self.onMetadataChanged = onMetadataChanged
        self.onHistoryChanged = onHistoryChanged
        self.onDidFinishLoad = onDidFinishLoad
        self.onNavigationSucceeded = onNavigationSucceeded
        self.onNavigationFailed = onNavigationFailed
        self.onLoadingChanged = onLoadingChanged
        self.onOpenNewTab = onOpenNewTab
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        onLoadingChanged(siteID, true, max(0.08, webView.estimatedProgress))
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        onNavigationSucceeded(siteID, webView.url)
        onMetadataChanged(siteID, webView.title, webView.url?.absoluteString, nil)
        onHistoryChanged(siteID, webView.canGoBack, webView.canGoForward)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onNavigationSucceeded(siteID, webView.url)
        let title = webView.title
        let urlString = webView.url?.absoluteString
        onMetadataChanged(siteID, title, urlString, nil)
        onHistoryChanged(siteID, webView.canGoBack, webView.canGoForward)
        onDidFinishLoad(siteID, webView)

        let faviconScript = """
        (function() {
            const links = Array.from(document.querySelectorAll('link[rel~="icon"], link[rel="shortcut icon"], link[rel="apple-touch-icon"]'))
                .filter(l => l && l.href);
            const isRaster = (l) => {
                const type = (l.getAttribute('type') || '').toLowerCase();
                const href = (l.href || '').toLowerCase();
                return !type.includes('svg') && !href.endsWith('.svg') && !href.includes('.svg?');
            };
            const raster = links.find(isRaster);
            if (raster) return raster.href;
            if (links.length > 0) return links[0].href;
            if (window.location.origin && window.location.origin !== 'null') {
                return window.location.origin + '/favicon.ico';
            }
            return null;
        })();
        """
        webView.evaluateJavaScript(faviconScript) { [weak self] result, _ in
            guard let self, let iconURL = result as? String, !iconURL.isEmpty else { return }
            Task { @MainActor in
                self.onMetadataChanged(self.siteID, nil, nil, iconURL)
            }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        onNavigationFailed(siteID, error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        guard nsError.code != NSURLErrorCancelled else { return }
        onNavigationFailed(siteID, error)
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
