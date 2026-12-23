# Implementation Plan — Browse (Minimalist macOS WebKit Browser)

## Overview
Build **Browse**, a fast, minimalist macOS browser in Swift + WebKit matching the visual design in `ui/` and feature specification in `browser-features.md`, with:
- Real live web browsing via `WKWebView`
- Built-in ad and tracker blocking enabled by default via `WKContentRuleListStore`
- Real Chrome Web Store extension discovery, download (CRX2/CRX3), permission review, and execution via `WKWebExtension` / `WKWebExtensionController`
- Full state persistence on disk
- Thorough, real unit tests covering `BrowseCore` and WebKit integration

---

## Phase 1: Project Scaffold & Core Architecture (`BrowseCore`)
1. Initialize `Package.swift` targeting `.macOS(.v15)` (with `#available(macOS 15.4, *)` for `WKWebExtension`) containing:
   - `BrowseCore` (library)
   - `BrowseApp` (executable)
   - `BrowseCoreTests` (test target)
2. Core domain models (`Sources/BrowseCore/Models/`):
   - `Workspace`: `id`, `name`, `icon` (12 curated icons matching `New workspace.png`), `accentColor` (palette matching `ui/`), `sites: [SiteTab]`, `layoutMode: LayoutMode` (`.focus`, `.split`, `.grid`), `activeSiteID: UUID?`, `viewportOffset: Int`.
   - `SiteTab`: `id`, `title`, `urlString`, `faviconColorHex` (deterministic fallback badge color), `faviconURLString`, `lastVisitedAt`.
   - `BrowserTheme`: 6 themes (`deep`, `vivid`, `daylight`, `graphite`, `snow`, `black`) with exact color tokens derived from the workspace accent color (for tinted themes) or neutral palettes (for Graphite, Snow, Black).
   - `BrowserState`: `workspaces`, `activeWorkspaceID`, `theme`, `isSidebarCollapsed`, `isAdBlockEnabled` (default `true`), `history: [HistoryEntry]`.
3. Workspace & Viewport Paging Engine (`Sources/BrowseCore/State/BrowserStore.swift`):
   - Focus (1 site), Split (up to 2), Grid (up to 4) visible-slice calculation.
   - Previous / Next paging labels and stepping logic matching `Split.png`, `Grid.png`, `Daylight theme.png`.
   - CRUD for workspaces (create, rename, icon pick, delete with guard keeping the last workspace), CRUD for sites (open, navigate, close, focus), drag/keyboard reordering (`Option + Up/Down`).
   - Smart address bar resolution (`URLResolver`): normalizes domains (`example.com` -> `https://example.com`), handles localhost/IP/schemes, routes search queries to a privacy-friendly default search engine (DuckDuckGo), and ranks suggestions from open sites + history (marking open sites as `"Already open"`).
4. Persistence (`Sources/BrowseCore/Storage/StatePersistence.swift`):
   - Atomic JSON load/save to `~/Library/Application Support/Browse/state.json` with injectable base URL for deterministic unit testing.

## Phase 2: Ad & Tracker Blocking Engine (`BrowseCore` + WebKit)
1. `AdBlockRuleBuilder` (`Sources/BrowseCore/AdBlock/AdBlockRules.swift`):
   - Generates valid WebKit Content Blocker JSON rules covering:
     - Major ad networks & ad exchanges (DoubleClick, Google AdSense/Syndication, Amazon Ads, Taboola, Outbrain, Criteo, AdRoll, PubMatic, Rubicon, OpenX, AppNexus, Media.net, Revcontent, MGID, etc.)
     - Analytics & tracking beacons (Google Analytics/Tag Manager, Meta/Facebook Pixel, Hotjar, FullStory, Mixpanel, Segment, Amplitude, Clarity, TikTok/LinkedIn/Twitter/Pinterest/Snap tracking endpoints, ScorecardResearch, Quantserve, Chartbeat, New Relic, Sentry beacons, etc.)
     - Common ad/tracker URL patterns (`/pagead/`, `/ads/js`, `pixel.gif`, `telemetry`, etc.)
     - Cosmetic hiding rules for common ad containers (`display: none`).
   - Validates JSON structure and regex syntax.
2. `ContentBlockerManager` (`Sources/BrowseApp/WebKit/ContentBlockerManager.swift`):
   - Compiles rules asynchronously via `WKContentRuleListStore.default().compileContentRuleList(...)`.
   - Attaches/detaches compiled `WKContentRuleList` to every `WKWebViewConfiguration.userContentController` immediately when enabled (default ON) or toggled in Settings > Extensions ("Quiet Ads").
   - Also configures privacy defaults (`upgradeKnownHostsToHTTPS = true`).

## Phase 3: Chrome Web Store Extension System (`BrowseCore` + `WKWebExtension`)
1. `ChromeWebStoreURLParser` (`Sources/BrowseCore/Extensions/ChromeWebStore.swift`):
   - Extracts 32-character `[a-p]{32}` extension IDs from:
     - `https://chromewebstore.google.com/detail/<slug>/<id>`
     - `https://chrome.google.com/webstore/detail/<slug>/<id>`
     - Bare 32-char IDs
   - Builds official CRX download URL (`https://clients2.google.com/service/update2/crx?...`).
   - Live Chrome Web Store search fetcher (parses Chrome Web Store search results / detail page metadata) with graceful fallback and direct "Browse the store" button.
2. `CRXUnpacker` (`Sources/BrowseCore/Extensions/CRXUnpacker.swift`):
   - Real binary parser for **CRX2** (`Cr24`, version 2, pubkey len + sig len) and **CRX3** (`Cr24`, version 3, protobuf header len) formats, locating and extracting the embedded ZIP archive (`PK\x03\x04`).
   - Safe ZIP extractor using `/usr/bin/ditto` or pure-Swift ZIP validation checking every entry path to prevent zip-slip traversal.
3. `ExtensionManifestParser` (`Sources/BrowseCore/Extensions/ExtensionManifest.swift`):
   - Parses `manifest.json` (MV2 & MV3): `name`, `description`, `version`, `manifest_version`, `permissions`, `host_permissions`, `optional_permissions`, `icons`, `action`/`browser_action`.
   - Resolves `__MSG_<key>__` localized strings from `_locales/en/messages.json` (or `default_locale`).
   - Translates raw manifest permissions (`tabs`, `storage`, `activeTab`, `<all_urls>`, host match patterns, `cookies`, `webNavigation`, `declarativeNetRequest`, etc.) into clear, plain-English descriptions for the pre-install permission review dialog.
4. `ExtensionRuntimeManager` (`Sources/BrowseApp/Extensions/ExtensionRuntimeManager.swift`):
   - Persists installed extension metadata (`extensions.json`) and unpacked directories under `~/Library/Application Support/Browse/Extensions/<id>/`.
   - Hosts a shared `WKWebExtensionController` wired into every `WKWebViewConfiguration`.
   - Implements `WKWebExtensionControllerDelegate`, `WKWebExtensionWindow`, and `WKWebExtensionTab` adapters so extensions interact with live tabs/windows.
   - Supports install (with permission confirmation sheet), toggle on/off (load/unload context), and remove (unload + delete directory).

## Phase 4: Minimalist macOS UI (`BrowseApp`)
Faithfully match all 16 mockups in `ui/`:
1. **Frameless Window (`BrowserWindowController.swift`)**:
   - Borderless / `fullSizeContentView` window with hidden native titlebar and custom circular monochrome traffic-light buttons (Close, Minimise, Toggle Fullscreen/Floating).
   - Window draggable from sidebar top/empty regions; smooth transition between floating rounded window and native full screen.
2. **Sidebar (`SidebarView.swift`)**:
   - Expanded (~220pt) and collapsed (~52pt) modes with vertical/horizontal control layouts matching `Split.png` and `Collapsed sidebar.png`.
   - Active workspace header with icon, title, and pencil edit button.
   - Site list with colored icon dot/favicon, title, close `×` on active/hover; collapsed mode shows rounded-square initial/favicon badges with active group framing.
   - Inactive workspaces with icon, title, and site count.
   - `+ New workspace` button, drag-and-drop reordering with cyan insertion indicator, and `Option + Up/Down` keyboard reordering.
   - Bottom-left sidebar collapse toggle and Settings sliders button.
3. **Site Viewport (`ViewportView.swift` & `WebViewPool.swift`)**:
   - Renders 1 (Focus), 2 (Split), or 4 (Grid) live `WKWebView` panes simultaneously.
   - Cyan/accent focus outline around the currently active pane in Split and Grid modes.
   - Semi-transparent circular `<` and `>` edge navigation buttons when previous/next sites exist.
   - Empty workspace state: `"Nothing open in <Workspace>"` + `"Open a site"` button.
4. **Bottom Status Bar & Floating Address Overlays (`StatusBarView.swift`, `AddressOverlayView.swift`)**:
   - Left: `Previous <names>`, Center: `+` button, address pill (`↻`, domain, `×`), `Focus` / `Split` / `Grid` selector, Right: `Next <names>`.
   - Floating `"Open a site"` card with live suggestions (`Already open` badge for open tabs, history & search fallback) and `"Edit address"` card for editing the active site's URL.
5. **Workspace Editor & Delete Confirmation (`WorkspacePopovers.swift`)**:
   - Floating white card anchored next to the sidebar: `Name` field, 2×6 icon grid (12 icons), `Cancel` / `Create` or `Save` + `Delete` (with confirmation dialog: `"Delete <Name>? / Its N open sites will close. You can't undo this."`).
6. **Settings View (`SettingsView.swift`)**:
   - In-window overlay replacing the site area (sidebar stays visible) with `Settings`, `Appearance` | `Extensions` tabs, and `Done` button.
   - **Appearance**: 6 live visual theme preview cards (`Deep`, `Vivid`, `Daylight`, `Graphite`, `Snow`, `Black`) with checkmark on active theme.
   - **Extensions**: Search or paste Chrome Web Store link input, `Browse the store` button, live search results / fetched extension preview with `Add` button -> Permission Review modal -> Installed list (including built-in `Quiet Ads` ad & tracker blocker enabled by default + any Chrome Web Store extensions) with `Remove` and toggle switch.

## Phase 5: Build, Packaging & Comprehensive Real Unit Testing
1. Write real unit tests in `Tests/BrowseCoreTests/`:
   - `URLResolverTests`: domain normalization, schemes, search query fallback, suggestion ranking, `"Already open"` detection.
   - `BrowserStoreTests`: workspace creation/renaming/deletion (including last-workspace protection), Focus/Split/Grid viewport slicing, Previous/Next paging & titles, site & workspace reordering, theme color derivation for all 6 themes.
   - `StatePersistenceTests`: full JSON round-trip to real temporary files, atomic writes, corrupt-file recovery.
   - `AdBlockRulesTests`: validates generated WebKit content-blocker JSON structure, non-empty rules, valid regexes, and real compilation via `WKContentRuleListStore`.
   - `CRXAndManifestTests`: constructs real binary CRX2 and CRX3 containers wrapping real ZIP archives containing real `manifest.json` + `_locales/en/messages.json`, tests extraction, verifies zip-slip path traversal rejection, tests Chrome Web Store URL/ID parsing, and tests permission translation.
2. Create `scripts/build-app.sh` to compile release binary and assemble `dist/Browse.app` with proper `Info.plist`.
3. Run `swift test`, `swift build`, and `./scripts/build-app.sh` and verify everything builds cleanly and all tests pass.
