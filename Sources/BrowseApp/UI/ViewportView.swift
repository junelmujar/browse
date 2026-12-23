import SwiftUI
import WebKit
import BrowseCore

struct ViewportView: View {
    @Bindable var model: BrowserAppModel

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
        }
    }

    // MARK: - Focus / Split / Grid Layout

    @ViewBuilder
    private var siteLayoutGrid: some View {
        switch layoutMode {
        case .focus:
            if let site = visible.first {
                paneView(for: site, showFocusOutline: false)
            }

        case .split:
            HStack(spacing: 2) {
                ForEach(visible) { site in
                    paneView(for: site, showFocusOutline: visible.count > 1)
                }
            }

        case .grid:
            let topRow = Array(visible.prefix(2))
            let bottomRow = visible.count > 2 ? Array(visible.dropFirst(2)) : []
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(topRow) { site in
                        paneView(for: site, showFocusOutline: visible.count > 1)
                    }
                }
                if !bottomRow.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(bottomRow) { site in
                            paneView(for: site, showFocusOutline: visible.count > 1)
                        }
                    }
                }
            }
        }
    }

    private func paneView(for site: SiteTab, showFocusOutline: Bool) -> some View {
        let isFocused = model.activeSite?.id == site.id
        return WebViewContainer(webView: model.webViewPool.webView(for: site))
            .id(site.id)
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

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        attach(webView, to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if webView.superview !== nsView {
            attach(webView, to: nsView)
        }
    }

    private func attach(_ webView: WKWebView, to container: NSView) {
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }
}
