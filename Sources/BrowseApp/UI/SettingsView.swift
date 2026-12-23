import AppKit
import SwiftUI
import UniformTypeIdentifiers
import BrowseCore

struct SettingsView: View {
    @Bindable var model: BrowserAppModel
    @State private var extensionQuery: String = ""

    private var palette: ThemePalette { model.activePalette }

    var body: some View {
        ZStack {
            Color(palette.canvasBackground)

            VStack(alignment: .leading, spacing: 26) {
                headerBar

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        switch model.settingsTab {
                        case .appearance:
                            appearanceSection
                        case .extensions:
                            extensionsSection
                        }
                    }
                    .padding(.bottom, 32)
                }
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 36)
            .padding(.top, 30)

            if let review = model.extensionManager.pendingReview {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        model.extensionManager.cancelReview()
                    }
                ExtensionPermissionReviewSheet(model: model, review: review)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 16) {
            Text("Settings")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color(palette.primaryText))

            HStack(spacing: 6) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    let isSelected = model.settingsTab == tab
                    Button {
                        model.settingsTab = tab
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(isSelected ? Color(palette.primaryText) : Color(palette.secondaryText))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? Color(palette.surfaceActive) : .clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(tab.rawValue) settings")
                }
            }

            Spacer()

            Button {
                model.isSettingsPresented = false
            } label: {
                Text("Done")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.88))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.white)
                    )
            }
            .buttonStyle(.plain)
            .help("Close Settings")
        }
    }

    // MARK: - Appearance Tab

    private var appearanceSection: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)

        return VStack(alignment: .leading, spacing: 14) {
            Text("Theme")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(palette.primaryText))

            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(BrowserTheme.allCases, id: \.self) { theme in
                    themeCard(theme)
                }
            }
        }
    }

    private func themeCard(_ theme: BrowserTheme) -> some View {
        let isSelected = model.state.theme == theme
        let previewPalette = theme.palette(forWorkspaceTintHex: model.activeWorkspace.tintHex)

        return Button {
            model.setTheme(theme)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                // Miniature browser window preview matching ui/Settings, Appearance.png
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(previewPalette.sidebarBackground))

                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            // Mini sidebar
                            VStack(alignment: .leading, spacing: 5) {
                                Capsule()
                                    .fill(Color(previewPalette.primaryText))
                                    .frame(width: 28, height: 3.5)
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color(previewPalette.surfaceActive))
                                    .frame(height: 9)
                                Capsule()
                                    .fill(Color(previewPalette.mutedText))
                                    .frame(width: 32, height: 2.5)
                                Capsule()
                                    .fill(Color(previewPalette.mutedText))
                                    .frame(width: 22, height: 2.5)
                                Spacer()
                            }
                            .padding(8)
                            .frame(width: 56)
                            .background(Color(previewPalette.sidebarBackground))

                            // Mini viewport
                            ZStack {
                                Color(hex: "#A8C6CC")
                                Circle()
                                    .fill(Color(hex: "#B5C28E"))
                                    .frame(width: 52, height: 52)
                                    .overlay(
                                        Circle()
                                            .stroke(Color(hex: "#EAE2C6"), lineWidth: 5)
                                    )
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }

                        // Mini status bar
                        HStack {
                            Spacer()
                            Capsule()
                                .fill(Color(previewPalette.focusOutline))
                                .frame(width: 44, height: 3)
                            Spacer()
                        }
                        .frame(height: 11)
                        .background(Color(previewPalette.statusBarBackground))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .frame(height: 114)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(theme.title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color(palette.primaryText))
                        Text(theme.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color(palette.secondaryText))
                            .lineLimit(1)
                    }
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(palette.primaryText))
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color(palette.surfaceHighlight) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? Color(palette.secondaryText).opacity(0.45) : .clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Extensions Tab

    private var extensionsSection: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Add from the Chrome Web Store")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(palette.primaryText))

                HStack(spacing: 10) {
                    TextField("Search, or paste an extension link", text: $extensionQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color(palette.primaryText))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(palette.surfaceHighlight))
                        )
                        .onSubmit {
                            Task {
                                await model.extensionManager.searchStore(query: extensionQuery)
                            }
                        }
                        .onChange(of: extensionQuery) { _, newValue in
                            Task {
                                await model.extensionManager.searchStore(query: newValue)
                            }
                        }

                    Button {
                        model.openChromeWebStoreInTab()
                    } label: {
                        Text("Browse the store")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(palette.primaryText))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(palette.surfaceActive))
                            )
                    }
                    .buttonStyle(.plain)
                }

                if let errorMessage = model.extensionManager.statusErrorMessage {
                    Text(errorMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(hex: "#F28B82"))
                }

                if model.extensionManager.isDownloadingExtension {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Fetching extension package and checking permissions…")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(palette.secondaryText))
                    }
                    .padding(.vertical, 4)
                }

                VStack(spacing: 10) {
                    ForEach(model.extensionManager.storeResults) { listing in
                        let isAlreadyInstalled = model.extensionManager.installedExtensions.contains(where: { $0.id == listing.id })
                        HStack(spacing: 12) {
                            Text(listing.initialLetter)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color.black.opacity(0.84))
                                .frame(width: 34, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color(hex: listing.badgeColorHex))
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(listing.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color(palette.primaryText))
                                Text(listing.summary)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color(palette.secondaryText))
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                Task {
                                    await model.extensionManager.stageExtensionForReview(id: listing.id)
                                }
                            } label: {
                                Text(isAlreadyInstalled ? "Added" : "Add")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color(palette.primaryText))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(Color(palette.surfaceActive))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(isAlreadyInstalled || model.extensionManager.isDownloadingExtension)
                            .opacity(isAlreadyInstalled ? 0.55 : 1.0)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(.top, 4)

                HStack {
                    Button {
                        pickLocalExtension()
                    } label: {
                        Label("Install local .crx / .zip / unpacked folder…", systemImage: "folder")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(palette.secondaryText))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Installed")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(palette.primaryText))

                // Built-in default Ad & Tracker blocker matching "Quiet Ads" in ui/Settings, Extensions.png
                HStack(spacing: 12) {
                    Text("Q")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.84))
                        .frame(width: 34, height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: "#84B596"))
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quiet Ads")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color(palette.primaryText))
                        Text("Blocks ads and trackers by default")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(palette.secondaryText))
                    }

                    Spacer()

                    Text("Built-in")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color(palette.mutedText))
                        .padding(.trailing, 4)

                    Toggle("", isOn: Binding(
                        get: { model.state.isAdBlockEnabled },
                        set: { model.setAdBlockEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
                .padding(.vertical, 4)

                // User-installed Chrome Web Store extensions
                ForEach(model.extensionManager.installedExtensions) { ext in
                    HStack(spacing: 12) {
                        Text(ext.initialLetter)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.black.opacity(0.84))
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(hex: ext.badgeColorHex))
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(ext.name)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color(palette.primaryText))
                            Text(ext.description)
                                .font(.system(size: 12))
                                .foregroundStyle(Color(palette.secondaryText))
                                .lineLimit(1)
                        }

                        Spacer()

                        Button {
                            model.extensionManager.remove(id: ext.id)
                        } label: {
                            Text("Remove")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color(palette.secondaryText))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)

                        Toggle("", isOn: Binding(
                            get: { ext.isEnabled },
                            set: { newVal in
                                Task {
                                    await model.extensionManager.setEnabled(id: ext.id, enabled: newVal)
                                }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func pickLocalExtension() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.zip, .folder, UTType(filenameExtension: "crx") ?? .data]
        panel.prompt = "Inspect Extension"
        if panel.runModal() == .OK, let url = panel.url {
            model.extensionManager.stageLocalPackage(at: url)
        }
    }
}

private struct ExtensionPermissionReviewSheet: View {
    @Bindable var model: BrowserAppModel
    let review: StagedExtensionReview

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(review.manifest.name.prefix(1).uppercased())
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.85))
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(hex: review.badgeColorHex))
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Add \"\(review.manifest.name)\"?")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.9))
                    Text("Version \(review.manifest.version) · Manifest V\(review.manifest.manifestVersion)")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.black.opacity(0.55))
                }
            }

            if !review.manifest.description.isEmpty {
                Text(review.manifest.description)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.black.opacity(0.7))
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("This extension can:")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.black.opacity(0.85))

                let permissions = review.manifest.humanReadablePermissions
                if permissions.isEmpty {
                    Text("No special site or browser permissions requested.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.black.opacity(0.6))
                } else {
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(permissions) { perm in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: perm.isHighAccess ? "exclamationmark.shield" : "checkmark.shield")
                                        .font(.system(size: 12))
                                        .foregroundStyle(perm.isHighAccess ? Color(hex: "#B55A1D") : Color(hex: "#2D6A4F"))
                                        .padding(.top, 1)
                                    Text(perm.summary)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(Color.black.opacity(0.8))
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }
            }

            HStack(spacing: 10) {
                Spacer()

                Button {
                    model.extensionManager.cancelReview()
                } label: {
                    Text("Cancel")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.black.opacity(0.75))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        await model.extensionManager.confirmInstall(review)
                    }
                } label: {
                    Text("Add extension")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: "#0D1E22"))
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 400)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.32), radius: 24, y: 10)
        )
    }
}
