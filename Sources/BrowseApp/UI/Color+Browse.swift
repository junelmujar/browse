import AppKit
import SwiftUI
import BrowseCore

extension Color {
    init(_ rgb: BrowseCore.RGBColor) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: rgb.a)
    }

    init(hex: String, alpha: Double = 1.0) {
        self.init(BrowseCore.RGBColor(hex: hex, alpha: alpha))
    }
}

extension NSColor {
    convenience init(_ rgb: BrowseCore.RGBColor) {
        self.init(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: rgb.a)
    }
}
