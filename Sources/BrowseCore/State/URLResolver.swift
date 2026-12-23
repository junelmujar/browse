import Foundation

public struct SiteSuggestion: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let urlString: String
    public let displayHost: String
    public let badgeColorHex: String
    public let isAlreadyOpen: Bool
    public let openSiteID: UUID?

    public init(
        id: String,
        title: String,
        urlString: String,
        displayHost: String,
        badgeColorHex: String,
        isAlreadyOpen: Bool,
        openSiteID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.displayHost = displayHost
        self.badgeColorHex = badgeColorHex
        self.isAlreadyOpen = isAlreadyOpen
        self.openSiteID = openSiteID
    }
}

public enum URLResolver {
    /// Resolves user input from the address/search bar into a navigable URL.
    public static func resolve(_ rawInput: String) -> URL? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Explicit scheme (http, https, file, about, etc.)
        if let schemeRange = trimmed.range(of: "://") {
            let scheme = String(trimmed[..<schemeRange.lowerBound]).lowercased()
            let validSchemes: Set<String> = ["http", "https", "file", "about", "data"]
            if validSchemes.contains(scheme), let url = URL(string: trimmed) {
                return url
            }
        }

        if trimmed.lowercased().hasPrefix("about:") {
            return URL(string: trimmed)
        }

        // Localhost or IPv4 with optional port/path
        if isLocalhostOrIP(trimmed) {
            return URL(string: "http://\(trimmed)")
        }

        // Looks like a domain / hostname (no whitespace, contains a dot, valid TLD-like suffix)
        if !trimmed.contains(where: { $0.isWhitespace }) && looksLikeHost(trimmed) {
            return URL(string: "https://\(trimmed)")
        }

        // Otherwise treat as a search query using DuckDuckGo (privacy-first default)
        var components = URLComponents(string: "https://duckduckgo.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: trimmed)]
        return components?.url
    }

    /// Generates ranked suggestions matching `query` from current workspace's open sites and browsing history.
    public static func suggestions(
        for query: String,
        openSites: [SiteTab],
        history: [HistoryEntry],
        limit: Int = 6
    ) -> [SiteSuggestion] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var results: [SiteSuggestion] = []
        var seenCanonicalURLs: Set<String> = []

        let openByCanonical: [String: SiteTab] = Dictionary(
            openSites.map { (canonicalKey($0.urlString), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        // First include non-open history matches, then open sites (matches ui/Open a site.png ordering where new/history sites appear alongside Already open sites)
        for entry in history.sorted(by: { $0.visitedAt > $1.visitedAt }) {
            let key = canonicalKey(entry.urlString)
            guard !seenCanonicalURLs.contains(key) else { continue }
            guard matches(needle: needle, title: entry.title, urlString: entry.urlString, host: entry.displayHost) else {
                continue
            }
            seenCanonicalURLs.insert(key)
            let openMatch = openByCanonical[key]
            results.append(
                SiteSuggestion(
                    id: "h:\(key)",
                    title: openMatch?.title ?? entry.title,
                    urlString: openMatch?.urlString ?? entry.urlString,
                    displayHost: entry.displayHost,
                    badgeColorHex: openMatch?.badgeColorHex ?? entry.badgeColorHex,
                    isAlreadyOpen: openMatch != nil,
                    openSiteID: openMatch?.id
                )
            )
        }

        for site in openSites {
            let key = canonicalKey(site.urlString)
            guard !seenCanonicalURLs.contains(key) else { continue }
            guard matches(needle: needle, title: site.title, urlString: site.urlString, host: site.displayHost) else {
                continue
            }
            seenCanonicalURLs.insert(key)
            results.append(
                SiteSuggestion(
                    id: "o:\(site.id.uuidString)",
                    title: site.title,
                    urlString: site.urlString,
                    displayHost: site.displayHost,
                    badgeColorHex: site.badgeColorHex,
                    isAlreadyOpen: true,
                    openSiteID: site.id
                )
            )
        }

        // Prioritize non-open history items slightly ahead of already-open items when query is empty,
        // or exact host/title prefix matches when typing.
        if !needle.isEmpty {
            results.sort { lhs, rhs in
                let lScore = matchScore(needle: needle, title: lhs.title, host: lhs.displayHost)
                let rScore = matchScore(needle: needle, title: rhs.title, host: rhs.displayHost)
                if lScore != rScore { return lScore > rScore }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
        } else {
            results.sort { lhs, rhs in
                if lhs.isAlreadyOpen != rhs.isAlreadyOpen {
                    return !lhs.isAlreadyOpen
                }
                return false
            }
        }

        return Array(results.prefix(limit))
    }

    public static func canonicalKey(_ urlString: String) -> String {
        guard let url = URL(string: urlString), let host = url.host?.lowercased() else {
            return urlString.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        let normalizedHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let path = url.path == "/" ? "" : url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let query = url.query.map { "?\($0)" } ?? ""
        return "\(normalizedHost)/\(path)\(query)"
    }

    private static func matches(needle: String, title: String, urlString: String, host: String) -> Bool {
        guard !needle.isEmpty else { return true }
        return title.lowercased().contains(needle)
            || host.lowercased().contains(needle)
            || urlString.lowercased().contains(needle)
    }

    private static func matchScore(needle: String, title: String, host: String) -> Int {
        let lowerTitle = title.lowercased()
        let lowerHost = host.lowercased()
        if lowerHost == needle || lowerTitle == needle { return 100 }
        if lowerHost.hasPrefix(needle) { return 80 }
        if lowerTitle.hasPrefix(needle) { return 70 }
        if lowerHost.contains(needle) { return 50 }
        if lowerTitle.contains(needle) { return 40 }
        return 10
    }

    private static func isLocalhostOrIP(_ value: String) -> Bool {
        let hostPart = value.split(separator: "/").first.map(String.init) ?? value
        let hostWithoutPort = hostPart.split(separator: ":").first.map(String.init) ?? hostPart
        if hostWithoutPort.lowercased() == "localhost" { return true }
        let octets = hostWithoutPort.split(separator: ".")
        if octets.count == 4, octets.allSatisfy({ Int($0).map { $0 >= 0 && $0 <= 255 } ?? false }) {
            return true
        }
        return false
    }

    private static func looksLikeHost(_ value: String) -> Bool {
        let hostPart = value.split(separator: "/").first.map(String.init) ?? value
        let hostWithoutPort = hostPart.split(separator: ":").first.map(String.init) ?? hostPart
        let labels = hostWithoutPort.split(separator: ".")
        guard labels.count >= 2 else { return false }
        guard let tld = labels.last, tld.count >= 2, tld.allSatisfy({ $0.isLetter }) else {
            return false
        }
        return labels.allSatisfy { label in
            !label.isEmpty && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
    }
}
