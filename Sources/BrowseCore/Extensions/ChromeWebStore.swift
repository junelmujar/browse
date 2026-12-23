import Foundation

public struct ChromeStoreListing: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String // 32-char Chrome extension ID
    public let name: String
    public let summary: String
    public let storeURLString: String
    public let iconURLString: String?
    public let badgeColorHex: String

    public init(
        id: String,
        name: String,
        summary: String,
        storeURLString: String? = nil,
        iconURLString: String? = nil,
        badgeColorHex: String? = nil
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        if let storeURLString {
            self.storeURLString = storeURLString
        } else {
            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = ChromeWebStore.storeHost
            comps.path = "/detail/\(id)"
            self.storeURLString = comps.string ?? ""
        }
        self.iconURLString = iconURLString
        self.badgeColorHex = badgeColorHex ?? SiteTab.deterministicBadgeHex(for: id)
    }

    public var initialLetter: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "E"
    }
}

public enum ChromeWebStore {
    public static let storeHost = "chromewebstore.google.com"
    public static let legacyStoreHost = "chrome.google.com"
    public static let crxUpdateHost = "clients2.google.com"

    public static var storeHomeURL: URL {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = storeHost
        return comps.url!
    }

    /// Curated real Chrome Web Store extensions for instant discovery in Settings > Extensions
    /// (users can also search live or paste any Chrome Web Store URL / ID).
    public static let featuredExtensions: [ChromeStoreListing] = [
        ChromeStoreListing(
            id: "eimadpbcbfnmbkopoojfekhnkhdbieeh",
            name: "Dark Reader",
            summary: "Dark mode for every website. Take care of your eyes.",
            badgeColorHex: "#9C82D4"
        ),
        ChromeStoreListing(
            id: "nngceckbapebfimnlniiiahkandclblb",
            name: "Bitwarden Password Manager",
            summary: "A secure and free password manager for all of your devices.",
            badgeColorHex: "#F2C12E"
        ),
        ChromeStoreListing(
            id: "mgijmajocgfcbeboacabfgobmjgjcoja",
            name: "Google Dictionary",
            summary: "View definitions easily as you browse the web.",
            badgeColorHex: "#4E9AD6"
        ),
        ChromeStoreListing(
            id: "dbepggeogbaibhgnhhndojpepiihcmeb",
            name: "Vimium",
            summary: "Keyboard shortcuts for navigation and control.",
            badgeColorHex: "#6BA884"
        )
    ]

    /// Extracts a 32-character Chrome Web Store extension ID (`[a-p]{32}`) from a URL or bare ID string.
    public static func extractExtensionID(from input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if isValidExtensionID(trimmed.lowercased()) {
            return trimmed.lowercased()
        }

        guard let url = URL(string: trimmed),
              let host = url.host?.lowercased(),
              host == storeHost || host == legacyStoreHost else {
            return nil
        }

        for component in url.pathComponents.reversed() {
            let candidate = component.lowercased()
            if isValidExtensionID(candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func isValidExtensionID(_ value: String) -> Bool {
        guard value.count == 32 else { return false }
        return value.unicodeScalars.allSatisfy { scalar in
            scalar.value >= UnicodeScalar("a").value && scalar.value <= UnicodeScalar("p").value
        }
    }

    /// Builds the official Chrome Web Store CRX download endpoint URL for a 32-char extension ID.
    public static func crxDownloadURL(for extensionID: String, prodVersion: String = "131.0.6778.204") -> URL? {
        let cleanID = extensionID.lowercased()
        guard isValidExtensionID(cleanID) else { return nil }
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = crxUpdateHost
        comps.path = "/service/update2/crx"
        comps.queryItems = [
            URLQueryItem(name: "response", value: "redirect"),
            URLQueryItem(name: "prodversion", value: prodVersion),
            URLQueryItem(name: "acceptformat", value: "crx2,crx3"),
            URLQueryItem(name: "x", value: "id=\(cleanID)&uc")
        ]
        return comps.url
    }

    public static func searchURL(for query: String) -> URL? {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = storeHost
        comps.path = "/search/\(query)"
        return comps.url
    }

    /// Parses extension listings out of Chrome Web Store search HTML.
    public static func parseSearchHTML(_ html: String, limit: Int = 8) -> [ChromeStoreListing] {
        let pattern = #"detail/([a-z0-9\-]+)/([a-p]{32})"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        var seen: Set<String> = []
        var listings: [ChromeStoreListing] = []

        for match in matches {
            guard match.numberOfRanges >= 3 else { continue }
            let slug = nsHTML.substring(with: match.range(at: 1))
            let id = nsHTML.substring(with: match.range(at: 2)).lowercased()
            guard !seen.contains(id) else { continue }
            seen.insert(id)

            let readableName = slug
                .split(separator: "-")
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: " ")

            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = storeHost
            comps.path = "/detail/\(slug)/\(id)"

            listings.append(
                ChromeStoreListing(
                    id: id,
                    name: readableName.isEmpty ? id : readableName,
                    summary: "Chrome Web Store extension",
                    storeURLString: comps.string
                )
            )
            if listings.count >= limit { break }
        }
        return listings
    }
}
