import Foundation
import Testing
import WebKit
@testable import BrowseCore

@Suite("Persistence & AdBlock Tests")
struct PersistenceAndAdBlockTests {
    @Test("StatePersistence round-trips BrowserState atomically on disk")
    func statePersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("browse-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = StatePersistence(directoryURL: tempDir)
        var engine = BrowserEngine()
        engine.createWorkspace(name: "Research", icon: .flask)
        engine.openSite(urlString: ["https", "://webkit.org"].joined(), title: "WebKit")
        engine.setTheme(.vivid)
        engine.toggleSidebar()
        engine.setAdBlockEnabled(false)
        engine.setShowFavicons(true)

        try persistence.save(engine.state)
        let reloaded = persistence.load()

        #expect(reloaded.theme == .vivid)
        #expect(reloaded.isSidebarCollapsed == true)
        #expect(reloaded.isAdBlockEnabled == false)
        #expect(reloaded.showFavicons == true)
        #expect(reloaded.workspaces.contains(where: { $0.name == "Research" && $0.icon == .flask }))
        #expect(reloaded.activeWorkspaceID == engine.state.activeWorkspaceID)
    }

    @Test("Legacy BrowserState JSON without showFavicons decodes with showFavicons disabled")
    func legacyStateDecodesShowFaviconsFalse() throws {
        let ws = Workspace(name: "Personal", icon: .mountain, tintHex: "#1F2933", sites: [])
        let legacyJSON = """
        {
          "workspaces": [
            {
              "id": "\(ws.id.uuidString)",
              "name": "Personal",
              "icon": "mountain",
              "tintHex": "#1F2933",
              "sites": [],
              "layoutMode": "focus",
              "pageStartIndex": 0,
              "splitRatio": 0.5
            }
          ],
          "activeWorkspaceID": "\(ws.id.uuidString)",
          "theme": "vivid",
          "isSidebarCollapsed": false,
          "isAdBlockEnabled": true
        }
        """
        let decoded = try JSONDecoder().decode(BrowserState.self, from: Data(legacyJSON.utf8))
        #expect(decoded.showFavicons == false)
    }

    @Test("StatePersistence recovers gracefully from corrupt JSON")
    func statePersistenceCorruptRecovery() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("browse-corrupt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let persistence = StatePersistence(directoryURL: tempDir)
        try Data("{ not valid json".utf8).write(to: persistence.fileURL)

        let fallback = persistence.load()
        #expect(!fallback.workspaces.isEmpty)
        #expect(fallback.isAdBlockEnabled == true)
    }

    @Test("AdBlockRuleBuilder produces valid rules that compile in real WebKit WKContentRuleListStore")
    @MainActor
    func adBlockRulesCompileInWebKit() async throws {
        let json = try AdBlockRuleBuilder.buildJSONString()
        let rules = AdBlockRuleBuilder.buildRules()

        #expect(rules.count >= AdBlockRuleBuilder.adDomains.count + AdBlockRuleBuilder.trackerDomains.count)
        #expect(rules.contains(where: { $0.trigger.urlFilter.contains("doubleclick\\.net") }))
        #expect(rules.contains(where: { $0.trigger.urlFilter.contains("google-analytics\\.com") }))
        #expect(json.contains("css-display-none"))

        let storeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("browse-wkstore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: storeDir) }

        let store = try #require(WKContentRuleListStore(url: storeDir))
        let compiled = try await store.compileContentRuleList(
            forIdentifier: "test.adblock.rules",
            encodedContentRuleList: json
        )
        #expect(compiled != nil)
        #expect(compiled?.identifier == "test.adblock.rules")
    }
}
