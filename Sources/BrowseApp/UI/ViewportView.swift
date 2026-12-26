import AppKit
import SwiftUI
import WebKit
import BrowseCore

struct ViewportView: View {
    @Bindable var model: BrowserAppModel
    @State private var isResizingSplit: Bool = false
    @State private var isHoveringSplitDivider: Bool = false
    @State private var dragStartRatio: Double?

    private var palette: ThemePalette { model.activePalette }
    private var visible: [SiteTab] { model.visibleSites }
    private var layoutMode: LayoutMode { model.activeWorkspace.layoutMode }

    var body: some View {
        ZStack {
            Color(palette.canvasBackground)

            if visible.isEmpty {
                emptyWorkspaceView
            } else {
                siteLayoutGrid
                edgeNavigationButtons
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Empty Workspace

    private var emptyWorkspaceView: some View {
        VStack(spacing: 16) {
            Text("Nothing open in \(model.activeWorkspace.name)")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(Color(palette.primaryText))

            Button {
                model.isOpenSitePresented = true
            } label: {
                Text("Open a site")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.88))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white)
                    )
            }
            .buttonStyle(.plain)
            .help("Open a site (⌘T)")
        }
    }

    // MARK: - Focus / Split / Grid Layout (Stable Single-Level Hierarchy)

    /// Renders all visible sites in one flat `ForEach` so switching between Focus, Split,
    /// and Grid repositions existing `WebViewContainer` instances without tearing down or
    /// reparenting `WKWebView`s (which previously could leave panes blank).
    private var siteLayoutGrid: some View {
        GeometryReader { proxy in
            let sites = visible
            let size = CGSize(width: max(1, proxy.size.width), height: max(1, proxy.size.height))
            let handleWidth: CGFloat = 6
            let frames = computePaneFrames(
                count: sites.count,
                mode: layoutMode,
                in: size,
                splitRatio: model.activeWorkspace.splitRatio,
                handleWidth: handleWidth
            )
            let showOutline = sites.count > 1 && layoutMode != .focus

            ZStack(alignment: .topLeading) {
                ForEach(Array(sites.enumerated()), id: \.element.id) { index, site in
                    let rect = index < frames.count ? frames[index] : CGRect(origin: .zero, size: size)
                    paneView(for: site, showFocusOutline: showOutline)
                        .frame(width: max(1, rect.width), height: max(1, rect.height))
                        .offset(x: rect.minX, y: rect.minY)
                }

                if layoutMode == .split && sites.count == 2 {
                    let usableWidth = max(1, size.width - handleWidth)
                    let leftWidth = usableWidth * CGFloat(model.activeWorkspace.splitRatio)

                    splitResizeHandle(usableWidth: usableWidth)
                        .frame(width: handleWidth, height: size.height)
                        .offset(x: leftWidth, y: 0)

                    // Transparent shield prevents WKWebView from swallowing drag events mid-resize
                    if isResizingSplit {
                        Color.clear
                            .frame(width: size.width, height: size.height)
                            .contentShape(Rectangle())
                            .allowsHitTesting(true)
                    }
                }
            }
        }
    }

    private func computePaneFrames(
        count: Int,
        mode: LayoutMode,
        in size: CGSize,
        splitRatio: Double,
        handleWidth: CGFloat
    ) -> [CGRect] {
        guard count > 0 else { return [] }
        let width = max(1, size.width)
        let height = max(1, size.height)

        if mode == .focus || count == 1 {
            return [CGRect(x: 0, y: 0, width: width, height: height)]
        }

        if mode == .split && count == 2 {
            let usableWidth = max(1, width - handleWidth)
            let leftWidth = usableWidth * CGFloat(splitRatio)
            let rightWidth = max(1, usableWidth - leftWidth)
            return [
                CGRect(x: 0, y: 0, width: leftWidth, height: height),
                CGRect(x: leftWidth + handleWidth, y: 0, width: rightWidth, height: height)
            ]
        }

        // Grid mode (2, 3, or 4 visible sites)
        let gap: CGFloat = 2
        if count == 2 {
            let colW = max(1, (width - gap) / 2)
            let rightW = max(1, width - colW - gap)
            return [
                CGRect(x: 0, y: 0, width: colW, height: height),
                CGRect(x: colW + gap, y: 0, width: rightW, height: height)
            ]
        }

        let colW = max(1, (width - gap) / 2)
        let rightW = max(1, width - colW - gap)
        let rowH = max(1, (height - gap) / 2)
        let bottomH = max(1, height - rowH - gap)

        if count == 3 {
            return [
                CGRect(x: 0, y: 0, width: colW, height: rowH),
                CGRect(x: colW + gap, y: 0, width: rightW, height: rowH),
                CGRect(x: 0, y: rowH + gap, width: width, height: bottomH)
            ]
        }

        return [
            CGRect(x: 0, y: 0, width: colW, height: rowH),
            CGRect(x: colW + gap, y: 0, width: rightW, height: rowH),
            CGRect(x: 0, y: rowH + gap, width: colW, height: bottomH),
            CGRect(x: colW + gap, y: rowH + gap, width: rightW, height: bottomH)
        ]
    }

    private func splitResizeHandle(usableWidth: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .fill(Color(palette.canvasBackground))
                .frame(width: 6)

            Rectangle()
                .fill(
                    (isResizingSplit || isHoveringSplitDivider)
                        ? Color(palette.focusOutline)
                        : Color(palette.divider)
                )
                .frame(width: (isResizingSplit || isHoveringSplitDivider) ? 2 : 1)
        }
        .frame(width: 6)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHoveringSplitDivider = hovering
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else if !isResizingSplit {
                NSCursor.pop()
            }
        }
        .onTapGesture(count: 2) {
            model.resetSplitRatio()
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartRatio == nil {
                        dragStartRatio = model.activeWorkspace.splitRatio
                        isResizingSplit = true
                    }
                    let startRatio = dragStartRatio ?? 0.5
                    let deltaRatio = Double(value.translation.width / max(1, usableWidth))
                    model.setSplitRatio(startRatio + deltaRatio, persist: false)
                }
                .onEnded { _ in
                    model.setSplitRatio(model.activeWorkspace.splitRatio, persist: true)
                    dragStartRatio = nil
                    isResizingSplit = false
                    if !isHoveringSplitDivider {
                        NSCursor.pop()
                    }
                }
        )
        .help("Drag to resize split panes (double-click to reset)")
    }

    private func paneView(for site: SiteTab, showFocusOutline: Bool) -> some View {
        let isFocused = model.activeSite?.id == site.id
        let load = model.loadingState(for: site.id)
        return WebViewContainer(webView: model.webViewPool.webView(for: site))
            .overlay(alignment: .bottom) {
                GeometryReader { geo in
                    let clamped = max(0.06, min(1.0, load.progress))
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color(palette.divider).opacity(0.45))
                        Rectangle()
                            .fill(Color(palette.focusOutline))
                            .frame(width: geo.size.width * clamped)
                            .animation(.easeOut(duration: 0.18), value: clamped)
                    }
                }
                .frame(height: 4)
                .opacity(load.isLoading ? 1 : 0)
                .animation(.easeOut(duration: 0.22), value: load.isLoading)
                .allowsHitTesting(false)
            }
            .overlay {
                if showFocusOutline && isFocused {
                    Rectangle()
                        .stroke(Color(palette.focusOutline), lineWidth: 2.5)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !isFocused {
                    model.selectSite(id: site.id)
                }
            }
    }

    // MARK: - Edge Navigation Buttons (< and >)

    private var edgeNavigationButtons: some View {
        HStack {
            if model.previousLabel != nil {
                Button {
                    model.pagePrevious()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }
                .buttonStyle(.plain)
                .padding(.leading, 12)
                .help("Previous: \(model.previousLabel ?? "")")
            }

            Spacer()

            if model.nextLabel != nil {
                Button {
                    model.pageNext()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .help("Next: \(model.nextLabel ?? "")")
            }
        }
        .allowsHitTesting(true)
    }
}

private struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WebViewHostView {
        let container = WebViewHostView(frame: .zero)
        container.host(webView)
        return container
    }

    func updateNSView(_ nsView: WebViewHostView, context: Context) {
        nsView.host(webView)
    }

    static func dismantleNSView(_ nsView: WebViewHostView, coordinator: ()) {
        nsView.releaseHostedWebViewIfOwned()
    }
}

private final class WebViewHostView: NSView {
    private weak var hostedWebView: WKWebView?

    func host(_ webView: WKWebView) {
        hostedWebView = webView
        ensureAttached()
    }

    func releaseHostedWebViewIfOwned() {
        if let webView = hostedWebView, webView.superview === self {
            webView.removeFromSuperview()
        }
        hostedWebView = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            ensureAttached()
        }
    }

    override func layout() {
        super.layout()
        ensureAttached()
        hostedWebView?.frame = bounds
    }

    private func ensureAttached() {
        guard let webView = hostedWebView else { return }
        if webView.superview !== self {
            webView.removeFromSuperview()
            webView.translatesAutoresizingMaskIntoConstraints = true
            webView.autoresizingMask = [.width, .height]
            webView.frame = bounds
            addSubview(webView)
        } else if webView.frame != bounds {
            webView.frame = bounds
        }
    }
}
