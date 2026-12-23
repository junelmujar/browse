# AGENTS.md — Browse (Minimalist macOS WebKit Browser)

## Mission
Build and maintain **Browse**, a minimalist, small, and fast native macOS web browser written in Swift using Apple's WebKit engine (`WKWebView`, `WKContentRuleListStore`, and `WKWebExtension`), with ad/tracker blocking enabled by default and real Chrome Web Store extension installation.

## Stack & Target Environment
- **Language**: Swift 6 (strict concurrency, `@MainActor` UI isolation, `Sendable` models).
- **Frameworks**: AppKit, SwiftUI, WebKit (`WKWebView`, `WKContentRuleListStore`, `WKWebExtension`, `WKWebExtensionController`, `WKWebExtensionContext`), UniformTypeIdentifiers, Compression/Foundation.
- **Platform**: macOS 15.4+ (Apple Silicon / Universal, built with macOS 26 SDK via Swift Package Manager + `.app` bundle packaging script).
- **UI Reference**: All visual layouts, spacing, themes, dialogs, and states are defined in `ui/` and `browser-features.md`.

## Architecture Principles
1. **Clean Separation of Concerns**:
   - `BrowseCore` (library target): Pure Swift models, state management, persistence, URL/address normalization, ad/tracker rule generation, CRX2/CRX3 parser, safe ZIP extraction, Chrome Web Store URL/catalog parser, manifest parser & `_locales` resolver, and layout/paging math. Fully unit-testable without requiring a GUI window.
   - `BrowseApp` (executable target): Thin native macOS SwiftUI + AppKit shell hosting `WKWebView` instances, `WKContentRuleListStore` integration, `WKWebExtensionController` runtime bridge, frameless window management, drag-and-drop, and keyboard handling.
2. **Small & Fast**:
   - Zero third-party dependencies — rely strictly on Apple system frameworks (`Foundation`, `AppKit`, `SwiftUI`, `WebKit`).
   - Lazy `WKWebView` creation: only instantiate WebViews for tabs that are visited/visible; keep memory footprint low.
   - Shared `WKProcessPool` / `WKWebsiteDataStore` with pre-compiled native WebKit DFA content-blocking rules.
3. **Security & Privacy First**:
   - Ad and tracker blocking compiled and attached by default on every `WKWebView`.
   - Enforce HTTPS upgrades (`upgradeKnownHostsToHTTPS = true`) and non-tracking defaults.
   - Safe ZIP extraction for CRX extensions: strictly reject path traversal (`..`, absolute paths, symlinks escaping destination).
   - Always parse and display human-readable extension permissions from `manifest.json` before installing/activating any Chrome Web Store extension.

## Coding Standards
- Prefer value types (`struct`, `enum`) with `Codable`, `Equatable`, `Hashable`, `Sendable` for all state and models.
- Keep views modular and small; avoid monolithic files. Each major UI surface (Sidebar, Viewport, StatusBar, AddressOverlay, WorkspaceEditor, SettingsView, ExtensionPermissionSheet) lives in its own file.
- Use explicit error types (`LocalizedError`) and surface actionable messages to the user rather than silently swallowing errors.
- No force-unwraps (`!`) in production code; handle optionals safely.
- Follow Apple Human Interface Guidelines for macOS keyboard navigation, focus management, and window lifecycle while strictly honoring the frameless minimalist design in `ui/`.

## Testing Rules (Strict — No Fake Tests)
- **Never fake tests**: Every unit test must exercise real production code with real inputs, real assertions, and real failure modes.
- **No tautological or mocked-out-subject tests**: Do not test mock objects that merely return hardcoded values; test actual parsers (CRX2, CRX3, ZIP extraction, `manifest.json`, `_locales`), actual URL resolution, actual content-blocker JSON schema validation and compilation, actual workspace/tab/paging state transitions, and actual JSON persistence round-trips on temporary directories.
- **WebKit integration tests**: Compile real content-blocking rules through `WKContentRuleListStore` and verify `WKWebExtension` loading against real minimal extension bundles on disk where supported in the test runner.
- Run `swift test` and `swift build` after every major phase and verify zero compiler warnings and 100% passing tests before concluding.

## Directory Layout
```
browse/
├── agents.md
├── plan.md
├── browser-features.md
├── ui/                           # Authoritative UI design mockups
├── Package.swift                 # SwiftPM manifest (BrowseCore, BrowseApp, BrowseCoreTests)
├── Sources/
│   ├── BrowseCore/               # Testable models, parsers, persistence, adblock, store
│   └── BrowseApp/                # macOS SwiftUI/AppKit + WKWebView + WKWebExtension host
├── Tests/
│   └── BrowseCoreTests/          # Real unit & integration tests (Swift Testing / XCTest)
└── scripts/
    └── build-app.sh              # Packages Browse.app with Info.plist and entitlements
```
