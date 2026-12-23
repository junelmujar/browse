import Foundation

public struct RGBColor: Codable, Equatable, Hashable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
        self.a = min(max(a, 0), 1)
    }

    public init(hex: String, alpha: Double = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        if cleaned.count == 6 {
            self.init(
                r: Double((value >> 16) & 0xFF) / 255.0,
                g: Double((value >> 8) & 0xFF) / 255.0,
                b: Double(value & 0xFF) / 255.0,
                a: alpha
            )
        } else {
            self.init(r: 0.06, g: 0.22, b: 0.24, a: alpha)
        }
    }

    public func mixed(with other: RGBColor, amount: Double) -> RGBColor {
        let t = min(max(amount, 0), 1)
        return RGBColor(
            r: r + (other.r - r) * t,
            g: g + (other.g - g) * t,
            b: b + (other.b - b) * t,
            a: a + (other.a - a) * t
        )
    }

    public func withAlpha(_ alpha: Double) -> RGBColor {
        RGBColor(r: r, g: g, b: b, a: alpha)
    }
}

public enum BrowserTheme: String, Codable, CaseIterable, Sendable, Equatable {
    case deep
    case vivid
    case daylight
    case graphite
    case snow
    case black

    public var title: String {
        switch self {
        case .deep: "Deep"
        case .vivid: "Vivid"
        case .daylight: "Daylight"
        case .graphite: "Graphite"
        case .snow: "Snow"
        case .black: "Black"
        }
    }

    public var subtitle: String {
        switch self {
        case .deep: "Dark, tinted by workspace"
        case .vivid: "Rich, tinted by workspace"
        case .daylight: "Light, tinted by workspace"
        case .graphite: "Neutral dark"
        case .snow: "Neutral light"
        case .black: "True black"
        }
    }

    public var isLight: Bool {
        self == .daylight || self == .snow
    }

    public var isTintedByWorkspace: Bool {
        self == .deep || self == .vivid || self == .daylight
    }

    public func palette(forWorkspaceTintHex hex: String) -> ThemePalette {
        let tint = RGBColor(hex: hex)
        let white = RGBColor(r: 1, g: 1, b: 1)
        let black = RGBColor(r: 0, g: 0, b: 0)

        switch self {
        case .deep:
            let sidebar = tint.mixed(with: black, amount: 0.68)
            let canvas = tint.mixed(with: black, amount: 0.54)
            let statusBar = tint.mixed(with: black, amount: 0.82)
            return ThemePalette(
                sidebarBackground: sidebar,
                canvasBackground: canvas,
                statusBarBackground: statusBar,
                activeCategoryBackground: black.withAlpha(0.32),
                surfaceHighlight: white.withAlpha(0.11),
                surfaceActive: white.withAlpha(0.16),
                addressPillBackground: black.withAlpha(0.45),
                primaryText: RGBColor(r: 0.94, g: 0.96, b: 0.96),
                secondaryText: RGBColor(r: 0.72, g: 0.79, b: 0.80),
                mutedText: RGBColor(r: 0.56, g: 0.65, b: 0.67),
                focusOutline: RGBColor(hex: "#2FD4E6"),
                divider: white.withAlpha(0.08),
                windowButtonBackground: white.withAlpha(0.14),
                windowButtonIcon: RGBColor(r: 0.86, g: 0.90, b: 0.91),
                isLight: false
            )

        case .vivid:
            let sidebar = tint.mixed(with: black, amount: 0.25)
            let canvas = tint.mixed(with: black, amount: 0.14)
            let statusBar = tint.mixed(with: black, amount: 0.45)
            return ThemePalette(
                sidebarBackground: sidebar,
                canvasBackground: canvas,
                statusBarBackground: statusBar,
                activeCategoryBackground: black.withAlpha(0.28),
                surfaceHighlight: white.withAlpha(0.14),
                surfaceActive: white.withAlpha(0.22),
                addressPillBackground: black.withAlpha(0.38),
                primaryText: RGBColor(r: 0.97, g: 0.98, b: 0.98),
                secondaryText: RGBColor(r: 0.80, g: 0.88, b: 0.89),
                mutedText: RGBColor(r: 0.66, g: 0.77, b: 0.79),
                focusOutline: RGBColor(hex: "#45E5F5"),
                divider: white.withAlpha(0.12),
                windowButtonBackground: white.withAlpha(0.18),
                windowButtonIcon: RGBColor(r: 0.92, g: 0.96, b: 0.97),
                isLight: false
            )

        case .daylight:
            let sidebar = tint.mixed(with: white, amount: 0.82)
            let canvas = tint.mixed(with: white, amount: 0.88)
            let statusBar = tint.mixed(with: white, amount: 0.68)
            return ThemePalette(
                sidebarBackground: sidebar,
                canvasBackground: canvas,
                statusBarBackground: statusBar,
                activeCategoryBackground: black.withAlpha(0.08),
                surfaceHighlight: black.withAlpha(0.07),
                surfaceActive: black.withAlpha(0.12),
                addressPillBackground: black.withAlpha(0.12),
                primaryText: RGBColor(r: 0.11, g: 0.15, b: 0.16),
                secondaryText: RGBColor(r: 0.28, g: 0.34, b: 0.36),
                mutedText: RGBColor(r: 0.42, g: 0.49, b: 0.51),
                focusOutline: tint.mixed(with: black, amount: 0.10),
                divider: black.withAlpha(0.09),
                windowButtonBackground: black.withAlpha(0.10),
                windowButtonIcon: RGBColor(r: 0.18, g: 0.22, b: 0.24),
                isLight: true
            )

        case .graphite:
            return ThemePalette(
                sidebarBackground: RGBColor(hex: "#1E1F22"),
                canvasBackground: RGBColor(hex: "#26272B"),
                statusBarBackground: RGBColor(hex: "#111214"),
                activeCategoryBackground: black.withAlpha(0.36),
                surfaceHighlight: white.withAlpha(0.09),
                surfaceActive: white.withAlpha(0.15),
                addressPillBackground: black.withAlpha(0.48),
                primaryText: RGBColor(r: 0.94, g: 0.94, b: 0.95),
                secondaryText: RGBColor(r: 0.72, g: 0.73, b: 0.76),
                mutedText: RGBColor(r: 0.55, g: 0.56, b: 0.59),
                focusOutline: RGBColor(hex: "#3DC8E8"),
                divider: white.withAlpha(0.08),
                windowButtonBackground: white.withAlpha(0.13),
                windowButtonIcon: RGBColor(r: 0.86, g: 0.87, b: 0.89),
                isLight: false
            )

        case .snow:
            return ThemePalette(
                sidebarBackground: RGBColor(hex: "#F2F3F5"),
                canvasBackground: RGBColor(hex: "#F8F9FA"),
                statusBarBackground: RGBColor(hex: "#DCE0E5"),
                activeCategoryBackground: black.withAlpha(0.07),
                surfaceHighlight: black.withAlpha(0.06),
                surfaceActive: black.withAlpha(0.11),
                addressPillBackground: black.withAlpha(0.11),
                primaryText: RGBColor(r: 0.11, g: 0.12, b: 0.14),
                secondaryText: RGBColor(r: 0.32, g: 0.34, b: 0.37),
                mutedText: RGBColor(r: 0.48, g: 0.50, b: 0.54),
                focusOutline: RGBColor(hex: "#188FA7"),
                divider: black.withAlpha(0.09),
                windowButtonBackground: black.withAlpha(0.09),
                windowButtonIcon: RGBColor(r: 0.22, g: 0.24, b: 0.26),
                isLight: true
            )

        case .black:
            return ThemePalette(
                sidebarBackground: RGBColor(hex: "#000000"),
                canvasBackground: RGBColor(hex: "#0A0A0A"),
                statusBarBackground: RGBColor(hex: "#000000"),
                activeCategoryBackground: white.withAlpha(0.09),
                surfaceHighlight: white.withAlpha(0.10),
                surfaceActive: white.withAlpha(0.18),
                addressPillBackground: white.withAlpha(0.08),
                primaryText: RGBColor(r: 0.96, g: 0.96, b: 0.96),
                secondaryText: RGBColor(r: 0.72, g: 0.72, b: 0.72),
                mutedText: RGBColor(r: 0.52, g: 0.52, b: 0.52),
                focusOutline: RGBColor(hex: "#32D2E8"),
                divider: white.withAlpha(0.10),
                windowButtonBackground: white.withAlpha(0.15),
                windowButtonIcon: RGBColor(r: 0.88, g: 0.88, b: 0.88),
                isLight: false
            )
        }
    }
}

public struct ThemePalette: Equatable, Sendable {
    public let sidebarBackground: RGBColor
    public let canvasBackground: RGBColor
    public let statusBarBackground: RGBColor
    public let activeCategoryBackground: RGBColor
    public let surfaceHighlight: RGBColor
    public let surfaceActive: RGBColor
    public let addressPillBackground: RGBColor
    public let primaryText: RGBColor
    public let secondaryText: RGBColor
    public let mutedText: RGBColor
    public let focusOutline: RGBColor
    public let divider: RGBColor
    public let windowButtonBackground: RGBColor
    public let windowButtonIcon: RGBColor
    public let isLight: Bool
}
