import SwiftUI
import BrowseCore

struct StatusBarView: View {
    @Bindable var model: BrowserAppModel

    private var palette: ThemePalette { model.activePalette }

    var body: some View {
        HStack(spacing: 12) {
            // Left: Previous site names
            HStack(spacing: 5) {
                if let prev = model.previousLabel {
                    Button {
                        model.pagePrevious()
                    } label: {
                        HStack(spacing: 5) {
                            Text("Previous")
                                .foregroundStyle(Color(palette.mutedText))
                            Text(prev)
                                .foregroundStyle(Color(palette.primaryText))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 6)
                        .frame(height: 28)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Previous: \(prev)")
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Center: Back/Forward, + button, address pill, layout mode segmented controls
            HStack(spacing: 8) {
                historyNavButtons

                Button {
                    model.isEditAddressPresented = false
                    model.isOpenSitePresented.toggle()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(model.isOpenSitePresented ? Color.black : Color(palette.primaryText))
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(model.isOpenSitePresented ? Color.white : .clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open a site (⌘T)")

                if let activeSite = model.activeSite {
                    addressPill(for: activeSite)
                }

                layoutModeControls

                if !model.networkMonitor.isConnected {
                    offlineIndicator
                }
            }

            // Right: Next site names
            HStack(spacing: 5) {
                Spacer(minLength: 0)
                if let next = model.nextLabel {
                    Button {
                        model.pageNext()
                    } label: {
                        HStack(spacing: 5) {
                            Text("Next")
                                .foregroundStyle(Color(palette.mutedText))
                            Text(next)
                                .foregroundStyle(Color(palette.primaryText))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 6)
                        .frame(height: 28)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Next: \(next)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Color(palette.statusBarBackground))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color(palette.divider))
                .frame(height: 1)
        }
    }

    private func addressPill(for site: SiteTab) -> some View {
        HStack(spacing: 2) {
            Button {
                model.reloadActiveSite()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(palette.secondaryText))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Refresh (⌘R)")

            Button {
                model.isOpenSitePresented = false
                model.isEditAddressPresented.toggle()
            } label: {
                HStack(spacing: 6) {
                    SiteFaviconView(site: site, size: 13) {
                        EmptyView()
                    }
                    Text(site.displayHost)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(palette.primaryText))
                        .lineLimit(1)
                }
                .padding(.horizontal, 6)
                .frame(minWidth: 110, maxWidth: 200, minHeight: 26, maxHeight: 26, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Click to edit address (⌘L)")

            Button {
                model.toggleActiveSiteTextOnlyMode()
            } label: {
                Image(systemName: site.isTextOnlyMode ? "newspaper.fill" : "newspaper")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(site.isTextOnlyMode ? Color(palette.focusOutline) : Color(palette.secondaryText))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(site.isTextOnlyMode ? "Exit text-only newspaper mode (⌘⇧R)" : "Text-only newspaper mode (⌘⇧R)")

            Button {
                model.closeSite(id: site.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(palette.secondaryText))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close site (⌘W)")
        }
        .padding(.horizontal, 4)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(palette.addressPillBackground))
        )
    }

    private var historyNavButtons: some View {
        let activeID = model.activeSite?.id
        let canBack = activeID.map { model.canGoBack(siteID: $0) } ?? false
        let canForward = activeID.map { model.canGoForward(siteID: $0) } ?? false

        return HStack(spacing: 2) {
            Button {
                model.goBackActiveSite()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(canBack ? Color(palette.primaryText) : Color(palette.mutedText).opacity(0.45))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canBack)
            .help("Back (⌘[)")

            Button {
                model.goForwardActiveSite()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(canForward ? Color(palette.primaryText) : Color(palette.mutedText).opacity(0.45))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canForward)
            .help("Forward (⌘])")
        }
    }

    private var layoutModeControls: some View {
        HStack(spacing: 2) {
            ForEach(LayoutMode.allCases, id: \.self) { mode in
                let isSelected = model.activeWorkspace.layoutMode == mode
                let shortcutKey = mode == .focus ? "1" : (mode == .split ? "2" : "3")
                Button {
                    model.setLayoutMode(mode)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.symbolName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isSelected ? Color(palette.focusOutline) : Color(palette.secondaryText))
                        Text(mode.label)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(isSelected ? Color(palette.primaryText) : Color(palette.secondaryText))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? Color(palette.surfaceActive) : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(mode.label) mode (⌘\(shortcutKey))")
            }
        }
    }

    private var offlineIndicator: some View {
        HStack(spacing: 5) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 10.5, weight: .semibold))
            Text("Offline")
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(Color(hex: "#F2B880"))
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(hex: "#F2B880").opacity(0.14))
        )
        .help("No internet connection — sites will reload automatically when back online")
    }
}
