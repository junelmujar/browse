import Foundation
import Testing
@testable import BrowseCore

@Suite("Chrome Web Store, CRX & Manifest Tests")
struct ChromeExtensionTests {
    @Test("Extracts 32-character extension ID from Chrome Web Store URLs and bare IDs")
    func extractsExtensionIDs() {
        let id = "eimadpbcbfnmbkopoojfekhnkhdbieeh"
        #expect(ChromeWebStore.extractExtensionID(from: id) == id)

        var newStoreComps = URLComponents()
        newStoreComps.scheme = "https"
        newStoreComps.host = ChromeWebStore.storeHost
        newStoreComps.path = "/detail/dark-reader/\(id)"
        #expect(ChromeWebStore.extractExtensionID(from: newStoreComps.string ?? "") == id)

        var legacyComps = URLComponents()
        legacyComps.scheme = "https"
        legacyComps.host = ChromeWebStore.legacyStoreHost
        legacyComps.path = "/webstore/detail/dark-reader/\(id)"
        legacyComps.queryItems = [URLQueryItem(name: "hl", value: "en")]
        #expect(ChromeWebStore.extractExtensionID(from: legacyComps.string ?? "") == id)

        var otherHostComps = URLComponents()
        otherHostComps.scheme = "https"
        otherHostComps.host = "example.com"
        otherHostComps.path = "/detail/\(id)"
        #expect(ChromeWebStore.extractExtensionID(from: otherHostComps.string ?? "") == nil)
        #expect(ChromeWebStore.extractExtensionID(from: "not-a-valid-id") == nil)
    }

    @Test("Builds valid Chrome Web Store CRX download URL")
    func buildsCRXDownloadURL() {
        let id = "eimadpbcbfnmbkopoojfekhnkhdbieeh"
        let url = ChromeWebStore.crxDownloadURL(for: id)
        #expect(url != nil)
        #expect(url?.host == ChromeWebStore.crxUpdateHost)
        #expect(url?.path == "/service/update2/crx")
        #expect(url?.absoluteString.contains(id) == true)
    }

    @Test("Parses extension listings from Chrome Web Store HTML")
    func parsesStoreSearchHTML() {
        let sampleHTML = """
        <a href="./detail/dark-reader/eimadpbcbfnmbkopoojfekhnkhdbieeh">Dark Reader</a>
        <a href="./detail/vimium/dbepggeogbaibhgnhhndojpepiihcmeb">Vimium</a>
        <a href="./detail/dark-reader/eimadpbcbfnmbkopoojfekhnkhdbieeh">Duplicate</a>
        """
        let results = ChromeWebStore.parseSearchHTML(sampleHTML, limit: 10)
        #expect(results.count == 2)
        #expect(results[0].id == "eimadpbcbfnmbkopoojfekhnkhdbieeh")
        #expect(results[0].name == "Dark Reader")
        #expect(results[1].id == "dbepggeogbaibhgnhhndojpepiihcmeb")
        #expect(results[1].name == "Vimium")
    }

    @Test("Unpacks real CRX2 and CRX3 archives and parses localized manifest.json")
    func unpacksCRX2AndCRX3AndParsesManifest() throws {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("browse-crx-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: workDir) }

        let srcDir = workDir.appendingPathComponent("src", isDirectory: true)
        let localeDir = srcDir.appendingPathComponent("_locales/en", isDirectory: true)
        try fm.createDirectory(at: localeDir, withIntermediateDirectories: true)

        let hostPerm = ["https", "://*.example.com/*"].joined()
        let manifestJSON = """
        {
          "manifest_version": 3,
          "name": "__MSG_extName__",
          "description": "__MSG_extDesc__",
          "version": "1.2.3",
          "default_locale": "en",
          "permissions": ["tabs", "storage", "activeTab"],
          "host_permissions": ["\(hostPerm)"],
          "icons": { "48": "icon48.png", "128": "icon128.png" }
        }
        """
        let messagesJSON = """
        {
          "extName": { "message": "Night Reader" },
          "extDesc": { "message": "Darkens bright pages" }
        }
        """
        try manifestJSON.write(to: srcDir.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        try messagesJSON.write(to: localeDir.appendingPathComponent("messages.json"), atomically: true, encoding: .utf8)

        let zipURL = workDir.appendingPathComponent("ext.zip")
        let zipProcess = Process()
        zipProcess.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        zipProcess.arguments = ["-c", "-k", srcDir.path, zipURL.path]
        try zipProcess.run()
        zipProcess.waitUntilExit()
        #expect(zipProcess.terminationStatus == 0)
        let zipData = try Data(contentsOf: zipURL)

        var crx3 = Data([0x43, 0x72, 0x32, 0x34])
        crx3.append(contentsOf: [3, 0, 0, 0])
        crx3.append(contentsOf: [8, 0, 0, 0])
        crx3.append(Data(repeating: 0xAA, count: 8))
        crx3.append(zipData)

        let outCRX3 = workDir.appendingPathComponent("out-crx3", isDirectory: true)
        try CRXUnpacker.unpack(crxOrZipData: crx3, to: outCRX3)

        let parsed = try ExtensionManifestParser.parse(in: outCRX3)
        #expect(parsed.name == "Night Reader")
        #expect(parsed.description == "Darkens bright pages")
        #expect(parsed.version == "1.2.3")
        #expect(parsed.manifestVersion == 3)
        #expect(parsed.iconRelativePath == "icon128.png")
        #expect(parsed.permissions == ["tabs", "storage", "activeTab"])
        #expect(parsed.hostPermissions == [hostPerm])
        #expect(parsed.humanReadablePermissions.count == 4)
        #expect(parsed.humanReadablePermissions.contains(where: { $0.rawPermission == "tabs" && $0.isHighAccess }))

        var crx2 = Data([0x43, 0x72, 0x32, 0x34])
        crx2.append(contentsOf: [2, 0, 0, 0])
        crx2.append(contentsOf: [4, 0, 0, 0])
        crx2.append(contentsOf: [6, 0, 0, 0])
        crx2.append(Data(repeating: 0x11, count: 4))
        crx2.append(Data(repeating: 0x22, count: 6))
        crx2.append(zipData)

        let outCRX2 = workDir.appendingPathComponent("out-crx2", isDirectory: true)
        try CRXUnpacker.unpack(crxOrZipData: crx2, to: outCRX2)
        let parsed2 = try ExtensionManifestParser.parse(in: outCRX2)
        #expect(parsed2.name == "Night Reader")
    }

    @Test("Rejects malformed CRX headers and unsafe zip-slip paths")
    func rejectsMalformedCRXAndZipSlip() {
        #expect(throws: CRXUnpackError.invalidMagic) {
            _ = try CRXUnpacker.extractZipData(from: Data("NOT_A_CRX_FILE_AT_ALL".utf8))
        }

        var badVersion = Data([0x43, 0x72, 0x32, 0x34])
        badVersion.append(contentsOf: [99, 0, 0, 0])
        badVersion.append(contentsOf: [0, 0, 0, 0])
        #expect(throws: CRXUnpackError.unsupportedVersion(99)) {
            _ = try CRXUnpacker.extractZipData(from: badVersion)
        }

        #expect(throws: CRXUnpackError.unsafeZipPath("../../etc/passwd")) {
            try CRXUnpacker.validateEntryPath("../../etc/passwd")
        }

        #expect(throws: CRXUnpackError.unsafeZipPath("/abs/path.js")) {
            try CRXUnpacker.validateEntryPath("/abs/path.js")
        }
    }

    @Test("Parses options_page, options_ui.page, default_popup, and single-string default_icon")
    func parsesConfigurationPagesAndSingleStringIcon() throws {
        let fm = FileManager.default
        let workDir = fm.temporaryDirectory.appendingPathComponent("browse-ext-cfg-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: workDir) }

        let dir1 = workDir.appendingPathComponent("ext1", isDirectory: true)
        try fm.createDirectory(at: dir1, withIntermediateDirectories: true)
        let manifest1 = """
        {
          "manifest_version": 3,
          "name": "Options UI Ext",
          "version": "1.0.0",
          "options_ui": { "page": "/ui/options.html", "open_in_tab": true },
          "action": { "default_popup": "ui/popup.html", "default_icon": "/icons/logo.png" }
        }
        """
        try manifest1.write(to: dir1.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        let parsed1 = try ExtensionManifestParser.parse(in: dir1)
        #expect(parsed1.optionsRelativePath == "ui/options.html")
        #expect(parsed1.popupRelativePath == "ui/popup.html")
        #expect(parsed1.configurationRelativePath == "ui/options.html")
        #expect(parsed1.iconRelativePath == "icons/logo.png")

        let dir2 = workDir.appendingPathComponent("ext2", isDirectory: true)
        try fm.createDirectory(at: dir2, withIntermediateDirectories: true)
        let manifest2 = """
        {
          "manifest_version": 2,
          "name": "Popup Only Ext",
          "version": "2.0.0",
          "browser_action": { "default_popup": "popup.html" }
        }
        """
        try manifest2.write(to: dir2.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
        let parsed2 = try ExtensionManifestParser.parse(in: dir2)
        #expect(parsed2.optionsRelativePath == nil)
        #expect(parsed2.popupRelativePath == "popup.html")
        #expect(parsed2.configurationRelativePath == "popup.html")
    }
}
