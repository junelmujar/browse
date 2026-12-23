# Browse

A minimalist, small, and fast native macOS browser built with **Swift 6** and **WebKit** — with zero third-party dependencies and a ~3 MB release bundle.

## Features

- **Workspaces & Collapsible Sidebar**: Organize sites into named, icon-badged workspaces with drag-and-drop reordering for both sites and workspaces, plus an expanded or icon-only collapsed sidebar.
- **Focus, Split, and Grid Layouts**: View 1 site in Focus mode, 2 side-by-side in Split mode (with a draggable divider and double-click to reset), or up to 4 simultaneously in Grid mode, with Previous/Next paging across larger workspaces.
- **Ad & Tracker Blocking by Default**: Built-in `Quiet Ads` engine powered by WebKit's `WKContentRuleListStore` blocks ads and trackers out of the box and can be toggled in Settings.
- **Chrome Web Store Extensions**: Search the Chrome Web Store, paste an extension URL/ID, or install local `.crx`, `.zip`, or unpacked extension folders. Unpacks CRX2/CRX3 archives, parses `manifest.json` for permission review before installation, and runs extensions natively via `WKWebExtension` / `WKWebExtensionController`.
- **Per-Site Text-Only Newspaper Mode**: Toggle any site into an image-free broadsheet newspaper layout with double-rule masthead, serif typography, and two-column flow. Link-aggregator pages like Hacker News automatically switch to a numbered **Wire Index** layout. Uses an `.atDocumentStart` preload curtain to prevent FOUC on page loads and navigations.
- **Six Built-In Themes**: **Deep**, **Vivid**, and **Daylight** (dynamically tinted by the active workspace) alongside neutral **Graphite**, **Snow**, and **Black** themes.
- **Full-Screen by Default**: Launches cleanly into full-screen with minimal custom window controls and a flush edge-to-edge web viewport.

## Requirements

- **macOS 15.4+** (required for `WKWebExtension` / `WKWebExtensionController`)
- **Swift 6.0+** (Xcode or Apple Command Line Tools)

## Building & Running

Build the release `.app` bundle into `dist/Browse.app`:

```bash
./scripts/build-app.sh
open dist/Browse.app
```

## Running Tests

Run the full Swift Testing suite (23 tests across 5 suites covering URL resolution, workspace/layout state, disk persistence, real `WKContentRuleListStore` compilation, CRX2/CRX3 unpacking and manifest parsing, and `JavaScriptCore` script validation):

```bash
./scripts/test.sh
```

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘T` | Open a site |
| `⌘L` | Edit active address |
| `⌘W` | Close active site / dismiss overlay |
| `⌘R` | Reload active site |
| `⌘⇧R` | Toggle Text-Only Newspaper Mode for active site |
| `⌘[` / `⌘]` | Navigate Back / Forward |
| `⌘1` / `⌘2` / `⌘3` | Switch to Focus / Split / Grid mode |
| `⌘\` | Toggle sidebar |
| `⌘F` | Toggle full screen |
| `⌘,` | Open Settings |
| `⌥↑` / `⌥↓` | Nudge active site up or down in the workspace |
| `Esc` | Dismiss active overlay |

## Project Structure

```text
Sources/
├── BrowseCore/              # Pure Swift core library (models, state, ad-block rules, reader, CRX/manifest)
│   ├── AdBlock/             # WKContentRuleList JSON rule builder
│   ├── Extensions/          # Chrome Web Store parser, CRX2/CRX3 unpacker, manifest & registry persistence
│   ├── Models/              # BrowserState, Workspace, SiteTab, BrowserTheme palettes
│   ├── Reader/              # Text-Only Newspaper & Wire Index JS/CSS + anti-FOUC preload script
│   ├── State/               # BrowserEngine state machine & URLResolver
│   └── Storage/             # Atomic JSON state persistence
└── BrowseApp/               # Native SwiftUI + AppKit + WebKit macOS application
    ├── Extensions/          # WKWebExtensionController runtime manager
    ├── State/               # @Observable BrowserAppModel coordinator
    ├── UI/                  # Sidebar, Viewport, StatusBar, AddressOverlay, Settings, Popovers
    └── WebKit/              # WebViewPool & ContentBlockerManager
Tests/
└── BrowseCoreTests/         # Unit and WebKit/JavaScriptCore integration tests
scripts/
├── build-app.sh             # Release build and dist/Browse.app packager
└── test.sh                  # Swift Testing runner
```
