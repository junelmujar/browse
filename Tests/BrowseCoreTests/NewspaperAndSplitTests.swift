import Foundation
import JavaScriptCore
import Testing
@testable import BrowseCore

@Suite("Newspaper Mode & Split Resize Tests")
struct NewspaperAndSplitTests {
    @Test("Per-site text-only mode toggles independently without affecting other sites")
    func perSiteTextOnlyToggle() {
        var engine = BrowserEngine()
        let first = engine.activeWorkspace.sites[0].id

        #expect(engine.activeWorkspace.sites[0].isTextOnlyMode == false)
        #expect(engine.activeWorkspace.sites[1].isTextOnlyMode == false)

        let enabled = engine.toggleTextOnlyMode(siteID: first)
        #expect(enabled == true)
        #expect(engine.activeWorkspace.sites[0].isTextOnlyMode == true)
        #expect(engine.activeWorkspace.sites[1].isTextOnlyMode == false)

        let disabled = engine.toggleTextOnlyMode(siteID: first)
        #expect(disabled == false)
        #expect(engine.activeWorkspace.sites[0].isTextOnlyMode == false)
    }

    @Test("Split ratio clamps to safe bounds and resets to 0.5")
    func splitRatioClampingAndReset() {
        var engine = BrowserEngine()
        #expect(engine.activeWorkspace.splitRatio == 0.5)

        engine.setSplitRatio(0.05)
        #expect(engine.activeWorkspace.splitRatio == Workspace.minSplitRatio)

        engine.setSplitRatio(0.95)
        #expect(engine.activeWorkspace.splitRatio == Workspace.maxSplitRatio)

        engine.setSplitRatio(0.65)
        #expect(engine.activeWorkspace.splitRatio == 0.65)

        engine.resetSplitRatio()
        #expect(engine.activeWorkspace.splitRatio == 0.5)
    }

    @Test("Backward-compatible decoding defaults isTextOnlyMode to false and splitRatio to 0.5")
    func backwardCompatibleModelDecoding() throws {
        let legacyWorkspaceJSON = """
        {
          "id": "11111111-1111-1111-1111-111111111111",
          "name": "Legacy",
          "icon": "mountain",
          "tintHex": "#0F5E66",
          "sites": [
            {
              "id": "22222222-2222-2222-2222-222222222222",
              "title": "Example",
              "urlString": "https://example.com",
              "badgeColorHex": "#6BA884"
            }
          ],
          "layoutMode": "split",
          "viewportOffset": 0
        }
        """
        let decoded = try JSONDecoder().decode(Workspace.self, from: Data(legacyWorkspaceJSON.utf8))
        #expect(decoded.splitRatio == 0.5)
        #expect(decoded.sites.first?.isTextOnlyMode == false)
    }

    @Test("NewspaperModeScript compiles cleanly in WebKit JavaScriptCore with newspaper layout rules")
    func newspaperScriptsValidateInJavaScriptCore() throws {
        let ctx = try #require(JSContext())
        var jsException: String?
        ctx.exceptionHandler = { _, exc in
            jsException = exc?.toString()
        }

        // Compile all newspaper scripts as real JS functions in WebKit's JavaScriptCore engine
        let preloadFn = ctx.evaluateScript("new Function(\(jsonStringLiteral(NewspaperModeScript.documentStartPreloadScript)))")
        #expect(jsException == nil)
        #expect(preloadFn?.isObject == true)

        let applyFn = ctx.evaluateScript("new Function(\(jsonStringLiteral(NewspaperModeScript.applyScript)))")
        #expect(jsException == nil)
        #expect(applyFn?.isObject == true)

        let removeFn = ctx.evaluateScript("new Function(\(jsonStringLiteral(NewspaperModeScript.removeScript)))")
        #expect(jsException == nil)
        #expect(removeFn?.isObject == true)

        // Verify anti-FOUC preload curtain, newspaper broadsheet styling, link-index wire layout, and cleanup
        let preload = NewspaperModeScript.documentStartPreloadScript
        #expect(preload.contains(NewspaperModeScript.preloadCurtainStyleID))
        #expect(preload.contains("DOMContentLoaded"))
        #expect(preload.contains("visibility: hidden"))

        let script = NewspaperModeScript.applyScript
        #expect(script.contains("column-count: 2"))
        #expect(script.contains("column-rule:"))
        #expect(script.contains("first-of-type::first-letter"))
        #expect(script.contains(":not(.bn-show-images) .bn-figure"))
        #expect(script.contains("bn-img-toggle"))
        #expect(script.contains("browse-newspaper-images"))
        #expect(script.contains("extractHackerNewsEntries"))
        #expect(script.contains("bn-link-index"))
        #expect(script.contains("Wire Index"))
        #expect(script.contains(NewspaperModeScript.overlayElementID))
        #expect(NewspaperModeScript.removeScript.contains(NewspaperModeScript.overlayElementID))
        #expect(NewspaperModeScript.removeScript.contains(NewspaperModeScript.preloadCurtainStyleID))
    }

    private func jsonStringLiteral(_ value: String) -> String {
        let data = (try? JSONEncoder().encode(value)) ?? Data("\"\"".utf8)
        return String(data: data, encoding: .utf8) ?? "\"\""
    }
}
