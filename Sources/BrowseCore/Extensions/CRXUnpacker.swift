import Foundation

public enum CRXUnpackError: LocalizedError, Equatable, Sendable {
    case invalidMagic
    case truncatedHeader
    case unsupportedVersion(UInt32)
    case missingZipPayload
    case zipExtractionFailed(String)
    case unsafeZipPath(String)

    public var errorDescription: String? {
        switch self {
        case .invalidMagic:
            return "Invalid CRX file: missing Cr24 header."
        case .truncatedHeader:
            return "Invalid CRX file: header is truncated."
        case .unsupportedVersion(let version):
            return "Unsupported CRX format version: \(version)."
        case .missingZipPayload:
            return "CRX package does not contain a valid ZIP archive."
        case .zipExtractionFailed(let message):
            return "Failed to extract extension archive: \(message)"
        case .unsafeZipPath(let path):
            return "Blocked unsafe path inside extension archive: \(path)"
        }
    }
}

/// Parses CRX2 and CRX3 Chrome extension packages and safely extracts the embedded ZIP archive.
public enum CRXUnpacker {
    private static let crxMagic: [UInt8] = [0x43, 0x72, 0x32, 0x34] // "Cr24"
    private static let zipLocalFileMagic: [UInt8] = [0x50, 0x4B, 0x03, 0x04] // "PK\x03\x04"

    /// Strips the CRX2/CRX3 header (or accepts a raw ZIP) and returns the raw ZIP bytes.
    public static func extractZipData(from data: Data) throws -> Data {
        // Already a raw ZIP archive (e.g., local .zip import)
        if data.count >= 4 && Array(data.prefix(4)) == zipLocalFileMagic {
            return data
        }

        guard data.count >= 12 else {
            throw CRXUnpackError.truncatedHeader
        }
        guard Array(data.prefix(4)) == crxMagic else {
            throw CRXUnpackError.invalidMagic
        }

        let version = readUInt32LE(data, offset: 4)
        let zipOffset: Int

        switch version {
        case 2:
            guard data.count >= 16 else { throw CRXUnpackError.truncatedHeader }
            let publicKeyLength = Int(readUInt32LE(data, offset: 8))
            let signatureLength = Int(readUInt32LE(data, offset: 12))
            zipOffset = 16 + publicKeyLength + signatureLength

        case 3:
            let headerLength = Int(readUInt32LE(data, offset: 8))
            zipOffset = 12 + headerLength

        default:
            throw CRXUnpackError.unsupportedVersion(version)
        }

        guard zipOffset >= 0, zipOffset + 4 <= data.count else {
            throw CRXUnpackError.truncatedHeader
        }

        let zipData = data.subdata(in: zipOffset..<data.count)
        guard Array(zipData.prefix(4)) == zipLocalFileMagic else {
            throw CRXUnpackError.missingZipPayload
        }

        return zipData
    }

    /// Scans the ZIP central directory / local file headers to ensure no entry attempts path traversal (zip-slip).
    public static func validateZipPaths(in zipData: Data) throws -> [String] {
        var paths: [String] = []
        var offset = 0
        let count = zipData.count

        // Scan Central Directory entries (signature PK\x01\x02) for authoritative entry names
        let cdSig: [UInt8] = [0x50, 0x4B, 0x01, 0x02]
        while offset + 46 <= count {
            if zipData[offset] == cdSig[0],
               zipData[offset + 1] == cdSig[1],
               zipData[offset + 2] == cdSig[2],
               zipData[offset + 3] == cdSig[3] {
                let nameLen = Int(readUInt16LE(zipData, offset: offset + 28))
                let extraLen = Int(readUInt16LE(zipData, offset: offset + 30))
                let commentLen = Int(readUInt16LE(zipData, offset: offset + 32))
                let nameStart = offset + 46
                let nameEnd = nameStart + nameLen
                guard nameEnd <= count else {
                    throw CRXUnpackError.missingZipPayload
                }
                let nameData = zipData.subdata(in: nameStart..<nameEnd)
                let entryPath = String(data: nameData, encoding: .utf8) ?? ""
                try validateEntryPath(entryPath)
                paths.append(entryPath)
                offset = nameEnd + extraLen + commentLen
            } else {
                offset += 1
            }
        }

        if paths.isEmpty {
            // Fallback: check local file headers if central directory wasn't found
            var localOffset = 0
            while localOffset + 30 <= count {
                if zipData[localOffset] == 0x50,
                   zipData[localOffset + 1] == 0x4B,
                   zipData[localOffset + 2] == 0x03,
                   zipData[localOffset + 3] == 0x04 {
                    let nameLen = Int(readUInt16LE(zipData, offset: localOffset + 26))
                    let nameStart = localOffset + 30
                    let nameEnd = nameStart + nameLen
                    guard nameEnd <= count else { throw CRXUnpackError.missingZipPayload }
                    let entryPath = String(data: zipData.subdata(in: nameStart..<nameEnd), encoding: .utf8) ?? ""
                    try validateEntryPath(entryPath)
                    paths.append(entryPath)
                    localOffset = nameEnd
                } else {
                    localOffset += 1
                }
            }
        }

        return paths
    }

    public static func validateEntryPath(_ path: String) throws {
        if path.hasPrefix("/") || path.hasPrefix("\\") {
            throw CRXUnpackError.unsafeZipPath(path)
        }
        let components = path.split(whereSeparator: { $0 == "/" || $0 == "\\" })
        if components.contains("..") {
            throw CRXUnpackError.unsafeZipPath(path)
        }
    }

    /// Extracts a CRX or ZIP data payload safely into `destinationDirectory`.
    public static func unpack(crxOrZipData: Data, to destinationDirectory: URL) throws {
        let zipData = try extractZipData(from: crxOrZipData)
        _ = try validateZipPaths(in: zipData)

        let fm = FileManager.default
        let tempZip = fm.temporaryDirectory.appendingPathComponent("browse-ext-\(UUID().uuidString).zip")
        try zipData.write(to: tempZip, options: .atomic)
        defer { try? fm.removeItem(at: tempZip) }

        if fm.fileExists(atPath: destinationDirectory.path) {
            try fm.removeItem(at: destinationDirectory)
        }
        try fm.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-xk", tempZip.path, destinationDirectory.path]
        let errorPipe = Pipe()
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let errData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errMsg = String(data: errData, encoding: .utf8) ?? "ditto exited with status \(process.terminationStatus)"
            throw CRXUnpackError.zipExtractionFailed(errMsg.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private static func readUInt32LE(_ data: Data, offset: Int) -> UInt32 {
        let b0 = UInt32(data[offset])
        let b1 = UInt32(data[offset + 1]) << 8
        let b2 = UInt32(data[offset + 2]) << 16
        let b3 = UInt32(data[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }

    private static func readUInt16LE(_ data: Data, offset: Int) -> UInt16 {
        let b0 = UInt16(data[offset])
        let b1 = UInt16(data[offset + 1]) << 8
        return b0 | b1
    }
}
