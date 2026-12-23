import Foundation

public struct ExtensionPermissionDescription: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let rawPermission: String
    public let summary: String
    public let isHighAccess: Bool

    public init(rawPermission: String, summary: String, isHighAccess: Bool) {
        self.id = rawPermission
        self.rawPermission = rawPermission
        self.summary = summary
        self.isHighAccess = isHighAccess
    }
}

public struct ParsedExtensionManifest: Equatable, Sendable {
    public let name: String
    public let description: String
    public let version: String
    public let manifestVersion: Int
    public let permissions: [String]
    public let hostPermissions: [String]
    public let iconRelativePath: String?
    public let optionsRelativePath: String?
    public let popupRelativePath: String?

    public var configurationRelativePath: String? {
        optionsRelativePath ?? popupRelativePath
    }

    public var humanReadablePermissions: [ExtensionPermissionDescription] {
        var result: [ExtensionPermissionDescription] = []
        var seen: Set<String> = []

        for perm in permissions + hostPermissions {
            guard !seen.contains(perm) else { continue }
            seen.insert(perm)
            let described = ExtensionManifestParser.describePermission(perm)
            result.append(described)
        }
        return result
    }
}

public struct InstalledExtensionRecord: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: String
    public var name: String
    public var description: String
    public var version: String
    public var directoryPath: String
    public var iconRelativePath: String?
    public var optionsRelativePath: String?
    public var popupRelativePath: String?
    public var isEnabled: Bool
    public var badgeColorHex: String
    public var installedAt: Date

    public init(
        id: String,
        name: String,
        description: String,
        version: String,
        directoryPath: String,
        iconRelativePath: String? = nil,
        optionsRelativePath: String? = nil,
        popupRelativePath: String? = nil,
        isEnabled: Bool = true,
        badgeColorHex: String? = nil,
        installedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.version = version
        self.directoryPath = directoryPath
        self.iconRelativePath = iconRelativePath
        self.optionsRelativePath = optionsRelativePath
        self.popupRelativePath = popupRelativePath
        self.isEnabled = isEnabled
        self.badgeColorHex = badgeColorHex ?? SiteTab.deterministicBadgeHex(for: id)
        self.installedAt = installedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, version, directoryPath, iconRelativePath, optionsRelativePath, popupRelativePath, isEnabled, badgeColorHex, installedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.description = try c.decode(String.self, forKey: .description)
        self.version = try c.decode(String.self, forKey: .version)
        self.directoryPath = try c.decode(String.self, forKey: .directoryPath)
        self.iconRelativePath = try c.decodeIfPresent(String.self, forKey: .iconRelativePath)
        self.optionsRelativePath = try c.decodeIfPresent(String.self, forKey: .optionsRelativePath)
        self.popupRelativePath = try c.decodeIfPresent(String.self, forKey: .popupRelativePath)
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.badgeColorHex = try c.decodeIfPresent(String.self, forKey: .badgeColorHex) ?? SiteTab.deterministicBadgeHex(for: id)
        self.installedAt = try c.decodeIfPresent(Date.self, forKey: .installedAt) ?? Date()
    }

    public var configurationRelativePath: String? {
        optionsRelativePath ?? popupRelativePath
    }

    public var initialLetter: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "E"
    }
}

public enum ExtensionManifestError: LocalizedError, Equatable, Sendable {
    case manifestNotFound
    case invalidJSON
    case missingRequiredFields

    public var errorDescription: String? {
        switch self {
        case .manifestNotFound: return "No manifest.json found in the extension package."
        case .invalidJSON: return "Extension manifest.json could not be parsed."
        case .missingRequiredFields: return "Extension manifest.json is missing required name or version fields."
        }
    }
}

public enum ExtensionManifestParser {
    public static func parse(in extensionDirectory: URL) throws -> ParsedExtensionManifest {
        let manifestURL = extensionDirectory.appendingPathComponent("manifest.json")
        guard FileManager.default.fileExists(atPath: manifestURL.path) else {
            throw ExtensionManifestError.manifestNotFound
        }
        let data = try Data(contentsOf: manifestURL)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ExtensionManifestError.invalidJSON
        }

        let defaultLocale = (root["default_locale"] as? String) ?? "en"
        let messages = loadLocaleMessages(in: extensionDirectory, preferredLocale: defaultLocale)

        guard let rawName = root["name"] as? String,
              let version = root["version"] as? String else {
            throw ExtensionManifestError.missingRequiredFields
        }

        let name = resolveMessage(rawName, messages: messages)
        let rawDescription = (root["description"] as? String) ?? ""
        let description = resolveMessage(rawDescription, messages: messages)
        let manifestVersion = (root["manifest_version"] as? Int) ?? 3

        let rawPermissions = (root["permissions"] as? [String]) ?? []
        var apiPermissions: [String] = []
        var hostPermissions = (root["host_permissions"] as? [String]) ?? []

        // In Manifest V2, host match patterns live inside "permissions"
        for perm in rawPermissions {
            if perm == "<all_urls>" || perm.contains("://") {
                if !hostPermissions.contains(perm) {
                    hostPermissions.append(perm)
                }
            } else {
                apiPermissions.append(perm)
            }
        }

        // Also check content_scripts match patterns so users see site access clearly
        if let contentScripts = root["content_scripts"] as? [[String: Any]] {
            for script in contentScripts {
                if let matches = script["matches"] as? [String] {
                    for pattern in matches where !hostPermissions.contains(pattern) {
                        hostPermissions.append(pattern)
                    }
                }
            }
        }

        let iconPath = pickBestIconPath(from: root)
        let optionsPath = pickOptionsPagePath(from: root)
        let popupPath = pickPopupPath(from: root)

        return ParsedExtensionManifest(
            name: name,
            description: description,
            version: version,
            manifestVersion: manifestVersion,
            permissions: apiPermissions,
            hostPermissions: hostPermissions,
            iconRelativePath: iconPath,
            optionsRelativePath: optionsPath,
            popupRelativePath: popupPath
        )
    }

    public static func resolveMessage(_ value: String, messages: [String: String]) -> String {
        guard value.hasPrefix("__MSG_"), value.hasSuffix("__"), value.count > 8 else {
            return value
        }
        let start = value.index(value.startIndex, offsetBy: 6)
        let end = value.index(value.endIndex, offsetBy: -2)
        let key = String(value[start..<end])
        return messages[key] ?? messages[key.lowercased()] ?? value
    }

    public static func describePermission(_ permission: String) -> ExtensionPermissionDescription {
        switch permission {
        case "<all_urls>", "*://*/*", "http://*/*", "https://*/*":
            return .init(rawPermission: permission, summary: "Read and change all your data on all websites", isHighAccess: true)
        case "tabs":
            return .init(rawPermission: permission, summary: "Read your open tabs and website addresses", isHighAccess: true)
        case "activeTab":
            return .init(rawPermission: permission, summary: "Access the active site when you interact with the extension", isHighAccess: false)
        case "storage":
            return .init(rawPermission: permission, summary: "Store settings and data locally", isHighAccess: false)
        case "cookies":
            return .init(rawPermission: permission, summary: "Read and modify site cookies", isHighAccess: true)
        case "webNavigation":
            return .init(rawPermission: permission, summary: "Observe page navigation events", isHighAccess: true)
        case "webRequest", "webRequestBlocking":
            return .init(rawPermission: permission, summary: "Inspect or block network requests", isHighAccess: true)
        case "declarativeNetRequest", "declarativeNetRequestWithHostAccess":
            return .init(rawPermission: permission, summary: "Filter or block network requests using rules", isHighAccess: false)
        case "history":
            return .init(rawPermission: permission, summary: "Read and change your browsing history", isHighAccess: true)
        case "bookmarks":
            return .init(rawPermission: permission, summary: "Read and change your bookmarks", isHighAccess: false)
        case "clipboardRead":
            return .init(rawPermission: permission, summary: "Read data you copy and paste", isHighAccess: true)
        case "clipboardWrite":
            return .init(rawPermission: permission, summary: "Write data to your clipboard", isHighAccess: false)
        case "contextMenus":
            return .init(rawPermission: permission, summary: "Add items to the right-click menu", isHighAccess: false)
        case "scripting":
            return .init(rawPermission: permission, summary: "Inject scripts and styles into websites", isHighAccess: true)
        case "alarms":
            return .init(rawPermission: permission, summary: "Schedule background tasks", isHighAccess: false)
        case "notifications":
            return .init(rawPermission: permission, summary: "Display desktop notifications", isHighAccess: false)
        default:
            if permission.contains("://") {
                return .init(rawPermission: permission, summary: "Read and change data on \(permission)", isHighAccess: true)
            }
            return .init(rawPermission: permission, summary: "Use browser permission: \(permission)", isHighAccess: false)
        }
    }

    private static func normalizeRelativePath(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func pickOptionsPagePath(from root: [String: Any]) -> String? {
        if let direct = normalizeRelativePath(root["options_page"] as? String) {
            return direct
        }
        if let optionsUI = root["options_ui"] as? [String: Any],
           let page = normalizeRelativePath(optionsUI["page"] as? String) {
            return page
        }
        return nil
    }

    private static func pickPopupPath(from root: [String: Any]) -> String? {
        if let action = root["action"] as? [String: Any],
           let popup = normalizeRelativePath(action["default_popup"] as? String) {
            return popup
        }
        if let browserAction = root["browser_action"] as? [String: Any],
           let popup = normalizeRelativePath(browserAction["default_popup"] as? String) {
            return popup
        }
        return nil
    }

    private static func pickBestIconPath(from root: [String: Any]) -> String? {
        if let dict = (root["icons"] as? [String: String])
            ?? ((root["action"] as? [String: Any])?["default_icon"] as? [String: String])
            ?? ((root["browser_action"] as? [String: Any])?["default_icon"] as? [String: String]),
           !dict.isEmpty {
            for size in ["128", "64", "48", "32", "16"] {
                if let path = normalizeRelativePath(dict[size]) { return path }
            }
            return normalizeRelativePath(dict.values.first)
        }
        if let single = normalizeRelativePath((root["action"] as? [String: Any])?["default_icon"] as? String)
            ?? normalizeRelativePath((root["browser_action"] as? [String: Any])?["default_icon"] as? String) {
            return single
        }
        return nil
    }

    private static func loadLocaleMessages(in directory: URL, preferredLocale: String) -> [String: String] {
        let candidates = [preferredLocale, "en", "en_US", "en_GB"]
        for locale in candidates {
            let messagesURL = directory
                .appendingPathComponent("_locales", isDirectory: true)
                .appendingPathComponent(locale, isDirectory: true)
                .appendingPathComponent("messages.json")
            guard let data = try? Data(contentsOf: messagesURL),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] else {
                continue
            }
            var map: [String: String] = [:]
            for (key, entry) in json {
                if let msg = entry["message"] as? String {
                    map[key] = msg
                    map[key.lowercased()] = msg
                }
            }
            return map
        }
        return [:]
    }
}
