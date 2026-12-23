import Foundation

public enum LayoutMode: String, Codable, CaseIterable, Sendable, Equatable {
    case focus
    case split
    case grid

    public var maxVisibleSites: Int {
        switch self {
        case .focus: 1
        case .split: 2
        case .grid: 4
        }
    }

    public var label: String {
        switch self {
        case .focus: "Focus"
        case .split: "Split"
        case .grid: "Grid"
        }
    }

    public var symbolName: String {
        switch self {
        case .focus: "rectangle"
        case .split: "rectangle.split.2x1"
        case .grid: "square.grid.2x2"
        }
    }
}

public enum WorkspaceIcon: String, Codable, CaseIterable, Sendable, Equatable {
    case mountain
    case studio
    case moon
    case book
    case briefcase
    case home
    case code
    case music
    case bag
    case leaf
    case heart
    case flask

    public var symbolName: String {
        switch self {
        case .mountain: "mountain.2"
        case .studio: "cup.and.saucer"
        case .moon: "moon"
        case .book: "book"
        case .briefcase: "briefcase"
        case .home: "house"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .music: "music.note"
        case .bag: "bag"
        case .leaf: "leaf"
        case .heart: "heart"
        case .flask: "flask"
        }
    }

    /// Default workspace tint hue (RGB hex) matching the minimalist palette in ui/
    public var defaultTintHex: String {
        switch self {
        case .mountain: "#0F5E66" // Island trip teal
        case .studio:   "#5A426E" // Studio plum
        case .moon:     "#2C4A78" // Evenings indigo
        case .book:     "#2D5A47" // Reading forest
        case .briefcase:"#3E5066" // Slate blue
        case .home:     "#6B4E3D" // Warm umber
        case .code:     "#1E5B63" // Cyan-slate
        case .music:    "#7A3B4E" // Berry
        case .bag:      "#6E5830" // Ochre
        case .leaf:     "#2E6644" // Moss green
        case .heart:    "#7D3846" // Crimson muted
        case .flask:    "#395875" // Steel blue
        }
    }
}

public struct SiteTab: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var urlString: String
    public var badgeColorHex: String
    public var faviconURLString: String?
    public var lastVisitedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        badgeColorHex: String? = nil,
        faviconURLString: String? = nil,
        lastVisitedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.badgeColorHex = badgeColorHex ?? SiteTab.deterministicBadgeHex(for: urlString)
        self.faviconURLString = faviconURLString
        self.lastVisitedAt = lastVisitedAt
    }

    public var displayHost: String {
        guard let url = URL(string: urlString), let host = url.host, !host.isEmpty else {
            return urlString
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    public var initialLetter: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.first {
            return String(first).uppercased()
        }
        if let first = displayHost.first {
            return String(first).uppercased()
        }
        return "W"
    }

    public static func deterministicBadgeHex(for seed: String) -> String {
        let palette = [
            "#F2C12E", // warm yellow
            "#6BA884", // sage green
            "#8A9AA4", // cool grey-blue
            "#E07A33", // burnt orange
            "#E66852", // coral red
            "#4E9AD6", // sky blue
            "#9C82D4", // soft lavender
            "#D47A92"  // dusty rose
        ]
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash &<< 5) &+ hash) &+ UInt64(byte)
        }
        return palette[Int(hash % UInt64(palette.count))]
    }
}

public struct Workspace: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var icon: WorkspaceIcon
    public var tintHex: String
    public var sites: [SiteTab]
    public var layoutMode: LayoutMode
    public var activeSiteID: UUID?
    public var viewportOffset: Int

    public init(
        id: UUID = UUID(),
        name: String,
        icon: WorkspaceIcon = .mountain,
        tintHex: String? = nil,
        sites: [SiteTab] = [],
        layoutMode: LayoutMode = .focus,
        activeSiteID: UUID? = nil,
        viewportOffset: Int = 0
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.tintHex = tintHex ?? icon.defaultTintHex
        self.sites = sites
        self.layoutMode = layoutMode
        self.activeSiteID = activeSiteID ?? sites.first?.id
        self.viewportOffset = max(0, viewportOffset)
    }
}

public struct HistoryEntry: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var urlString: String
    public var badgeColorHex: String
    public var visitedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        urlString: String,
        badgeColorHex: String? = nil,
        visitedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.badgeColorHex = badgeColorHex ?? SiteTab.deterministicBadgeHex(for: urlString)
        self.visitedAt = visitedAt
    }

    public var displayHost: String {
        guard let url = URL(string: urlString), let host = url.host, !host.isEmpty else {
            return urlString
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

public struct BrowserState: Codable, Equatable, Sendable {
    public var workspaces: [Workspace]
    public var activeWorkspaceID: UUID
    public var theme: BrowserTheme
    public var isSidebarCollapsed: Bool
    public var isAdBlockEnabled: Bool
    public var history: [HistoryEntry]

    public init(
        workspaces: [Workspace],
        activeWorkspaceID: UUID,
        theme: BrowserTheme = .deep,
        isSidebarCollapsed: Bool = false,
        isAdBlockEnabled: Bool = true,
        history: [HistoryEntry] = []
    ) {
        self.workspaces = workspaces
        self.activeWorkspaceID = activeWorkspaceID
        self.theme = theme
        self.isSidebarCollapsed = isSidebarCollapsed
        self.isAdBlockEnabled = isAdBlockEnabled
        self.history = history
    }

    public static func defaultState() -> BrowserState {
        let defaultWorkspace = Workspace(
            name: "Personal",
            icon: .mountain,
            sites: [
                SiteTab(title: "DuckDuckGo", urlString: "https://duckduckgo.com"),
                SiteTab(title: "Wikipedia", urlString: "https://en.wikipedia.org/wiki/Main_Page")
            ],
            layoutMode: .focus
        )
        let workWorkspace = Workspace(
            name: "Work",
            icon: .briefcase,
            sites: [],
            layoutMode: .focus
        )
        let readingWorkspace = Workspace(
            name: "Reading",
            icon: .book,
            sites: [],
            layoutMode: .focus
        )
        return BrowserState(
            workspaces: [defaultWorkspace, workWorkspace, readingWorkspace],
            activeWorkspaceID: defaultWorkspace.id,
            theme: .deep,
            isSidebarCollapsed: false,
            isAdBlockEnabled: true,
            history: [
                HistoryEntry(title: "DuckDuckGo", urlString: "https://duckduckgo.com"),
                HistoryEntry(title: "Wikipedia", urlString: "https://en.wikipedia.org/wiki/Main_Page"),
                HistoryEntry(title: "GitHub", urlString: "https://github.com"),
                HistoryEntry(title: "Hacker News", urlString: "https://news.ycombinator.com")
            ]
        )
    }
}
