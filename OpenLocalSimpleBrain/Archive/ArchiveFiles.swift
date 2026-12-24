import CryptoKit
import Foundation

enum ArchiveError: Error {
    case tooLarge
    case unsupportedFormat
    case checksumMismatch
    case invalidRecords
}

/// Reads and writes archive files: a versioned JSON envelope around a checksummed payload.
/// The format does not depend on the database schema.
actor ArchiveFiles {
    /// Identifies the format. It predates the app's current name and must not change.
    private static let format = "OpenLocalSimpleBrain"
    private static let version = 1
    private static let maximumFileBytes = 64 * 1_024 * 1_024
    static let maximumPayloadBytes = 48 * 1_024 * 1_024

    private struct Envelope: Codable {
        let format: String
        let version: Int
        let exportedAt: Date
        let sha256: String
        let payload: Data
    }

    func export(_ archive: JournalArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payload = try encoder.encode(archive)
        guard payload.count <= Self.maximumPayloadBytes else { throw ArchiveError.tooLarge }
        let file = try encoder.encode(Envelope(
            format: Self.format, version: Self.version, exportedAt: .now, sha256: Self.checksum(payload), payload: payload
        ))
        guard file.count <= Self.maximumFileBytes else { throw ArchiveError.tooLarge }
        return file
    }

    /// Reads and fully validates an archive the user picked.
    func read(_ url: URL) throws -> JournalArchive {
        let decoder = JSONDecoder()
        let envelope = try decoder.decode(Envelope.self, from: Self.contents(of: url))
        guard envelope.format == Self.format, envelope.version == Self.version else {
            throw ArchiveError.unsupportedFormat
        }
        guard envelope.sha256 == Self.checksum(envelope.payload) else { throw ArchiveError.checksumMismatch }
        let archive = try decoder.decode(JournalArchive.self, from: envelope.payload)
        try archive.validate()
        return archive
    }

    private static func contents(of url: URL) throws -> Data {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        var coordinationError: NSError?
        var result: Result<Data, any Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { location in
            result = Result { try boundedContents(of: location) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw ArchiveError.unsupportedFormat }
        return try result.get()
    }

    /// Reads in pieces, because a file provider's reported size cannot be trusted.
    private static func boundedContents(of url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let piece = try handle.read(upToCount: 256 * 1_024), !piece.isEmpty {
            guard data.count + piece.count <= maximumFileBytes else { throw ArchiveError.tooLarge }
            data.append(piece)
        }
        return data
    }

    private static func checksum(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
