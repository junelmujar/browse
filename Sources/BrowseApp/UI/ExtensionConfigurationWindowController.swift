import AppKit
import Foundation
import WebKit
import BrowseCore

@MainActor
final class ExtensionConfigurationWindowManager {
    private var controllers: [String: ExtensionConfigurationWindowController] = [:]

    func open(
        record: InstalledExtensionRecord,
        url: URL,
        extensionManager: ExtensionRuntimeManager,
        onOpenExternalURL: @escaping (URL) -> Void
    ) {
        let usesExtensionConfig = extensionManager.configurationWebViewConfiguration(for: record) != nil
        if let existing = controllers[record.id] {
            if existing.usesExtensionConfiguration == usesExtensionConfig {
                existing.present(url: url, directoryPath: record.directoryPath)
                return
            }
            existing.close()
            controllers.removeValue(forKey: record.id)
        }

        let controller = ExtensionConfigurationWindowController(
            record: record,
            initialURL: url,
            extensionManager: extensionManager,
            onOpenExternalURL: onOpenExternalURL,
            onClose: { [weak self] id in
                self?.controllers.removeValue(forKey: id)
            }
        )
        controllers[record.id] = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    func close(id: String) {
        if let controller = controllers.removeValue(forKey: id) {
            controller.close()
        }
    }
}

@MainActor
private final class ExtensionConfigurationWindowController: NSWindowController, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate {
    private let extensionID: String
    let usesExtensionConfiguration: Bool
    private let webView: WKWebView
    private let onOpenExternalURL: (URL) -> Void
    private let onClose: (String) -> Void
    private var lastLoadedURL: URL?

    init(
        record: InstalledExtensionRecord,
        initialURL: URL,
        extensionManager: ExtensionRuntimeManager,
        onOpenExternalURL: @escaping (URL) -> Void,
        onClose: @escaping (String) -> Void
    ) {
        self.extensionID = record.id
        self.onOpenExternalURL = onOpenExternalURL
        self.onClose = onClose

        // WebKit requires WKWebExtensionContext.webViewConfiguration to navigate to
        // webkit-extension:// / safari-web-extension:// URLs; plain configs are canceled.
        let config: WKWebViewConfiguration
        if let extConfig = extensionManager.configurationWebViewConfiguration(for: record) {
            config = extConfig
            self.usesExtensionConfiguration = true
        } else {
            let fallback = WKWebViewConfiguration()
            fallback.websiteDataStore = .default()
            fallback.defaultWebpagePreferences.allowsContentJavaScript = true
            extensionManager.attach(to: fallback)
            config = fallback
            self.usesExtensionConfiguration = false
        }

        let isPopupOnly = (record.optionsRelativePath == nil && record.popupRelativePath != nil)
        let initialSize = isPopupOnly ? NSSize(width: 420, height: 560) : NSSize(width: 760, height: 600)

        let webView = WKWebView(frame: NSRect(origin: .zero, size: initialSize), configuration: config)
        webView.autoresizingMask = [.width, .height]
        webView.isInspectable = true
        self.webView = webView

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: initialSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "\(record.name) — Settings"
        window.minSize = NSSize(width: 360, height: 360)
        window.isReleasedWhenClosed = false
        window.contentView = webView

        super.init(window: window)

        window.delegate = self
        webView.uiDelegate = self
        webView.navigationDelegate = self

        positionCenteredOverKeyWindow(window)
        load(url: initialURL, directoryPath: record.directoryPath)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present(url: URL, directoryPath: String) {
        if lastLoadedURL != url {
            load(url: url, directoryPath: directoryPath)
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func load(url: URL, directoryPath: String) {
        lastLoadedURL = url
        if url.isFileURL {
            let readRoot = URL(fileURLWithPath: directoryPath, isDirectory: true)
            webView.loadFileURL(url, allowingReadAccessTo: readRoot)
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    private func positionCenteredOverKeyWindow(_ window: NSWindow) {
        if let parentFrame = NSApp.keyWindow?.frame {
            let x = parentFrame.midX - window.frame.width / 2
            let y = parentFrame.midY - window.frame.height / 2
            window.setFrameOrigin(NSPoint(x: x, y: y))
        } else {
            window.center()
        }
    }

    func windowWillClose(_ notification: Notification) {
        webView.stopLoading()
        webView.uiDelegate = nil
        webView.navigationDelegate = nil
        onClose(extensionID)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        // Extension-scoped WKWebView cannot navigate to external http/https origins;
        // route external link clicks to a regular Browse tab instead.
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(),
           (scheme == "http" || scheme == "https") {
            onOpenExternalURL(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            onOpenExternalURL(url)
        }
        return nil
    }
}
