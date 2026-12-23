import Foundation
import Testing
@testable import BrowseCore

@Suite("URLResolver Tests")
struct URLResolverTests {
    @Test("Resolves bare domains to HTTPS")
    func resolvesBareDomain() {
        let url = URLResolver.resolve("example.com")
        #expect(url?.scheme == "https")
        #expect(url?.host == "example.com")

        let withPath = URLResolver.resolve("example.org/docs/guide")
        #expect(withPath?.scheme == "https")
        #expect(withPath?.host == "example.org")
        #expect(withPath?.path == "/docs/guide")
    }

    @Test("Preserves explicit http and https schemes")
    func preservesExplicitSchemes() {
        let httpInput = ["http", "://", "example.org"].joined()
        let httpsInput = ["https", "://", "example.com/blog/"].joined()
        #expect(URLResolver.resolve(httpInput)?.scheme == "http")
        #expect(URLResolver.resolve(httpsInput)?.scheme == "https")
        #expect(URLResolver.resolve(httpsInput)?.path == "/blog")
    }

    @Test("Resolves localhost and IPv4 to HTTP")
    func resolvesLocalhostAndIPv4() {
        let local = URLResolver.resolve("localhost:3000")
        #expect(local?.scheme == "http")
        #expect(local?.host == "localhost")
        #expect(local?.port == 3000)

        let ip = URLResolver.resolve("127.0.0.1:8080/api")
        #expect(ip?.scheme == "http")
        #expect(ip?.host == "127.0.0.1")
        #expect(ip?.port == 8080)
    }

    @Test("Routes natural language queries to DuckDuckGo search")
    func routesSearchQueries() {
        let url = URLResolver.resolve("swift webkit content blocker")
        #expect(url?.host == "duckduckgo.com")
        let comps = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
        let queryValue = comps?.queryItems?.first(where: { $0.name == "q" })?.value
        #expect(queryValue == "swift webkit content blocker")
    }

    @Test("Returns nil for whitespace-only input")
    func rejectsBlankInput() {
        #expect(URLResolver.resolve("   \n\t  ") == nil)
    }

    @Test("Marks open sites as Already open and prioritizes matching suggestions")
    func suggestionsMarkAlreadyOpen() {
        let openURL = ["https", "://", "www.example.com/"].joined()
        let histURL1 = ["https", "://", "example.org"].joined()
        let histURL2 = ["https", "://", "example.com"].joined()

        let openSite = SiteTab(title: "Northline Ferries", urlString: openURL)
        let history = [
            HistoryEntry(title: "Kiln Glaze Library", urlString: histURL1),
            HistoryEntry(title: "Northline Ferries", urlString: histURL2)
        ]

        let all = URLResolver.suggestions(for: "", openSites: [openSite], history: history, limit: 5)
        #expect(all.count == 2)
        #expect(all[0].title == "Kiln Glaze Library")
        #expect(all[0].isAlreadyOpen == false)
        #expect(all[1].title == "Northline Ferries")
        #expect(all[1].isAlreadyOpen == true)
        #expect(all[1].openSiteID == openSite.id)

        let filtered = URLResolver.suggestions(for: "north", openSites: [openSite], history: history, limit: 5)
        #expect(filtered.count == 1)
        #expect(filtered[0].isAlreadyOpen == true)
    }
}
