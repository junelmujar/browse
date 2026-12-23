import Foundation

public struct StatePersistence: Sendable {
    public let fileURL: URL

    public init(directoryURL: URL? = nil, fileName: String = "state.json") {
        let baseDir: URL
        if let directoryURL {
            baseDir = directoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            baseDir = appSupport.appendingPathComponent("Browse", isDirectory: true)
        }
        self.fileURL = baseDir.appendingPathComponent(fileName, isDirectory: false)
    }

    public func load() -> BrowserState {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .defaultState()
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode(BrowserState.self, from: data)
            return decoded.workspaces.isEmpty ? .defaultState() : decoded
        } catch {
            return .defaultState()
        }
    }

    public func save(_ state: BrowserState) throws {
        let parent = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(state)
        try data.write(to: fileURL, options: .atomic)
    }
}
