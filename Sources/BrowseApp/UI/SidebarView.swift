import AppKit
import SwiftUI
import UniformTypeIdentifiers
import BrowseCore

struct SidebarView: View {
    @Bindable var model: BrowserAppModel
    let onCloseWindow: () -> Void
    let onMinimizeWindow: () -> Void
    let onToggleFullscreen: () -> Void
    let onFillScreen: () -> Void

    @State private var hoveredSiteID: UUID?
    @State private var hoveredWorkspaceID: UUID?

    private var palette: ThemePalette { model.activePalette }
    private var isCollapsed: Bool { model.state.isSidebarCollapsed }

    var body: some View {
        VStack(alignment: isCollapsed ? .center : .leading, spacing: 0) {
            windowControlsSection
                .padding(.top, 12)
                .padding(.bottom, isCollapsed ? 14 : 18)
                .padding(.horizontal, isCollapsed ? 0 : 12)

            if isCollapsed {
                collapsedWorkspaceList
            } else {
                expandedWorkspaceList
            }

            Spacer(minLength: 8)

            bottomControlsSection
                .padding(.horizontal, isCollapsed ? 0 : 12)
                .padding(.bottom, 10)
        }
        .frame(width: isCollapsed ? 52 : 220)
        .frame(maxHeight: .infinity)
        .background(
            Color(palette.sidebarBackground)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    onFillScreen()
                }
        )
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(palette.divider))
                .frame(width: 1)
        }
    }

    // MARK: - Window Controls

    @ViewBuilder
    private var windowControlsSection: some View {
        if isCollapsed {
            VStack(spacing: 8) {
                windowButton(symbol: "xmark", help: "Close window", action: onCloseWindow)
                windowButton(symbol: "minus", help: "Minimise window", action: onMinimizeWindow)
                windowButton(
                    symbol: model.isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                    help: model.isFullscreen ? "Floating window" : "Full screen",
                    action: onToggleFullscreen
                )
            }
            .background(WindowDragHandle(onDoubleClick: onFillScreen))
        } else {
            HStack(spacing: 8) {
                windowButton(symbol: "xmark", help: "Close window", action: onCloseWindow)
                windowButton(symbol: "minus", help: "Minimise window", action: onMinimizeWindow)
                windowButton(
                    symbol: model.isFullscreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                    help: model.isFullscreen ? "Floating window" : "Full screen",
                    action: onToggleFullscreen
                )
                Spacer()
            }
            .background(WindowDragHandle(onDoubleClick: onFillScreen))
        }
    }

    private func windowButton(symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Color(palette.windowButtonIcon))
                .frame(width: 16, height: 16)
                .background(Circle().fill(Color(palette.windowButtonBackground)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Expanded Sidebar

    private var expandedWorkspaceList: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(model.state.workspaces.enumerated()), id: \.element.id) { wsIndex, workspace in
                    let isActiveWorkspace = workspace.id == model.activeWorkspace.id

                    VStack(alignment: .leading, spacing: 2) {
                        if model.dropTargetWorkspaceIndex == wsIndex {
                            insertionLine
                        }

                        expandedWorkspaceHeader(workspace: workspace, isActive: isActiveWorkspace)
                            .onDrag {
                                model.draggingWorkspaceID = workspace.id
                                return NSItemProvider(object: "workspace:\(workspace.id.uuidString)" as NSString)
                            }
                            .onDrop(of: [.text], delegate: WorkspaceDropDelegate(
                                targetIndex: wsIndex,
                                targetWorkspaceID: workspace.id,
                                model: model
                            ))

                        if isActiveWorkspace && !workspace.sites.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(workspace.sites.enumerated()), id: \.element.id) { siteIndex, site in
                                    VStack(spacing: 0) {
                                        if model.dropTargetSiteIndex == siteIndex {
                                            insertionLine
                                        }
                                        expandedSiteRow(site: site)
                                            .onDrag {
                                                model.draggingSiteID = site.id
                                                return NSItemProvider(object: "site:\(site.id.uuidString)" as NSString)
                                            }
                                            .onDrop(of: [.text], delegate: SiteDropDelegate(
                                                targetIndex: siteIndex,
                                                model: model
                                            ))
                                    }
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .padding(isActiveWorkspace ? 6 : 0)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isActiveWorkspace ? Color(palette.activeCategoryBackground) : .clear)
                    )
                    .padding(.bottom, isActiveWorkspace ? 6 : 2)
                }

                Button {
                    model.workspacePendingDelete = nil
                    model.workspaceEditorMode = .create
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .medium))
                        Text("New workspace")
                            .font(.system(size: 12.5, weight: .regular))
                        Spacer()
                    }
                    .foregroundStyle(Color(palette.secondaryText))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
                .help("Create a new workspace")
            }
            .padding(.horizontal, 8)
        }
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    onFillScreen()
                }
        )
    }

    private func expandedWorkspaceHeader(workspace: Workspace, isActive: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: workspace.icon.symbolName)
                .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? Color(palette.focusOutline) : Color(palette.secondaryText))
                .frame(width: 16, height: 16)
            Text(workspace.name)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            if !isActive && model.isWorkspacePlayingAudio(workspace) {
                let isMuted = model.isWorkspaceMuted(workspace)
                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isMuted ? Color(palette.mutedText) : Color(palette.focusOutline))
                    .help(isMuted ? "Audio muted" : "Playing media")
            }
            Spacer(minLength: 4)
            ZStack(alignment: .trailing) {
                if isActive {
                    Button {
                        model.workspacePendingDelete = nil
                        model.workspaceEditorMode = .edit(workspace)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(palette.secondaryText))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Edit workspace")
                } else if !workspace.sites.isEmpty {
                    Text("\(workspace.sites.count)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(palette.mutedText))
                        .padding(.trailing, 4)
                }
            }
            .frame(width: 22, height: 22)
        }
        .foregroundStyle(isActive ? Color(palette.primaryText) : Color(palette.secondaryText))
        .padding(.horizontal, 8)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    model.dropTargetWorkspaceIDForSite == workspace.id
                        ? Color(palette.surfaceActive)
                        : (hoveredWorkspaceID == workspace.id && !isActive ? Color(palette.surfaceHighlight) : .clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(model.dropTargetWorkspaceIDForSite == workspace.id ? Color(palette.focusOutline) : .clear, lineWidth: 1.5)
        )
        .opacity(model.draggingWorkspaceID == workspace.id ? 0.45 : 1.0)
        .contentShape(Rectangle())
        .help("\(workspace.name) — \(workspace.sites.count) \(workspace.sites.count == 1 ? "site" : "sites")")
        .onHover { isHovering in
            hoveredWorkspaceID = isHovering ? workspace.id : (hoveredWorkspaceID == workspace.id ? nil : hoveredWorkspaceID)
        }
        .onTapGesture {
            model.selectWorkspace(id: workspace.id)
        }
        .contextMenu {
            if !workspace.sites.isEmpty {
                Button(model.isWorkspaceMuted(workspace) ? "Unmute Audio/Video" : "Mute Audio/Video") {
                    model.toggleMuteWorkspace(workspace)
                }
                Divider()
            }
            Button("Edit workspace…") {
                model.workspaceEditorMode = .edit(workspace)
            }
            if model.state.workspaces.count > 1 {
                Button("Delete workspace…", role: .destructive) {
                    model.workspacePendingDelete = workspace
                }
            }
        }
    }

    private func expandedSiteRow(site: SiteTab) -> some View {
        let isFocused = model.activeSite?.id == site.id
        let isVisible = model.visibleSites.contains(where: { $0.id == site.id })
        let isHovered = hoveredSiteID == site.id
        let showClose = isFocused || isHovered

        return HStack(spacing: 8) {
            if model.state.showFavicons {
                SiteFaviconView(site: site, size: 14) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color(hex: site.badgeColorHex))
                        .frame(width: 9, height: 9)
                }
                .frame(width: 14, height: 14)
            } else {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(hex: site.badgeColorHex))
                    .frame(width: 9, height: 9)
            }

            Text(site.title)
                .font(.system(size: 12.5, weight: isFocused ? .medium : .regular))
                .foregroundStyle(isVisible ? Color(palette.primaryText) : Color(palette.secondaryText))
                .lineLimit(1)

            Spacer(minLength: 4)

            if model.isSitePlayingAudio(site.id) || model.isSiteMuted(site.id) {
                let isMuted = model.isSiteMuted(site.id)
                Button {
                    model.toggleMuteSite(id: site.id)
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(isMuted ? Color(palette.mutedText) : Color(palette.focusOutline))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isMuted ? "Unmute audio/video" : "Mute audio/video")
            }

            if site.isTextOnlyMode {
                Image(systemName: "newspaper.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color(palette.focusOutline))
                    .frame(width: 14, height: 14)
                    .help("Text-only newspaper mode active")
            }

            Button {
                model.closeSite(id: site.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color(palette.secondaryText))
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(showClose ? 1 : 0)
            .allowsHitTesting(showClose)
            .help("Close site")
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    isFocused
                        ? Color(palette.surfaceActive)
                        : (isVisible ? Color(palette.surfaceHighlight) : (isHovered ? Color(palette.surfaceHighlight).opacity(0.6) : .clear))
                )
        )
        .opacity(model.draggingSiteID == site.id ? 0.45 : 1.0)
        .contentShape(Rectangle())
        .help("\(site.title) (\(site.displayHost))")
        .onHover { hovering in
            hoveredSiteID = hovering ? site.id : (hoveredSiteID == site.id ? nil : hoveredSiteID)
        }
        .onTapGesture {
            model.selectSite(id: site.id)
        }
        .contextMenu {
            Button(model.isSiteMuted(site.id) ? "Unmute Audio/Video" : "Mute Audio/Video") {
                model.toggleMuteSite(id: site.id)
            }
            Divider()
            Button("Close Site", role: .destructive) {
                model.closeSite(id: site.id)
            }
        }
    }

    // MARK: - Collapsed Sidebar

    private var collapsedWorkspaceList: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                ForEach(Array(model.state.workspaces.enumerated()), id: \.element.id) { wsIndex, workspace in
                    let isActive = workspace.id == model.activeWorkspace.id
                    let isSiteDropTarget = model.dropTargetWorkspaceIDForSite == workspace.id

                    VStack(spacing: 6) {
                        Button {
                            model.selectWorkspace(id: workspace.id)
                        } label: {
                            Image(systemName: workspace.icon.symbolName)
                                .font(.system(size: 13.5, weight: isActive ? .semibold : .regular))
                                .foregroundStyle(isActive || isSiteDropTarget ? Color(palette.focusOutline) : Color(palette.secondaryText))
                                .frame(width: 30, height: 24)
                                .overlay(alignment: .bottomTrailing) {
                                    if !isActive && model.isWorkspacePlayingAudio(workspace) {
                                        let isMuted = model.isWorkspaceMuted(workspace)
                                        Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                            .font(.system(size: 7.5, weight: .bold))
                                            .foregroundStyle(isMuted ? Color(palette.mutedText) : Color(palette.focusOutline))
                                            .padding(2)
                                            .background(Circle().fill(Color(palette.sidebarBackground)))
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .help("\(workspace.name) — \(workspace.sites.count) \(workspace.sites.count == 1 ? "site" : "sites")")
                        .contextMenu {
                            if !workspace.sites.isEmpty {
                                Button(model.isWorkspaceMuted(workspace) ? "Unmute Audio/Video" : "Mute Audio/Video") {
                                    model.toggleMuteWorkspace(workspace)
                                }
                                Divider()
                            }
                            Button("Edit workspace…") {
                                model.workspaceEditorMode = .edit(workspace)
                            }
                            if model.state.workspaces.count > 1 {
                                Button("Delete workspace…", role: .destructive) {
                                    model.workspacePendingDelete = workspace
                                }
                            }
                        }

                        if isActive && !workspace.sites.isEmpty {
                            VStack(spacing: 5) {
                                ForEach(workspace.sites) { site in
                                    let isVisible = model.visibleSites.contains(where: { $0.id == site.id })
                                    let isFocused = model.activeSite?.id == site.id

                                    Button {
                                        model.selectSite(id: site.id)
                                    } label: {
                                        Group {
                                            if model.state.showFavicons {
                                                SiteFaviconView(site: site, size: 16) {
                                                    collapsedSiteInitialBadge(for: site)
                                                }
                                                .frame(width: 22, height: 22)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                        .fill(Color(palette.surfaceHighlight))
                                                )
                                            } else {
                                                collapsedSiteInitialBadge(for: site)
                                            }
                                        }
                                        .padding(3)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(isVisible ? Color(palette.surfaceActive) : .clear)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(isFocused ? Color(palette.focusOutline) : .clear, lineWidth: 1.5)
                                        )
                                        .overlay(alignment: .bottomTrailing) {
                                            if model.isSitePlayingAudio(site.id) || model.isSiteMuted(site.id) {
                                                let isMuted = model.isSiteMuted(site.id)
                                                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                                    .font(.system(size: 7.5, weight: .bold))
                                                    .foregroundStyle(isMuted ? Color(palette.mutedText) : Color(palette.focusOutline))
                                                    .padding(2)
                                                    .background(Circle().fill(Color(palette.sidebarBackground)))
                                            }
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .opacity(model.draggingSiteID == site.id ? 0.45 : 1.0)
                                    .help("\(site.title) (\(site.displayHost))")
                                    .contextMenu {
                                        Button(model.isSiteMuted(site.id) ? "Unmute Audio/Video" : "Mute Audio/Video") {
                                            model.toggleMuteSite(id: site.id)
                                        }
                                        Divider()
                                        Button("Close Site", role: .destructive) {
                                            model.closeSite(id: site.id)
                                        }
                                    }
                                    .onDrag {
                                        model.draggingSiteID = site.id
                                        return NSItemProvider(object: "site:\(site.id.uuidString)" as NSString)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, isActive ? 6 : 2)
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSiteDropTarget ? Color(palette.surfaceActive) : (isActive ? Color(palette.activeCategoryBackground) : .clear))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(isSiteDropTarget ? Color(palette.focusOutline) : .clear, lineWidth: 1.5)
                    )
                    .onDrop(of: [.text], delegate: WorkspaceDropDelegate(
                        targetIndex: wsIndex,
                        targetWorkspaceID: workspace.id,
                        model: model
                    ))
                }

                Button {
                    model.workspaceEditorMode = .create
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(palette.secondaryText))
                        .frame(width: 30, height: 28)
                }
                .buttonStyle(.plain)
                .help("Create a new workspace")
            }
        }
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    onFillScreen()
                }
        )
    }

    // MARK: - Bottom Controls

    @ViewBuilder
    private var bottomControlsSection: some View {
        if isCollapsed {
            VStack(spacing: 8) {
                settingsButton
                collapseButton
            }
        } else {
            HStack(spacing: 8) {
                collapseButton
                settingsButton
                Spacer()
            }
        }
    }

    private var collapseButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                model.toggleSidebar()
            }
        } label: {
            Image(systemName: "sidebar.left")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(palette.secondaryText))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isCollapsed ? "Expand sidebar (⌘\\)" : "Collapse sidebar (⌘\\)")
    }

    private var settingsButton: some View {
        Button {
            model.isOpenSitePresented = false
            model.isEditAddressPresented = false
            model.workspaceEditorMode = nil
            model.isSettingsPresented.toggle()
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(model.isSettingsPresented ? Color(palette.focusOutline) : Color(palette.secondaryText))
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(model.isSettingsPresented ? Color(palette.surfaceActive) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Settings (⌘,)")
    }

    private func collapsedSiteInitialBadge(for site: SiteTab) -> some View {
        Text(site.initialLetter)
            .font(.system(size: 10.5, weight: .bold))
            .foregroundStyle(Color.black.opacity(0.82))
            .frame(width: 22, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(hex: site.badgeColorHex))
            )
    }

    private var insertionLine: some View {
        Rectangle()
            .fill(Color(palette.focusOutline))
            .frame(height: 2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
    }
}

// MARK: - Site Favicon View

@MainActor
private enum FaviconImageCache {
    static let shared: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        return cache
    }()
}

private struct SiteFaviconView<Fallback: View>: View {
    let site: SiteTab
    let size: CGFloat
    @ViewBuilder let fallback: () -> Fallback

    @State private var image: NSImage?

    private var candidateURLString: String? {
        if let explicit = site.faviconURLString, !explicit.isEmpty {
            return explicit
        }
        guard let url = URL(string: site.urlString),
              let scheme = url.scheme,
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return "\(scheme)://\(host)/favicon.ico"
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            } else {
                fallback()
            }
        }
        .task(id: candidateURLString) {
            await loadFavicon()
        }
    }

    @MainActor
    private func loadFavicon() async {
        guard let urlString = candidateURLString, let url = URL(string: urlString) else {
            image = nil
            return
        }
        let cacheKey = urlString as NSString
        if let cached = FaviconImageCache.shared.object(forKey: cacheKey) {
            image = cached
            return
        }
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 8
            let (data, response) = try await URLSession.shared.data(for: request)
            guard !Task.isCancelled else { return }
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                image = nil
                return
            }
            if let loaded = NSImage(data: data), loaded.size.width > 0, loaded.size.height > 0 {
                FaviconImageCache.shared.setObject(loaded, forKey: cacheKey)
                image = loaded
            } else {
                image = nil
            }
        } catch {
            if !Task.isCancelled {
                image = nil
            }
        }
    }
}

// MARK: - Window Drag Handle

private struct WindowDragHandle: NSViewRepresentable {
    let onDoubleClick: () -> Void

    func makeNSView(context: Context) -> DraggableNSView {
        let view = DraggableNSView()
        view.onDoubleClick = onDoubleClick
        return view
    }
    func updateNSView(_ nsView: DraggableNSView, context: Context) {
        nsView.onDoubleClick = onDoubleClick
    }
}

private final class DraggableNSView: NSView {
    var onDoubleClick: (() -> Void)?
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
            return
        }
        super.mouseDown(with: event)
    }
}

// MARK: - Drag & Drop Delegates

private struct SiteDropDelegate: DropDelegate {
    let targetIndex: Int
    let model: BrowserAppModel

    func dropEntered(info: DropInfo) {
        if model.draggingSiteID != nil {
            model.dropTargetSiteIndex = targetIndex
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard model.draggingSiteID != nil else { return DropProposal(operation: .forbidden) }
        model.dropTargetSiteIndex = targetIndex
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let draggedID = model.draggingSiteID,
              let sourceIdx = model.activeWorkspace.sites.firstIndex(where: { $0.id == draggedID }) else {
            model.clearDragState()
            return false
        }
        model.moveSite(from: sourceIdx, to: targetIndex)
        return true
    }

    func dropExited(info: DropInfo) {
        if model.dropTargetSiteIndex == targetIndex {
            model.dropTargetSiteIndex = nil
        }
    }
}

private struct WorkspaceDropDelegate: DropDelegate {
    let targetIndex: Int
    let targetWorkspaceID: UUID
    let model: BrowserAppModel

    private var canAcceptDraggedSite: Bool {
        model.draggingSiteID != nil && targetWorkspaceID != model.activeWorkspace.id
    }

    func dropEntered(info: DropInfo) {
        if model.draggingWorkspaceID != nil {
            model.dropTargetWorkspaceIndex = targetIndex
        } else if canAcceptDraggedSite {
            model.dropTargetSiteIndex = nil
            model.dropTargetWorkspaceIDForSite = targetWorkspaceID
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        if model.draggingWorkspaceID != nil {
            model.dropTargetWorkspaceIndex = targetIndex
            return DropProposal(operation: .move)
        }
        if canAcceptDraggedSite {
            model.dropTargetSiteIndex = nil
            model.dropTargetWorkspaceIDForSite = targetWorkspaceID
            return DropProposal(operation: .move)
        }
        return DropProposal(operation: .forbidden)
    }

    func performDrop(info: DropInfo) -> Bool {
        if let draggedWorkspaceID = model.draggingWorkspaceID,
           let sourceIdx = model.state.workspaces.firstIndex(where: { $0.id == draggedWorkspaceID }) {
            model.moveWorkspace(from: sourceIdx, to: targetIndex)
            return true
        }
        if let draggedSiteID = model.draggingSiteID, targetWorkspaceID != model.activeWorkspace.id {
            model.moveSite(id: draggedSiteID, toWorkspaceID: targetWorkspaceID)
            return true
        }
        model.clearDragState()
        return false
    }

    func dropExited(info: DropInfo) {
        if model.dropTargetWorkspaceIndex == targetIndex {
            model.dropTargetWorkspaceIndex = nil
        }
        if model.dropTargetWorkspaceIDForSite == targetWorkspaceID {
            model.dropTargetWorkspaceIDForSite = nil
        }
    }
}
