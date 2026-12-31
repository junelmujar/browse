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
                        case .shortcuts:
                            shortcutsSection
                        case .about:
                            aboutSection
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

        return VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Theme")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(palette.primaryText))

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(BrowserTheme.allCases, id: \.self) { theme in
                        themeCard(theme)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Sidebar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(palette.primaryText))

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show site favicons")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color(palette.primaryText))
                        Text("Display website icons instead of colored badges in the sidebar")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(palette.secondaryText))
                    }

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { model.state.showFavicons },
                        set: { model.setShowFavicons($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .help("Toggle website favicons in the sidebar")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(palette.surfaceHighlight))
                )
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
                    let hasConfig = model.extensionManager.hasConfigurationPage(for: ext)
                    HStack(spacing: 12) {
                        extensionIconBadge(
                            image: model.extensionManager.iconImage(for: ext),
                            initialLetter: ext.initialLetter,
                            badgeColorHex: ext.badgeColorHex,
                            size: 34
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(ext.name)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color(palette.primaryText))
                                Text("v\(ext.version)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color(palette.mutedText))
                            }
                            Text(ext.description)
                                .font(.system(size: 12))
                                .foregroundStyle(Color(palette.secondaryText))
                                .lineLimit(1)
                        }

                        Spacer()

                        if hasConfig {
                            Button {
                                model.openExtensionConfiguration(for: ext)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "gearshape")
                                        .font(.system(size: 11, weight: .medium))
                                    Text("Configure")
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundStyle(Color(palette.primaryText))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(Color(palette.surfaceActive))
                                )
                            }
                            .buttonStyle(.plain)
                            .help("Open \(ext.name) configuration")
                        }

                        Button {
                            model.removeExtension(id: ext.id)
                        } label: {
                            Text("Remove")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color(palette.secondaryText))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)
                        .help("Remove \(ext.name)")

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
                        .help(ext.isEnabled ? "Disable \(ext.name)" : "Enable \(ext.name)")
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    // MARK: - Shortcuts Tab

    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 22) {
            shortcutGroup("Navigation", items: [
                ("Open a site", ["⌘", "T"]),
                ("Edit active address", ["⌘", "L"]),
                ("Close active site / dismiss overlay", ["⌘", "W"]),
                ("Reload active site", ["⌘", "R"]),
                ("Toggle Text-Only Newspaper Mode", ["⌘", "⇧", "R"]),
                ("Back", ["⌘", "["]),
                ("Forward", ["⌘", "]"])
            ])

            shortcutGroup("Layouts & View", items: [
                ("Focus mode", ["⌘", "1"]),
                ("Split mode", ["⌘", "2"]),
                ("Grid mode", ["⌘", "3"]),
                ("Increase font size (Zoom in)", ["⌘", "+"]),
                ("Decrease font size (Zoom out)", ["⌘", "-"]),
                ("Reset font size (Actual size)", ["⌘", "0"]),
                ("Toggle sidebar", ["⌘", "\\"]),
                ("Toggle full screen", ["⌘", "F"]),
                ("Open Settings", ["⌘", ","])
            ])

            shortcutGroup("Sites & Overlays", items: [
                ("Move active site up", ["⌥", "↑"]),
                ("Move active site down", ["⌥", "↓"]),
                ("Dismiss active overlay", ["Esc"])
            ])
        }
    }

    private func shortcutGroup(_ title: String, items: [(String, [String])]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(palette.primaryText))

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    HStack {
                        Text(item.0)
                            .font(.system(size: 13))
                            .foregroundStyle(Color(palette.primaryText))
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(Array(item.1.enumerated()), id: \.offset) { _, key in
                                Text(key)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color(palette.primaryText))
                                    .frame(minWidth: 22, minHeight: 22)
                                    .padding(.horizontal, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(Color(palette.surfaceActive))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .stroke(Color.white.opacity(0.1), lineWidth: 1)
                                    )
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)

                    if idx < items.count - 1 {
                        Rectangle()
                            .fill(Color(palette.divider))
                            .frame(height: 1)
                            .padding(.leading, 14)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(palette.surfaceHighlight))
            )
        }
    }

    // MARK: - About Tab

    private struct OpenSourceCredit: Identifiable {
        let id: String
        let name: String
        let license: String
        let summary: String
        let urlString: String
    }

    private var appVersionLabel: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    private var openSourceCredits: [OpenSourceCredit] {
        [
            OpenSourceCredit(
                id: "webkit",
                name: "WebKit & JavaScriptCore",
                license: "LGPL-2.1 / BSD-2-Clause",
                summary: "Open-source browser rendering engine, content rule lists, JavaScript runtime, and WKWebExtension support.",
                urlString: "https://webkit.org"
            ),
            OpenSourceCredit(
                id: "swift",
                name: "Swift & Swift Package Manager",
                license: "Apache-2.0",
                summary: "Open-source programming language, Swift 6 concurrency runtime, and package build tooling.",
                urlString: "https://swift.org"
            ),
            OpenSourceCredit(
                id: "swift-testing",
                name: "Swift Testing",
                license: "Apache-2.0",
                summary: "Open-source Swift testing framework used to validate BrowseCore and WebKit integration suites.",
                urlString: "https://github.com/swiftlang/swift-testing"
            ),
            OpenSourceCredit(
                id: "chromium-extensions",
                name: "Chromium CRX & WebExtensions Spec",
                license: "BSD-3-Clause",
                summary: "CRX2/CRX3 extension archive format and Manifest V2/V3 specification supported by Browse's pure-Swift unpacker.",
                urlString: "https://www.chromium.org"
            )
        ]
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 16) {
                Group {
                    if let appIcon = NSApplication.shared.applicationIconImage {
                        Image(nsImage: appIcon)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 64, height: 64)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(palette.surfaceActive))
                                .frame(width: 56, height: 56)
                            Image(systemName: "safari")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(Color(palette.focusOutline))
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Browse")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color(palette.primaryText))
                        Text(appVersionLabel)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(palette.mutedText))
                    }
                    Text("A minimalist, workspace-first macOS browser with Focus, Split, and Grid layouts, built-in ad blocking, Newspaper Mode, and Web Extensions.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color(palette.secondaryText))
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        aboutMetaPill("Swift 6")
                        aboutMetaPill("macOS 15+")
                        aboutMetaPill("0 Third-Party Packages")
                    }
                    .padding(.top, 4)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(palette.surfaceHighlight))
            )

            VStack(alignment: .leading, spacing: 10) {
                Text("Open Source Libraries & Technologies")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(palette.primaryText))

                Text("Browse has no third-party external package dependencies and builds directly on these open-source projects and standards:")
                    .font(.system(size: 12))
                    .foregroundStyle(Color(palette.secondaryText))

                VStack(spacing: 0) {
                    ForEach(Array(openSourceCredits.enumerated()), id: \.element.id) { idx, credit in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(credit.name)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(Color(palette.primaryText))
                                    Text(credit.license)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(Color(palette.secondaryText))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                .fill(Color(palette.surfaceActive))
                                        )
                                }
                                Text(credit.summary)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color(palette.secondaryText))
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            Spacer(minLength: 8)

                            if let url = URL(string: credit.urlString) {
                                Button {
                                    model.openURL(url, title: credit.name)
                                } label: {
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color(palette.secondaryText))
                                        .frame(width: 26, height: 26)
                                        .background(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(Color(palette.surfaceActive))
                                        )
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Open \(credit.urlString)")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)

                        if idx < openSourceCredits.count - 1 {
                            Rectangle()
                                .fill(Color(palette.divider))
                                .frame(height: 1)
                                .padding(.leading, 14)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(palette.surfaceHighlight))
                )
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Apple System Frameworks")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(palette.primaryText))

                HStack(spacing: 8) {
                    ForEach(["SwiftUI", "AppKit", "WebKit", "Network", "UniformTypeIdentifiers"], id: \.self) { fw in
                        Text(fw)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color(palette.primaryText))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(palette.surfaceHighlight))
                            )
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func aboutMetaPill(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Color(palette.secondaryText))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(palette.surfaceActive))
            )
    }

    @ViewBuilder
    private func extensionIconBadge(image: NSImage?, initialLetter: String, badgeColorHex: String, size: CGFloat) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size - 6, height: size - 6)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.1))
                )
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            Text(initialLetter)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.black.opacity(0.84))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(hex: badgeColorHex))
                )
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
                if let icon = model.extensionManager.iconImage(for: review) {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 30, height: 30)
                        .frame(width: 36, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.06))
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Text(review.manifest.name.prefix(1).uppercased())
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.85))
                        .frame(width: 36, height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(hex: review.badgeColorHex))
                        )
                }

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
