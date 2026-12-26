import Foundation
import Testing
@testable import BrowseCore

@Suite("BrowserEngine & Theme Tests")
struct BrowserEngineTests {
    private func makeSeededEngine() -> BrowserEngine {
        let ws1 = Workspace(
            name: "Island trip",
            icon: .mountain,
            sites: [
                SiteTab(title: "Northline Ferries", urlString: ["https", "://northline.example"].joined()),
                SiteTab(title: "Atlas of Small Islands", urlString: ["https", "://smallislands.example"].joined()),
                SiteTab(title: "Low Tide Journal", urlString: ["https", "://lowtide.example"].joined()),
                SiteTab(title: "Fernhill Supply", urlString: ["https", "://fernhill.example"].joined()),
                SiteTab(title: "Plainsong Radio", urlString: ["https", "://plainsong.example"].joined()),
                SiteTab(title: "Skerra Tides", urlString: ["https", "://skerratides.example"].joined())
            ],
            layoutMode: .focus
        )
        let ws2 = Workspace(name: "Studio", icon: .studio, sites: [])
        let state = BrowserState(
            workspaces: [ws1, ws2],
            activeWorkspaceID: ws1.id,
            theme: .deep,
            isSidebarCollapsed: false,
            isAdBlockEnabled: true,
            history: []
        )
        return BrowserEngine(state: state)
    }

    @Test("Focus, Split, and Grid compute exact visible slices and Previous/Next labels")
    func layoutModesAndPaging() {
        var engine = makeSeededEngine()

        #expect(engine.visibleSites.map(\.title) == ["Northline Ferries"])
        #expect(engine.previousLabel == nil)
        #expect(engine.nextLabel == "Atlas of Small Islands")

        engine.pageNext()
        #expect(engine.visibleSites.map(\.title) == ["Atlas of Small Islands"])
        #expect(engine.previousLabel == "Northline Ferries")
        #expect(engine.nextLabel == "Low Tide Journal")

        engine.setLayoutMode(.split)
        #expect(engine.visibleSites.count == 2)

        let thirdID = engine.activeWorkspace.sites[2].id
        engine.selectSite(id: thirdID)
        #expect(engine.visibleSites.map(\.title) == ["Low Tide Journal", "Fernhill Supply"])
        #expect(engine.previousLabel == "Northline Ferries, Atlas of Small Islands")
        #expect(engine.nextLabel == "Plainsong Radio, Skerra Tides")

        engine.selectSite(id: engine.activeWorkspace.sites[0].id)
        engine.setLayoutMode(.grid)
        #expect(engine.visibleSites.count == 4)
        #expect(engine.previousLabel == nil)
        #expect(engine.nextLabel == "Plainsong Radio, Skerra Tides")

        engine.pageNext()
        #expect(engine.visibleSites.map(\.title) == ["Plainsong Radio", "Skerra Tides"])
        #expect(engine.nextLabel == nil)
        #expect(engine.previousLabel == "Northline Ferries, Atlas of Small Islands, Low Tide Journal, Fernhill Supply")
    }

    @Test("Deleting workspaces enforces keeping the last remaining workspace")
    func workspaceDeletionGuard() {
        var engine = makeSeededEngine()
        #expect(engine.canDeleteActiveWorkspace == true)

        let firstID = engine.state.workspaces[0].id
        let secondID = engine.state.workspaces[1].id

        #expect(engine.deleteWorkspace(id: firstID) == true)
        #expect(engine.state.workspaces.count == 1)
        #expect(engine.activeWorkspace.id == secondID)
        #expect(engine.canDeleteActiveWorkspace == false)

        #expect(engine.deleteWorkspace(id: secondID) == false)
        #expect(engine.state.workspaces.count == 1)
    }

    @Test("Reordering sites and workspaces updates order accurately")
    func reorderingSitesAndWorkspaces() {
        var engine = makeSeededEngine()

        engine.nudgeActiveSite(delta: 1)
        #expect(engine.activeWorkspace.sites[0].title == "Atlas of Small Islands")
        #expect(engine.activeWorkspace.sites[1].title == "Northline Ferries")

        engine.moveSite(from: 4, to: 1)
        #expect(engine.activeWorkspace.sites[1].title == "Plainsong Radio")

        engine.moveWorkspace(from: 1, to: 0)
        #expect(engine.state.workspaces[0].name == "Studio")
        #expect(engine.state.workspaces[1].name == "Island trip")
    }

    @Test("Closing all sites yields an empty workspace state")
    func closingAllSites() {
        var engine = makeSeededEngine()
        let ids = engine.activeWorkspace.sites.map(\.id)
        for id in ids {
            engine.closeSite(id: id)
        }
        #expect(engine.activeWorkspace.sites.isEmpty)
        #expect(engine.visibleSites.isEmpty)
        #expect(engine.activeSite == nil)
    }

    @Test("Tinted themes respond to workspace tint while neutral themes stay constant")
    func themePalettes() {
        let tintA = "#0F5E66"
        let tintB = "#7A3B4E"

        for tinted in [BrowserTheme.deep, .vivid, .daylight] {
            let pA = tinted.palette(forWorkspaceTintHex: tintA)
            let pB = tinted.palette(forWorkspaceTintHex: tintB)
            #expect(pA.sidebarBackground != pB.sidebarBackground)
        }

        for neutral in [BrowserTheme.graphite, .snow, .black] {
            let pA = neutral.palette(forWorkspaceTintHex: tintA)
            let pB = neutral.palette(forWorkspaceTintHex: tintB)
            #expect(pA.sidebarBackground == pB.sidebarBackground)
        }

        #expect(BrowserTheme.daylight.isLight == true)
        #expect(BrowserTheme.snow.isLight == true)
        #expect(BrowserTheme.black.isLight == false)
    }

    @Test("Moving a site between workspaces updates both source and destination cleanly")
    func movingSiteBetweenWorkspaces() {
        var engine = makeSeededEngine()
        let sourceID = engine.state.workspaces[0].id
        let targetID = engine.state.workspaces[1].id
        let movedSite = engine.state.workspaces[0].sites[0]

        // Moving to same workspace is a no-op
        #expect(engine.moveSite(id: movedSite.id, toWorkspaceID: sourceID) == false)

        // Move active site from source to target
        #expect(engine.moveSite(id: movedSite.id, toWorkspaceID: targetID) == true)
        #expect(engine.state.workspaces[0].sites.count == 5)
        #expect(!engine.state.workspaces[0].sites.contains(where: { $0.id == movedSite.id }))
        #expect(engine.state.workspaces[0].activeSiteID == engine.state.workspaces[0].sites[0].id)

        #expect(engine.state.workspaces[1].sites.count == 1)
        #expect(engine.state.workspaces[1].sites[0].id == movedSite.id)
        #expect(engine.state.workspaces[1].activeSiteID == movedSite.id)
    }

    @Test("All workspace icons including newly added icons expose valid symbols, names, and tints")
    func workspaceIconsMetadata() {
        let newIcons: [WorkspaceIcon] = [.sports, .photography, .openSource, .image, .social, .family, .rocket]
        for icon in newIcons {
            #expect(WorkspaceIcon.allCases.contains(icon))
            #expect(!icon.symbolName.isEmpty)
            #expect(!icon.displayName.isEmpty)
            #expect(icon.defaultTintHex.hasPrefix("#"))
            #expect(icon.defaultTintHex.count == 7)
        }
        #expect(WorkspaceIcon.openSource.displayName == "Open Source")
    }

    @Test("Per-site pageZoom adjusts independently, clamps to bounds, resets, and persists")
    func perSitePageZoomAdjustAndPersist() throws {
        var engine = makeSeededEngine()
        let firstID = engine.activeWorkspace.sites[0].id
        let secondID = engine.activeWorkspace.sites[1].id

        #expect(engine.activeWorkspace.sites[0].pageZoom == 1.0)
        #expect(engine.activeWorkspace.sites[1].pageZoom == 1.0)

        let zoomedIn = engine.adjustPageZoom(siteID: firstID, delta: SiteTab.pageZoomStep)
        #expect(zoomedIn == 1.1)
        #expect(engine.activeWorkspace.sites[0].pageZoom == 1.1)
        #expect(engine.activeWorkspace.sites[1].pageZoom == 1.0)

        let clampedMax = engine.adjustPageZoom(siteID: firstID, delta: 5.0)
        #expect(clampedMax == SiteTab.maxPageZoom)

        let clampedMin = engine.adjustPageZoom(siteID: secondID, delta: -5.0)
        #expect(clampedMin == SiteTab.minPageZoom)

        let encoded = try JSONEncoder().encode(engine.state)
        let decoded = try JSONDecoder().decode(BrowserState.self, from: encoded)
        #expect(decoded.workspaces[0].sites[0].pageZoom == SiteTab.maxPageZoom)
        #expect(decoded.workspaces[0].sites[1].pageZoom == SiteTab.minPageZoom)

        let reset = engine.resetPageZoom(siteID: firstID)
        #expect(reset == 1.0)
        #expect(engine.activeWorkspace.sites[0].pageZoom == 1.0)
    }
}
