import Foundation

/// Pure, deterministic state container and mutator for Browse workspaces, tabs, paging, and history.
public struct BrowserEngine: Equatable, Sendable {
    public private(set) var state: BrowserState

    public init(state: BrowserState = .defaultState()) {
        self.state = state
        normalizeState()
    }

    // MARK: - Computed Accessors

    public var activeWorkspaceIndex: Int {
        state.workspaces.firstIndex(where: { $0.id == state.activeWorkspaceID }) ?? 0
    }

    public var activeWorkspace: Workspace {
        state.workspaces[activeWorkspaceIndex]
    }

    public var activePalette: ThemePalette {
        state.theme.palette(forWorkspaceTintHex: activeWorkspace.tintHex)
    }

    public var activeSite: SiteTab? {
        let ws = activeWorkspace
        if let activeID = ws.activeSiteID, let match = ws.sites.first(where: { $0.id == activeID }) {
            return match
        }
        return visibleSites.first
    }

    /// Sites currently rendered in the Focus (1), Split (up to 2), or Grid (up to 4) viewport.
    public var visibleSites: [SiteTab] {
        let ws = activeWorkspace
        guard !ws.sites.isEmpty else { return [] }
        let pageSize = ws.layoutMode.maxVisibleSites
        let clampedOffset = max(0, min(ws.viewportOffset, max(0, ws.sites.count - 1)))
        let end = min(ws.sites.count, clampedOffset + pageSize)
        return Array(ws.sites[clampedOffset..<end])
    }

    /// Sites immediately before the current viewport slice (shown as "Previous ..." in the status bar).
    public var previousSites: [SiteTab] {
        let ws = activeWorkspace
        let offset = max(0, min(ws.viewportOffset, ws.sites.count))
        guard offset > 0 else { return [] }
        let pageSize = ws.layoutMode.maxVisibleSites
        let start = max(0, offset - pageSize)
        return Array(ws.sites[start..<offset])
    }

    /// Sites immediately after the current viewport slice (shown as "Next ..." in the status bar).
    public var nextSites: [SiteTab] {
        let ws = activeWorkspace
        let pageSize = ws.layoutMode.maxVisibleSites
        let start = min(ws.sites.count, max(0, ws.viewportOffset) + pageSize)
        guard start < ws.sites.count else { return [] }
        let end = min(ws.sites.count, start + pageSize)
        return Array(ws.sites[start..<end])
    }

    public var previousLabel: String? {
        let prev = previousSites
        guard !prev.isEmpty else { return nil }
        return prev.map(\.title).joined(separator: ", ")
    }

    public var nextLabel: String? {
        let next = nextSites
        guard !next.isEmpty else { return nil }
        return next.map(\.title).joined(separator: ", ")
    }

    public var canDeleteActiveWorkspace: Bool {
        state.workspaces.count > 1
    }

    // MARK: - Workspace Operations

    public mutating func selectWorkspace(id: UUID) {
        guard state.workspaces.contains(where: { $0.id == id }) else { return }
        state.activeWorkspaceID = id
        normalizeActiveWorkspace()
    }

    @discardableResult
    public mutating func createWorkspace(name: String, icon: WorkspaceIcon, tintHex: String? = nil) -> Workspace {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanName.isEmpty ? "Untitled" : cleanName
        let workspace = Workspace(
            name: finalName,
            icon: icon,
            tintHex: tintHex ?? icon.defaultTintHex,
            sites: [],
            layoutMode: .focus
        )
        state.workspaces.append(workspace)
        state.activeWorkspaceID = workspace.id
        return workspace
    }

    public mutating func updateWorkspace(id: UUID, name: String, icon: WorkspaceIcon) {
        guard let idx = state.workspaces.firstIndex(where: { $0.id == id }) else { return }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanName.isEmpty {
            state.workspaces[idx].name = cleanName
        }
        if state.workspaces[idx].icon != icon {
            state.workspaces[idx].icon = icon
            state.workspaces[idx].tintHex = icon.defaultTintHex
        }
    }

    @discardableResult
    public mutating func deleteWorkspace(id: UUID) -> Bool {
        // The last workspace always stays (per browser-features.md)
        guard state.workspaces.count > 1 else { return false }
        guard let idx = state.workspaces.firstIndex(where: { $0.id == id }) else { return false }
        state.workspaces.remove(at: idx)
        if state.activeWorkspaceID == id {
            let nextIdx = min(idx, state.workspaces.count - 1)
            state.activeWorkspaceID = state.workspaces[nextIdx].id
        }
        normalizeActiveWorkspace()
        return true
    }

    public mutating func moveWorkspace(from sourceIndex: Int, to destinationIndex: Int) {
        guard sourceIndex != destinationIndex,
              state.workspaces.indices.contains(sourceIndex),
              destinationIndex >= 0,
              destinationIndex <= state.workspaces.count else { return }
        let item = state.workspaces.remove(at: sourceIndex)
        let adjusted = destinationIndex > sourceIndex ? destinationIndex - 1 : destinationIndex
        let clamped = max(0, min(adjusted, state.workspaces.count))
        state.workspaces.insert(item, at: clamped)
    }

    public mutating func nudgeWorkspace(id: UUID, delta: Int) {
        guard let idx = state.workspaces.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + delta
        guard state.workspaces.indices.contains(target) else { return }
        state.workspaces.swapAt(idx, target)
    }

    // MARK: - Site Operations

    @discardableResult
    public mutating func openSite(urlString: String, title: String? = nil) -> SiteTab {
        let wsIdx = activeWorkspaceIndex
        let hostTitle: String = {
            if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return title
            }
            if let url = URL(string: urlString), let host = url.host, !host.isEmpty {
                return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            }
            return urlString
        }()

        let tab = SiteTab(title: hostTitle, urlString: urlString)
        state.workspaces[wsIdx].sites.append(tab)
        state.workspaces[wsIdx].activeSiteID = tab.id
        ensureSiteVisible(siteID: tab.id, inWorkspaceAt: wsIdx)
        recordHistory(title: hostTitle, urlString: urlString, badgeColorHex: tab.badgeColorHex)
        return tab
    }

    public mutating func selectSite(id: UUID) {
        let wsIdx = activeWorkspaceIndex
        guard state.workspaces[wsIdx].sites.contains(where: { $0.id == id }) else { return }
        state.workspaces[wsIdx].activeSiteID = id
        ensureSiteVisible(siteID: id, inWorkspaceAt: wsIdx)
    }

    public mutating func updateSite(id: UUID, title: String? = nil, urlString: String? = nil, faviconURLString: String? = nil) {
        for wsIdx in state.workspaces.indices {
            if let siteIdx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == id }) {
                if let title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    state.workspaces[wsIdx].sites[siteIdx].title = title
                }
                if let urlString, !urlString.isEmpty {
                    state.workspaces[wsIdx].sites[siteIdx].urlString = urlString
                    state.workspaces[wsIdx].sites[siteIdx].badgeColorHex = SiteTab.deterministicBadgeHex(for: urlString)
                }
                if let faviconURLString {
                    state.workspaces[wsIdx].sites[siteIdx].faviconURLString = faviconURLString
                }
                let updated = state.workspaces[wsIdx].sites[siteIdx]
                recordHistory(title: updated.title, urlString: updated.urlString, badgeColorHex: updated.badgeColorHex)
                return
            }
        }
    }

    public mutating func closeSite(id: UUID) {
        let wsIdx = activeWorkspaceIndex
        guard let siteIdx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == id }) else { return }
        state.workspaces[wsIdx].sites.remove(at: siteIdx)

        let remaining = state.workspaces[wsIdx].sites
        if remaining.isEmpty {
            state.workspaces[wsIdx].activeSiteID = nil
            state.workspaces[wsIdx].viewportOffset = 0
        } else {
            if state.workspaces[wsIdx].activeSiteID == id {
                let nextIdx = min(siteIdx, remaining.count - 1)
                state.workspaces[wsIdx].activeSiteID = remaining[nextIdx].id
            }
            clampViewportOffset(inWorkspaceAt: wsIdx)
            if let activeID = state.workspaces[wsIdx].activeSiteID {
                ensureSiteVisible(siteID: activeID, inWorkspaceAt: wsIdx)
            }
        }
    }

    public mutating func moveSite(from sourceIndex: Int, to destinationIndex: Int) {
        let wsIdx = activeWorkspaceIndex
        let count = state.workspaces[wsIdx].sites.count
        guard sourceIndex != destinationIndex,
              sourceIndex >= 0, sourceIndex < count,
              destinationIndex >= 0, destinationIndex <= count else { return }
        let item = state.workspaces[wsIdx].sites.remove(at: sourceIndex)
        let adjusted = destinationIndex > sourceIndex ? destinationIndex - 1 : destinationIndex
        let clamped = max(0, min(adjusted, state.workspaces[wsIdx].sites.count))
        state.workspaces[wsIdx].sites.insert(item, at: clamped)
        if let activeID = state.workspaces[wsIdx].activeSiteID {
            ensureSiteVisible(siteID: activeID, inWorkspaceAt: wsIdx)
        }
    }

    @discardableResult
    public mutating func moveSite(id siteID: UUID, toWorkspaceID targetWorkspaceID: UUID) -> Bool {
        guard let targetWsIdx = state.workspaces.firstIndex(where: { $0.id == targetWorkspaceID }) else {
            return false
        }
        guard let sourceWsIdx = state.workspaces.firstIndex(where: { ws in
            ws.sites.contains(where: { $0.id == siteID })
        }), sourceWsIdx != targetWsIdx else {
            return false
        }
        guard let siteIdx = state.workspaces[sourceWsIdx].sites.firstIndex(where: { $0.id == siteID }) else {
            return false
        }

        let movedSite = state.workspaces[sourceWsIdx].sites.remove(at: siteIdx)

        let remaining = state.workspaces[sourceWsIdx].sites
        if remaining.isEmpty {
            state.workspaces[sourceWsIdx].activeSiteID = nil
            state.workspaces[sourceWsIdx].viewportOffset = 0
        } else {
            if state.workspaces[sourceWsIdx].activeSiteID == siteID {
                let nextIdx = min(siteIdx, remaining.count - 1)
                state.workspaces[sourceWsIdx].activeSiteID = remaining[nextIdx].id
            }
            clampViewportOffset(inWorkspaceAt: sourceWsIdx)
            if let activeID = state.workspaces[sourceWsIdx].activeSiteID {
                ensureSiteVisible(siteID: activeID, inWorkspaceAt: sourceWsIdx)
            }
        }

        state.workspaces[targetWsIdx].sites.append(movedSite)
        state.workspaces[targetWsIdx].activeSiteID = movedSite.id
        ensureSiteVisible(siteID: movedSite.id, inWorkspaceAt: targetWsIdx)
        return true
    }

    public mutating func nudgeActiveSite(delta: Int) {
        let wsIdx = activeWorkspaceIndex
        guard let activeID = state.workspaces[wsIdx].activeSiteID,
              let idx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == activeID }) else { return }
        let target = idx + delta
        guard state.workspaces[wsIdx].sites.indices.contains(target) else { return }
        state.workspaces[wsIdx].sites.swapAt(idx, target)
        ensureSiteVisible(siteID: activeID, inWorkspaceAt: wsIdx)
    }

    // MARK: - Layout & Viewport Paging

    public mutating func setLayoutMode(_ mode: LayoutMode) {
        let wsIdx = activeWorkspaceIndex
        state.workspaces[wsIdx].layoutMode = mode
        if let activeID = state.workspaces[wsIdx].activeSiteID,
           let idx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == activeID }) {
            let pageSize = mode.maxVisibleSites
            state.workspaces[wsIdx].viewportOffset = (idx / pageSize) * pageSize
            clampViewportOffset(inWorkspaceAt: wsIdx)
        } else {
            clampViewportOffset(inWorkspaceAt: wsIdx)
        }
    }

    public mutating func setSplitRatio(_ ratio: Double) {
        let wsIdx = activeWorkspaceIndex
        state.workspaces[wsIdx].splitRatio = min(max(ratio, Workspace.minSplitRatio), Workspace.maxSplitRatio)
    }

    public mutating func resetSplitRatio() {
        setSplitRatio(0.5)
    }

    @discardableResult
    public mutating func toggleTextOnlyMode(siteID: UUID) -> Bool {
        for wsIdx in state.workspaces.indices {
            if let siteIdx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == siteID }) {
                state.workspaces[wsIdx].sites[siteIdx].isTextOnlyMode.toggle()
                return state.workspaces[wsIdx].sites[siteIdx].isTextOnlyMode
            }
        }
        return false
    }

    public mutating func setTextOnlyMode(siteID: UUID, enabled: Bool) {
        for wsIdx in state.workspaces.indices {
            if let siteIdx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == siteID }) {
                state.workspaces[wsIdx].sites[siteIdx].isTextOnlyMode = enabled
                return
            }
        }
    }

    @discardableResult
    public mutating func adjustPageZoom(siteID: UUID, delta: Double) -> Double {
        for wsIdx in state.workspaces.indices {
            if let siteIdx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == siteID }) {
                let updated = SiteTab.clampPageZoom(state.workspaces[wsIdx].sites[siteIdx].pageZoom + delta)
                state.workspaces[wsIdx].sites[siteIdx].pageZoom = updated
                return updated
            }
        }
        return 1.0
    }

    @discardableResult
    public mutating func resetPageZoom(siteID: UUID) -> Double {
        for wsIdx in state.workspaces.indices {
            if let siteIdx = state.workspaces[wsIdx].sites.firstIndex(where: { $0.id == siteID }) {
                state.workspaces[wsIdx].sites[siteIdx].pageZoom = 1.0
                return 1.0
            }
        }
        return 1.0
    }

    public mutating func pagePrevious() {
        let wsIdx = activeWorkspaceIndex
        let pageSize = state.workspaces[wsIdx].layoutMode.maxVisibleSites
        let currentOffset = state.workspaces[wsIdx].viewportOffset
        guard currentOffset > 0 else { return }
        let newOffset = max(0, currentOffset - pageSize)
        state.workspaces[wsIdx].viewportOffset = newOffset
        if state.workspaces[wsIdx].sites.indices.contains(newOffset) {
            state.workspaces[wsIdx].activeSiteID = state.workspaces[wsIdx].sites[newOffset].id
        }
    }

    public mutating func pageNext() {
        let wsIdx = activeWorkspaceIndex
        let pageSize = state.workspaces[wsIdx].layoutMode.maxVisibleSites
        let count = state.workspaces[wsIdx].sites.count
        let currentOffset = state.workspaces[wsIdx].viewportOffset
        let nextStart = currentOffset + pageSize
        guard nextStart < count else { return }
        state.workspaces[wsIdx].viewportOffset = nextStart
        state.workspaces[wsIdx].activeSiteID = state.workspaces[wsIdx].sites[nextStart].id
    }

    // MARK: - Preferences

    public mutating func setTheme(_ theme: BrowserTheme) {
        state.theme = theme
    }

    public mutating func toggleSidebar() {
        state.isSidebarCollapsed.toggle()
    }

    public mutating func setAdBlockEnabled(_ enabled: Bool) {
        state.isAdBlockEnabled = enabled
    }

    public mutating func setShowFavicons(_ enabled: Bool) {
        state.showFavicons = enabled
    }

    // MARK: - Helpers

    private mutating func recordHistory(title: String, urlString: String, badgeColorHex: String) {
        guard urlString.hasPrefix("http://") || urlString.hasPrefix("https://") else { return }
        let key = URLResolver.canonicalKey(urlString)
        state.history.removeAll { URLResolver.canonicalKey($0.urlString) == key }
        state.history.insert(
            HistoryEntry(title: title, urlString: urlString, badgeColorHex: badgeColorHex, visitedAt: Date()),
            at: 0
        )
        if state.history.count > 200 {
            state.history = Array(state.history.prefix(200))
        }
    }

    private mutating func normalizeState() {
        if state.workspaces.isEmpty {
            let fallback = Workspace(name: "Personal", icon: .mountain)
            state.workspaces = [fallback]
            state.activeWorkspaceID = fallback.id
        } else if !state.workspaces.contains(where: { $0.id == state.activeWorkspaceID }) {
            state.activeWorkspaceID = state.workspaces[0].id
        }
        normalizeActiveWorkspace()
    }

    private mutating func normalizeActiveWorkspace() {
        let wsIdx = activeWorkspaceIndex
        let sites = state.workspaces[wsIdx].sites
        if sites.isEmpty {
            state.workspaces[wsIdx].activeSiteID = nil
            state.workspaces[wsIdx].viewportOffset = 0
            return
        }
        if let activeID = state.workspaces[wsIdx].activeSiteID,
           sites.contains(where: { $0.id == activeID }) {
            ensureSiteVisible(siteID: activeID, inWorkspaceAt: wsIdx)
        } else {
            state.workspaces[wsIdx].activeSiteID = sites[0].id
            state.workspaces[wsIdx].viewportOffset = 0
        }
    }

    private mutating func ensureSiteVisible(siteID: UUID, inWorkspaceAt wsIdx: Int) {
        let sites = state.workspaces[wsIdx].sites
        guard let idx = sites.firstIndex(where: { $0.id == siteID }) else { return }
        let pageSize = state.workspaces[wsIdx].layoutMode.maxVisibleSites
        let offset = state.workspaces[wsIdx].viewportOffset
        if idx < offset || idx >= offset + pageSize {
            // Align to the page containing idx
            let aligned = (idx / pageSize) * pageSize
            state.workspaces[wsIdx].viewportOffset = aligned
        }
        clampViewportOffset(inWorkspaceAt: wsIdx)
    }

    private mutating func clampViewportOffset(inWorkspaceAt wsIdx: Int) {
        let count = state.workspaces[wsIdx].sites.count
        if count == 0 {
            state.workspaces[wsIdx].viewportOffset = 0
            return
        }
        let maxOffset = max(0, count - 1)
        state.workspaces[wsIdx].viewportOffset = max(0, min(state.workspaces[wsIdx].viewportOffset, maxOffset))
    }
}
