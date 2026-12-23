import AppKit
import Foundation
import WebKit
import BrowseCore

struct StagedExtensionReview: Identifiable, Sendable {
    let id: String
    let manifest: ParsedExtensionManifest
    let stagingDirectory: URL
    let badgeColorHex: String
}

@MainActor
@Observable
final class ExtensionRuntimeManager: NSObject {
    private(set) var installedExtensions: [InstalledExtensionRecord] = []
    private(set) var storeResults: [ChromeStoreListing] = ChromeWebStore.featuredExtensions
    private(set) var isSearchingStore: Bool = false
    private(set) var isDownloadingExtension: Bool = false
    private(set) var statusErrorMessage: String?
    var pendingReview: StagedExtensionReview?

    private let persistence: ExtensionRegistryPersistence
    private var loadedContexts: [String: AnyObject] = [:]

    private var _webExtensionController: AnyObject?

    @available(macOS 15.4, *)
    var webExtensionController: WKWebExtensionController? {
        _webExtensionController as? WKWebExtensionController
    }

    init(persistence: ExtensionRegistryPersistence = ExtensionRegistryPersistence()) {
        self.persistence = persistence
        super.init()

        if #available(macOS 15.4, *) {
            let config = WKWebExtensionController.Configuration.default()
            let controller = WKWebExtensionController(configuration: config)
            controller.delegate = self
            self._webExtensionController = controller
        }

        self.installedExtensions = persistence.load()
        Task {
            await loadAllEnabledExtensions()
        }
    }

    func attach(to configuration: WKWebViewConfiguration) {
        if #available(macOS 15.4, *), let controller = webExtensionController {
            configuration.webExtensionController = controller
        }
    }

    func searchStore(query: String) async {
        statusErrorMessage = nil
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            storeResults = ChromeWebStore.featuredExtensions
            return
        }

        // Direct Chrome Web Store URL or 32-character extension ID
        if let directID = ChromeWebStore.extractExtensionID(from: trimmed) {
            if let existingFeatured = ChromeWebStore.featuredExtensions.first(where: { $0.id == directID }) {
                storeResults = [existingFeatured]
            } else {
                storeResults = [
                    ChromeStoreListing(
                        id: directID,
                        name: "Extension \(directID.prefix(8))…",
                        summary: "Click Add to inspect permissions and install from the Chrome Web Store.",
                        storeURLString: trimmed.hasPrefix("http") ? trimmed : nil
                    )
                ]
            }
            return
        }

        // Filter featured immediately while also fetching live results from Chrome Web Store
        let localMatches = ChromeWebStore.featuredExtensions.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) || $0.summary.localizedCaseInsensitiveContains(trimmed)
        }
        storeResults = localMatches

        guard let url = ChromeWebStore.searchURL(for: trimmed) else { return }
        isSearchingStore = true
        defer { isSearchingStore = false }

        do {
            var request = URLRequest(url: url)
            request.setValue(
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.4 Safari/605.1.15",
                forHTTPHeaderField: "User-Agent"
            )
            request.timeoutInterval = 12
            let (data, _) = try await URLSession.shared.data(for: request)
            if let html = String(data: data, encoding: .utf8) {
                let parsed = ChromeWebStore.parseSearchHTML(html, limit: 8)
                var merged = localMatches
                for item in parsed where !merged.contains(where: { $0.id == item.id }) {
                    merged.append(item)
                }
                if !merged.isEmpty {
                    storeResults = merged
                }
            }
        } catch {
            // Keep local featured matches if offline; don't clobber UI
            if localMatches.isEmpty {
                statusErrorMessage = "Could not reach Chrome Web Store. You can paste a direct extension link or install a local CRX/ZIP."
            }
        }
    }

    func stageExtensionForReview(id: String) async {
        statusErrorMessage = nil
        guard let downloadURL = ChromeWebStore.crxDownloadURL(for: id) else {
            statusErrorMessage = "Invalid Chrome Web Store extension ID."
            return
        }

        isDownloadingExtension = true
        defer { isDownloadingExtension = false }

        do {
            var request = URLRequest(url: downloadURL)
            request.setValue(
                "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                forHTTPHeaderField: "User-Agent"
            )
            request.timeoutInterval = 25

            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                statusErrorMessage = "Chrome Web Store returned HTTP \(http.statusCode) for this extension."
                return
            }

            let stagingDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("browse-stage-\(id)-\(UUID().uuidString)", isDirectory: true)
            try CRXUnpacker.unpack(crxOrZipData: data, to: stagingDir)
            let manifest = try ExtensionManifestParser.parse(in: stagingDir)

            pendingReview = StagedExtensionReview(
                id: id,
                manifest: manifest,
                stagingDirectory: stagingDir,
                badgeColorHex: SiteTab.deterministicBadgeHex(for: id)
            )
        } catch {
            statusErrorMessage = error.localizedDescription
        }
    }

    func stageLocalPackage(at fileURL: URL) {
        statusErrorMessage = nil
        let fm = FileManager.default
        let tempID = "local-\(UUID().uuidString.prefix(12).lowercased())"
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("browse-stage-\(tempID)", isDirectory: true)

        do {
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: fileURL.path, isDirectory: &isDirectory) else {
                statusErrorMessage = "Selected extension file was not found."
                return
            }

            if isDirectory.boolValue {
                try fm.copyItem(at: fileURL, to: stagingDir)
            } else {
                let data = try Data(contentsOf: fileURL)
                try CRXUnpacker.unpack(crxOrZipData: data, to: stagingDir)
            }

            let manifest = try ExtensionManifestParser.parse(in: stagingDir)
            pendingReview = StagedExtensionReview(
                id: tempID,
                manifest: manifest,
                stagingDirectory: stagingDir,
                badgeColorHex: SiteTab.deterministicBadgeHex(for: manifest.name)
            )
        } catch {
            try? fm.removeItem(at: stagingDir)
            statusErrorMessage = error.localizedDescription
        }
    }

    func cancelReview() {
        if let review = pendingReview {
            try? FileManager.default.removeItem(at: review.stagingDirectory)
            pendingReview = nil
        }
    }

    func confirmInstall(_ review: StagedExtensionReview) async {
        statusErrorMessage = nil
        let fm = FileManager.default
        let destDir = persistence.directoryForExtension(id: review.id)

        do {
            try fm.createDirectory(at: persistence.extensionsDirectoryURL, withIntermediateDirectories: true)
            if fm.fileExists(atPath: destDir.path) {
                try fm.removeItem(at: destDir)
            }
            try fm.moveItem(at: review.stagingDirectory, to: destDir)

            let record = InstalledExtensionRecord(
                id: review.id,
                name: review.manifest.name,
                description: review.manifest.description.isEmpty ? "Version \(review.manifest.version)" : review.manifest.description,
                version: review.manifest.version,
                directoryPath: destDir.path,
                iconRelativePath: review.manifest.iconRelativePath,
                optionsRelativePath: review.manifest.optionsRelativePath,
                popupRelativePath: review.manifest.popupRelativePath,
                isEnabled: true,
                badgeColorHex: review.badgeColorHex
            )

            installedExtensions.removeAll { $0.id == record.id }
            installedExtensions.append(record)
            iconCache.removeValue(forKey: record.id)
            try persistence.save(installedExtensions)
            pendingReview = nil

            await loadExtensionContext(for: record)
        } catch {
            statusErrorMessage = "Could not install extension: \(error.localizedDescription)"
        }
    }

    func setEnabled(id: String, enabled: Bool) async {
        guard let idx = installedExtensions.firstIndex(where: { $0.id == id }) else { return }
        installedExtensions[idx].isEnabled = enabled
        try? persistence.save(installedExtensions)

        if enabled {
            await loadExtensionContext(for: installedExtensions[idx])
        } else {
            unloadExtensionContext(id: id)
        }
    }

    func remove(id: String) {
        unloadExtensionContext(id: id)
        iconCache.removeValue(forKey: id)
        if let record = installedExtensions.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(atPath: record.directoryPath)
        }
        installedExtensions.removeAll { $0.id == id }
        try? persistence.save(installedExtensions)
    }

    // MARK: - Extension Icons & Configuration Pages

    private var iconCache: [String: NSImage] = [:]

    func iconImage(for record: InstalledExtensionRecord) -> NSImage? {
        if let cached = iconCache[record.id] {
            return cached
        }
        let dirURL = URL(fileURLWithPath: record.directoryPath, isDirectory: true)
        let relativePath = record.iconRelativePath
            ?? (try? ExtensionManifestParser.parse(in: dirURL).iconRelativePath)
        guard let relativePath else { return nil }
        let iconURL = dirURL.appendingPathComponent(relativePath)
        guard let image = NSImage(contentsOf: iconURL) else { return nil }
        iconCache[record.id] = image
        return image
    }

    func iconImage(for review: StagedExtensionReview) -> NSImage? {
        guard let relativePath = review.manifest.iconRelativePath else { return nil }
        let iconURL = review.stagingDirectory.appendingPathComponent(relativePath)
        return NSImage(contentsOf: iconURL)
    }

    func resolvedConfigurationPath(for record: InstalledExtensionRecord) -> String? {
        if let path = record.configurationRelativePath {
            return path
        }
        let dirURL = URL(fileURLWithPath: record.directoryPath, isDirectory: true)
        return try? ExtensionManifestParser.parse(in: dirURL).configurationRelativePath
    }

    func hasConfigurationPage(for record: InstalledExtensionRecord) -> Bool {
        if #available(macOS 15.4, *),
           let context = loadedContexts[record.id] as? WKWebExtensionContext,
           context.optionsPageURL != nil {
            return true
        }
        return resolvedConfigurationPath(for: record) != nil
    }

    func configurationWebViewConfiguration(for record: InstalledExtensionRecord) -> WKWebViewConfiguration? {
        if #available(macOS 15.4, *),
           let context = loadedContexts[record.id] as? WKWebExtensionContext,
           let extConfig = context.webViewConfiguration {
            extConfig.defaultWebpagePreferences.allowsContentJavaScript = true
            return extConfig
        }
        return nil
    }

    func ensureLoaded(for record: InstalledExtensionRecord) async {
        guard record.isEnabled else { return }
        if loadedContexts[record.id] == nil {
            await loadExtensionContext(for: record)
        }
    }

    func configurationURL(for record: InstalledExtensionRecord) -> URL? {
        if #available(macOS 15.4, *),
           let context = loadedContexts[record.id] as? WKWebExtensionContext {
            if let optionsURL = context.optionsPageURL {
                return optionsURL
            }
            if let path = resolvedConfigurationPath(for: record) {
                return context.baseURL.appendingPathComponent(path)
            }
        }
        if let path = resolvedConfigurationPath(for: record) {
            let fileURL = URL(fileURLWithPath: record.directoryPath, isDirectory: true)
                .appendingPathComponent(path)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                return fileURL
            }
        }
        return nil
    }

    // MARK: - WKWebExtension Loading

    private func loadAllEnabledExtensions() async {
        for record in installedExtensions where record.isEnabled {
            await loadExtensionContext(for: record)
        }
    }

    private func loadExtensionContext(for record: InstalledExtensionRecord) async {
        guard #available(macOS 15.4, *), let controller = webExtensionController else { return }
        unloadExtensionContext(id: record.id)

        let dirURL = URL(fileURLWithPath: record.directoryPath, isDirectory: true)
        guard FileManager.default.fileExists(atPath: dirURL.path) else { return }

        do {
            let webExtension = try await WKWebExtension(resourceBaseURL: dirURL)
            let context = WKWebExtensionContext(for: webExtension)
            context.uniqueIdentifier = record.id

            // Grant permissions the user explicitly approved in the review sheet
            for permission in webExtension.requestedPermissions {
                context.setPermissionStatus(.grantedExplicitly, for: permission)
            }
            for pattern in webExtension.requestedPermissionMatchPatterns {
                context.setPermissionStatus(.grantedExplicitly, for: pattern)
            }

            try controller.load(context)
            loadedContexts[record.id] = context
        } catch {
            statusErrorMessage = "Loaded \(record.name) with limited WebKit compatibility: \(error.localizedDescription)"
        }
    }

    private func unloadExtensionContext(id: String) {
        guard #available(macOS 15.4, *),
              let controller = webExtensionController,
              let context = loadedContexts.removeValue(forKey: id) as? WKWebExtensionContext else {
            return
        }
        try? controller.unload(context)
    }
}

@available(macOS 15.4, *)
extension ExtensionRuntimeManager: WKWebExtensionControllerDelegate {
    nonisolated func webExtensionController(
        _ controller: WKWebExtensionController,
        openWindowsFor extensionContext: WKWebExtensionContext
    ) -> [any WKWebExtensionWindow] {
        []
    }

    nonisolated func webExtensionController(
        _ controller: WKWebExtensionController,
        focusedWindowFor extensionContext: WKWebExtensionContext
    ) -> (any WKWebExtensionWindow)? {
        nil
    }
}
