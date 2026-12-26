import AppKit
import Foundation
import SwiftUI
import BrowseCore

enum SettingsTab: String, CaseIterable {
    case appearance = "Appearance"
    case extensions = "Extensions"
    case shortcuts = "Shortcuts"
    case about = "About"
}

enum WorkspaceEditorMode: Identifiable, Equatable {
    case create
    case edit(Workspace)

    var id: String {
        switch self {
        case .create: "create"
        case .edit(let ws): "edit-\(ws.id.uuidString)"
        }
    }
}

struct SiteLoadingState: Equatable {
    var isLoading: Bool = false
    var progress: Double = 0
}

@MainActor
@Observable
final class BrowserAppModel {
    private(set) var engine: BrowserEngine
    let contentBlocker: ContentBlockerManager
    let extensionManager: ExtensionRuntimeManager
    let webViewPool: WebViewPool
    let networkMonitor = NetworkMonitor()
    private let extensionConfigWindows = ExtensionConfigurationWindowManager()
    private let persistence: StatePersistence

    // UI Overlays
    var isOpenSitePresented: Bool = false
    var isEditAddressPresented: Bool = false
    var workspaceEditorMode: WorkspaceEditorMode?
    var workspacePendingDelete: Workspace?
    var isSettingsPresented: Bool = false
    var settingsTab: SettingsTab = .appearance
    var isFullscreen: Bool = false

    // Drag-and-drop visual states
    var draggingSiteID: UUID?
    var dropTargetSiteIndex: Int?
    var draggingWorkspaceID: UUID?
    var dropTargetWorkspaceIndex: Int?
    var dropTargetWorkspaceIDForSite: UUID?

    // Per-site WebKit back/forward navigation state
    private(set) var siteHistoryState: [UUID: (canGoBack: Bool, canGoForward: Bool)] = [:]
    // Sites currently playing audio or streaming media
    private(set) var playingAudioSiteIDs: Set<UUID> = []
    // Sites currently muted by the user
    private(set) var mutedSiteIDs: Set<UUID> = []
    // Per-site WebKit loading state and progress (0...1)
    private(set) var siteLoadingState: [UUID: SiteLoadingState] = [:]

    init(persistence: StatePersistence = StatePersistence()) {
        self.persistence = persistence
        let loaded = persistence.load()
        self.engine = BrowserEngine(state: loaded)
        self.contentBlocker = ContentBlockerManager(isEnabled: loaded.isAdBlockEnabled)
        self.extensionManager = ExtensionRuntimeManager()
        self.webViewPool = WebViewPool(contentBlocker: contentBlocker, extensionManager: extensionManager)

        wireWebViewCallbacks()
        networkMonitor.onConnectionRestored = { [weak self] in
            self?.reloadSitesAfterReconnect()
        }

        Task {
            await contentBlocker.prepare()
        }
    }

    private func wireWebViewCallbacks() {
        webViewPool.onNavigationMetadataChanged = { [weak self] siteID, title, urlString, faviconURLString in
            guard let self else { return }
            self.engine.updateSite(id: siteID, title: title, urlString: urlString, faviconURLString: faviconURLString)
            self.saveState()
        }
        webViewPool.onHistoryStateChanged = { [weak self] siteID, canGoBack, canGoForward in
            self?.siteHistoryState[siteID] = (canGoBack, canGoForward)
        }
        webViewPool.onOpenNewTabRequested = { [weak self] url in
            guard let self else { return }
            self.openURL(url)
        }
        webViewPool.onFocusRequested = { [weak self] siteID in
            guard let self else { return }
            if self.engine.activeSite?.id != siteID {
                self.engine.selectSite(id: siteID)
                self.saveState()
            }
        }
        webViewPool.onPlayingAudioSitesChanged = { [weak self] playingIDs in
            self?.playingAudioSiteIDs = playingIDs
        }
        webViewPool.onLoadingStateChanged = { [weak self] siteID, isLoading, progress in
            self?.siteLoadingState[siteID] = SiteLoadingState(isLoading: isLoading, progress: progress)
        }
    }

    func loadingState(for siteID: UUID) -> SiteLoadingState {
        siteLoadingState[siteID] ?? SiteLoadingState()
    }

    func isSitePlayingAudio(_ siteID: UUID) -> Bool {
        playingAudioSiteIDs.contains(siteID)
    }

    func isWorkspacePlayingAudio(_ workspace: Workspace) -> Bool {
        workspace.sites.contains { playingAudioSiteIDs.contains($0.id) }
    }

    func isSiteMuted(_ siteID: UUID) -> Bool {
        mutedSiteIDs.contains(siteID)
    }

    func isWorkspaceMuted(_ workspace: Workspace) -> Bool {
        !workspace.sites.isEmpty && workspace.sites.allSatisfy { mutedSiteIDs.contains($0.id) }
    }

    func toggleMuteSite(id siteID: UUID) {
        let shouldMute = !mutedSiteIDs.contains(siteID)
        setSiteMuted(id: siteID, muted: shouldMute)
    }

    func setSiteMuted(id siteID: UUID, muted: Bool) {
        if muted {
            mutedSiteIDs.insert(siteID)
        } else {
            mutedSiteIDs.remove(siteID)
        }
        webViewPool.setMuted(siteID: siteID, muted: muted)
    }

    func toggleMuteWorkspace(_ workspace: Workspace) {
        let shouldMute = !isWorkspaceMuted(workspace)
        for site in workspace.sites {
            setSiteMuted(id: site.id, muted: shouldMute)
        }
    }

    // MARK: - Convenience Accessors

    var state: BrowserState { engine.state }
    var activeWorkspace: Workspace { engine.activeWorkspace }
    var activePalette: ThemePalette { engine.activePalette }
    var activeSite: SiteTab? { engine.activeSite }
    var visibleSites: [SiteTab] { engine.visibleSites }
    var previousLabel: String? { engine.previousLabel }
    var nextLabel: String? { engine.nextLabel }
    var canDeleteActiveWorkspace: Bool { engine.canDeleteActiveWorkspace }

    var hasAnyOverlayOpen: Bool {
        isOpenSitePresented
            || isEditAddressPresented
            || workspaceEditorMode != nil
            || workspacePendingDelete != nil
            || isSettingsPresented
            || extensionManager.pendingReview != nil
    }

    // MARK: - Dismissal & Keyboard

    func dismissOverlays() {
        if extensionManager.pendingReview != nil {
            extensionManager.cancelReview()
            return
        }
        if workspacePendingDelete != nil {
            workspacePendingDelete = nil
            return
        }
        if workspaceEditorMode != nil {
            workspaceEditorMode = nil
            return
        }
        if isOpenSitePresented {
            isOpenSitePresented = false
            return
        }
        if isEditAddressPresented {
            isEditAddressPresented = false
            return
        }
        if isSettingsPresented {
            isSettingsPresented = false
            return
        }
        clearDragState()
    }

    func clearDragState() {
        draggingSiteID = nil
        dropTargetSiteIndex = nil
        draggingWorkspaceID = nil
        dropTargetWorkspaceIndex = nil
        dropTargetWorkspaceIDForSite = nil
    }

    // MARK: - Navigation & Sites

    func openSiteFromInput(_ input: String) {
        guard let url = URLResolver.resolve(input) else { return }
        openURL(url)
        isOpenSitePresented = false
        isSettingsPresented = false
    }

    func openSuggestion(_ suggestion: SiteSuggestion) {
        if suggestion.isAlreadyOpen, let existingID = suggestion.openSiteID {
            engine.selectSite(id: existingID)
        } else {
            let tab = engine.openSite(urlString: suggestion.urlString, title: suggestion.title)
            _ = webViewPool.webView(for: tab)
        }
        isOpenSitePresented = false
        isSettingsPresented = false
        saveState()
    }

    func openURL(_ url: URL, title: String? = nil) {
        let tab = engine.openSite(urlString: url.absoluteString, title: title)
        _ = webViewPool.webView(for: tab)
        isSettingsPresented = false
        saveState()
    }

    func editActiveAddress(_ input: String) {
        guard let url = URLResolver.resolve(input) else { return }
        if let active = activeSite {
            engine.updateSite(id: active.id, urlString: url.absoluteString)
            webViewPool.navigate(siteID: active.id, to: url)
        } else {
            openURL(url)
        }
        isEditAddressPresented = false
        saveState()
    }

    func selectSite(id: UUID) {
        engine.selectSite(id: id)
        isSettingsPresented = false
        saveState()
    }

    func reloadActiveSite() {
        guard let active = activeSite else { return }
        webViewPool.reload(siteID: active.id, fallbackURLString: active.urlString)
    }

    func reloadSitesAfterReconnect() {
        var allSitesByID: [UUID: SiteTab] = [:]
        for ws in state.workspaces {
            for site in ws.sites {
                allSitesByID[site.id] = site
            }
        }
        webViewPool.reloadAfterReconnect(visibleSites: visibleSites, allSitesByID: allSitesByID)
    }

    func canGoBack(siteID: UUID) -> Bool {
        siteHistoryState[siteID]?.canGoBack ?? false
    }

    func canGoForward(siteID: UUID) -> Bool {
        siteHistoryState[siteID]?.canGoForward ?? false
    }

    func goBack(siteID: UUID) {
        webViewPool.goBack(siteID: siteID)
    }

    func goForward(siteID: UUID) {
        webViewPool.goForward(siteID: siteID)
    }

    func goBackActiveSite() {
        guard let active = activeSite else { return }
        webViewPool.goBack(siteID: active.id)
    }

    func goForwardActiveSite() {
        guard let active = activeSite else { return }
        webViewPool.goForward(siteID: active.id)
    }

    func closeSite(id: UUID) {
        siteHistoryState.removeValue(forKey: id)
        siteLoadingState.removeValue(forKey: id)
        playingAudioSiteIDs.remove(id)
        mutedSiteIDs.remove(id)
        webViewPool.remove(siteID: id)
        engine.closeSite(id: id)
        saveState()
    }

    func closeActiveSite() {
        guard let active = activeSite else { return }
        closeSite(id: active.id)
    }

    func moveSite(from sourceIndex: Int, to destinationIndex: Int) {
        engine.moveSite(from: sourceIndex, to: destinationIndex)
        clearDragState()
        saveState()
    }

    func moveSite(id siteID: UUID, toWorkspaceID targetWorkspaceID: UUID) {
        if engine.moveSite(id: siteID, toWorkspaceID: targetWorkspaceID) {
            saveState()
        }
        clearDragState()
    }

    func nudgeActiveSite(delta: Int) {
        engine.nudgeActiveSite(delta: delta)
        saveState()
    }

    // MARK: - Workspaces

    func selectWorkspace(id: UUID) {
        engine.selectWorkspace(id: id)
        saveState()
    }

    func createWorkspace(name: String, icon: WorkspaceIcon) {
        engine.createWorkspace(name: name, icon: icon)
        workspaceEditorMode = nil
        isSettingsPresented = false
        saveState()
    }

    func updateWorkspace(id: UUID, name: String, icon: WorkspaceIcon) {
        engine.updateWorkspace(id: id, name: name, icon: icon)
        workspaceEditorMode = nil
        saveState()
    }

    func confirmDeleteWorkspace(_ workspace: Workspace) {
        let siteIDs = workspace.sites.map(\.id)
        if engine.deleteWorkspace(id: workspace.id) {
            for id in siteIDs {
                siteHistoryState.removeValue(forKey: id)
                siteLoadingState.removeValue(forKey: id)
                playingAudioSiteIDs.remove(id)
                mutedSiteIDs.remove(id)
                webViewPool.remove(siteID: id)
            }
            workspacePendingDelete = nil
            workspaceEditorMode = nil
            saveState()
        }
    }

    func moveWorkspace(from sourceIndex: Int, to destinationIndex: Int) {
        engine.moveWorkspace(from: sourceIndex, to: destinationIndex)
        clearDragState()
        saveState()
    }

    func nudgeActiveWorkspace(delta: Int) {
        engine.nudgeWorkspace(id: activeWorkspace.id, delta: delta)
        saveState()
    }

    // MARK: - Layout & Preferences

    func setLayoutMode(_ mode: LayoutMode) {
        engine.setLayoutMode(mode)
        isSettingsPresented = false
        if mode == .split || mode == .grid {
            webViewPool.scrollToTop(siteIDs: activeWorkspace.sites.map(\.id))
        }
        saveState()
    }

    func setSplitRatio(_ ratio: Double, persist: Bool = false) {
        engine.setSplitRatio(ratio)
        if persist {
            saveState()
        }
    }

    func resetSplitRatio() {
        engine.resetSplitRatio()
        saveState()
    }

    func toggleActiveSiteTextOnlyMode() {
        guard let active = activeSite else { return }
        let enabled = engine.toggleTextOnlyMode(siteID: active.id)
        webViewPool.setTextOnlyMode(siteID: active.id, enabled: enabled)
        saveState()
    }

    func setTextOnlyMode(siteID: UUID, enabled: Bool) {
        engine.setTextOnlyMode(siteID: siteID, enabled: enabled)
        webViewPool.setTextOnlyMode(siteID: siteID, enabled: enabled)
        saveState()
    }

    func zoomInActiveSite() {
        guard let active = activeSite else { return }
        let updated = engine.adjustPageZoom(siteID: active.id, delta: SiteTab.pageZoomStep)
        webViewPool.setPageZoom(siteID: active.id, zoom: updated)
        saveState()
    }

    func zoomOutActiveSite() {
        guard let active = activeSite else { return }
        let updated = engine.adjustPageZoom(siteID: active.id, delta: -SiteTab.pageZoomStep)
        webViewPool.setPageZoom(siteID: active.id, zoom: updated)
        saveState()
    }

    func resetZoomActiveSite() {
        guard let active = activeSite else { return }
        let reset = engine.resetPageZoom(siteID: active.id)
        webViewPool.setPageZoom(siteID: active.id, zoom: reset)
        saveState()
    }

    func pagePrevious() {
        engine.pagePrevious()
        saveState()
    }

    func pageNext() {
        engine.pageNext()
        saveState()
    }

    func setTheme(_ theme: BrowserTheme) {
        engine.setTheme(theme)
        saveState()
    }

    func toggleSidebar() {
        engine.toggleSidebar()
        saveState()
    }

    func setAdBlockEnabled(_ enabled: Bool) {
        engine.setAdBlockEnabled(enabled)
        contentBlocker.setEnabled(enabled)
        saveState()
    }

    func setShowFavicons(_ enabled: Bool) {
        engine.setShowFavicons(enabled)
        saveState()
    }

    func openExtensionConfiguration(for record: InstalledExtensionRecord) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.extensionManager.ensureLoaded(for: record)
            guard let url = self.extensionManager.configurationURL(for: record) else { return }
            self.extensionConfigWindows.open(
                record: record,
                url: url,
                extensionManager: self.extensionManager,
                onOpenExternalURL: { [weak self] externalURL in
                    self?.openURL(externalURL)
                }
            )
        }
    }

    func removeExtension(id: String) {
        extensionConfigWindows.close(id: id)
        extensionManager.remove(id: id)
    }

    func openChromeWebStoreInTab() {
        openURL(ChromeWebStore.storeHomeURL, title: "Chrome Web Store")
    }

    // MARK: - Persistence

    private func saveState() {
        try? persistence.save(engine.state)
    }
}
