import AppKit
import SwiftUI
import BrowseCore

@main
@MainActor
final class BrowseAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow?
    private var preFillFrame: NSRect?
    private let model = BrowserAppModel()

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = BrowseAppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenus()
        createMainWindow()
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            window?.makeKeyAndOrderFront(nil)
        }
        return true
    }

    private func createMainWindow() {
        let rootView = BrowserRootView(
            model: model,
            onCloseWindow: { [weak self] in self?.window?.performClose(nil) },
            onMinimizeWindow: { [weak self] in self?.window?.miniaturize(nil) },
            onToggleFullscreen: { [weak self] in self?.window?.toggleFullScreen(nil) },
            onFillScreen: { [weak self] in self?.toggleFillScreen() }
        )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.safeAreaRegions = []
        let window = FramelessBrowserWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = false
        window.collectionBehavior = [.fullScreenPrimary, .managed]
        window.backgroundColor = NSColor(model.activePalette.sidebarBackground)
        window.minSize = NSSize(width: 780, height: 520)

        // Hide default macOS traffic lights so our minimalist monochrome sidebar controls take over cleanly
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true

        window.contentView = hostingView
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window

        // Open full screen by default on launch
        DispatchQueue.main.async {
            if !window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
        }
    }

    // MARK: - NSWindowDelegate

    func windowDidEnterFullScreen(_ notification: Notification) {
        model.isFullscreen = true
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        model.isFullscreen = false
    }

    private func toggleFillScreen() {
        guard let window, !window.styleMask.contains(.fullScreen) else { return }
        guard let visibleFrame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame else { return }

        let current = window.frame
        let tolerance: CGFloat = 2
        let isAlreadyFilled = abs(current.origin.x - visibleFrame.origin.x) <= tolerance
            && abs(current.origin.y - visibleFrame.origin.y) <= tolerance
            && abs(current.width - visibleFrame.width) <= tolerance
            && abs(current.height - visibleFrame.height) <= tolerance

        if isAlreadyFilled, let restore = preFillFrame {
            preFillFrame = nil
            window.setFrame(restore, display: true, animate: true)
        } else {
            preFillFrame = current
            window.setFrame(visibleFrame, display: true, animate: true)
        }
    }

    // MARK: - Main Menu & Shortcuts

    private func setupMenus() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Browse", action: #selector(openAbout), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Browse", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Open a Site", action: #selector(openSiteOverlay), keyEquivalent: "t")
        fileMenu.addItem(withTitle: "Edit Address", action: #selector(editAddressOverlay), keyEquivalent: "l")
        fileMenu.addItem(withTitle: "Close Site", action: #selector(closeCurrentSite), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu (enables Cmd+C/V/X/A/Z in TextFields & WKWebView)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // View menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Reload Site", action: #selector(reloadSite), keyEquivalent: "r")
        let textOnlyItem = NSMenuItem(title: "Text-Only Newspaper Mode", action: #selector(toggleTextOnlyMode), keyEquivalent: "R")
        textOnlyItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(textOnlyItem)
        viewMenu.addItem(withTitle: "Back", action: #selector(goBack), keyEquivalent: "[")
        viewMenu.addItem(withTitle: "Forward", action: #selector(goForward), keyEquivalent: "]")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Focus Mode", action: #selector(setFocusMode), keyEquivalent: "1")
        viewMenu.addItem(withTitle: "Split Mode", action: #selector(setSplitMode), keyEquivalent: "2")
        viewMenu.addItem(withTitle: "Grid Mode", action: #selector(setGridMode), keyEquivalent: "3")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Zoom In", action: #selector(zoomIn), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Zoom Out", action: #selector(zoomOut), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Actual Size", action: #selector(resetZoom), keyEquivalent: "0")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Toggle Sidebar", action: #selector(toggleSidebar), keyEquivalent: "\\")
        viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(toggleFullscreen), keyEquivalent: "f")
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func openAbout() {
        model.isOpenSitePresented = false
        model.isEditAddressPresented = false
        model.settingsTab = .about
        model.isSettingsPresented = true
    }

    @objc private func openSettings() {
        model.isOpenSitePresented = false
        model.isEditAddressPresented = false
        model.isSettingsPresented.toggle()
    }

    @objc private func openSiteOverlay() {
        model.isEditAddressPresented = false
        model.isSettingsPresented = false
        model.isOpenSitePresented = true
    }

    @objc private func editAddressOverlay() {
        model.isOpenSitePresented = false
        model.isSettingsPresented = false
        if model.activeSite != nil {
            model.isEditAddressPresented = true
        } else {
            model.isOpenSitePresented = true
        }
    }

    @objc private func closeCurrentSite() {
        if model.hasAnyOverlayOpen {
            model.dismissOverlays()
        } else {
            model.closeActiveSite()
        }
    }

    @objc private func reloadSite() { model.reloadActiveSite() }
    @objc private func toggleTextOnlyMode() { model.toggleActiveSiteTextOnlyMode() }
    @objc private func goBack() { model.goBackActiveSite() }
    @objc private func goForward() { model.goForwardActiveSite() }
    @objc private func setFocusMode() { model.setLayoutMode(.focus) }
    @objc private func setSplitMode() { model.setLayoutMode(.split) }
    @objc private func setGridMode() { model.setLayoutMode(.grid) }
    @objc private func zoomIn() { model.zoomInActiveSite() }
    @objc private func zoomOut() { model.zoomOutActiveSite() }
    @objc private func resetZoom() { model.resetZoomActiveSite() }
    @objc private func toggleSidebar() { model.toggleSidebar() }
    @objc private func toggleFullscreen() { window?.toggleFullScreen(nil) }
}

private final class FramelessBrowserWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
