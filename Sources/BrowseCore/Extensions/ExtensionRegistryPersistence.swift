import Foundation

public struct ExtensionRegistryPersistence: Sendable {
    public let baseDirectoryURL: URL
    public let registryFileURL: URL
    public let extensionsDirectoryURL: URL

    public init(baseDirectoryURL: URL? = nil) {
        let root: URL
        if let baseDirectoryURL {
            root = baseDirectoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            root = appSupport.appendingPathComponent("Browse", isDirectory: true)
        }
        self.baseDirectoryURL = root
        self.registryFileURL = root.appendingPathComponent("extensions.json", isDirectory: false)
        self.extensionsDirectoryURL = root.appendingPathComponent("Extensions", isDirectory: true)
    }

    public func load() -> [InstalledExtensionRecord] {
        guard FileManager.default.fileExists(atPath: registryFileURL.path) else {
            return []
        }
        do {
            let data = try Data(contentsOf: registryFileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([InstalledExtensionRecord].self, from: data)
        } catch {
            return []
        }
    }

    public func save(_ records: [InstalledExtensionRecord]) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(records)
        try data.write(to: registryFileURL, options: .atomic)
    }

    public func directoryForExtension(id: String) -> URL {
        extensionsDirectoryURL.appendingPathComponent(id, isDirectory: true)
    }
}
