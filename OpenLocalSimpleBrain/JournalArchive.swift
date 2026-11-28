import CryptoKit
import Foundation

struct ProcessingCheckpoint: Codable, Sendable {
    let entryID: UUID
    let revision: Int64
    let processedAt: Date
    let pipelineVersion: String
}

struct JournalArchive: Codable, Sendable {
    let entries: [JournalEntry]
    let memories: [JournalMemory]
    let processing: [ProcessingCheckpoint]
    let history: [AskTurn]

    func validate() throws {
        var sourceByID: [UUID: JournalEntry] = [:]
        for entry in entries {
            guard sourceByID.updateValue(entry, forKey: entry.id) == nil,
                  (1...1_000_000_000).contains(entry.revision),
                  Self.isValid(entry.createdAt), Self.isValid(entry.updatedAt),
                  !entry.captureTimeZone.isEmpty, entry.captureTimeZone.utf8.count <= 128,
                  !entry.text.allSatisfy(\.isWhitespace) else {
                throw ArchiveError.invalidRecords
            }
        }

        var checkpointByID: [UUID: ProcessingCheckpoint] = [:]
        for checkpoint in processing {
            guard let entry = sourceByID[checkpoint.entryID],
                  (1...entry.revision).contains(checkpoint.revision),
                  checkpointByID.updateValue(checkpoint, forKey: checkpoint.entryID) == nil,
                  Self.isValid(checkpoint.processedAt),
                  Self.isValidPipeline(checkpoint.pipelineVersion) else {
                throw ArchiveError.invalidRecords
            }
        }

        var memoryIDs: Set<UUID> = []
        for memory in memories {
            guard let checkpoint = checkpointByID[memory.sourceID],
                  checkpoint.revision == memory.sourceRevision,
                  checkpoint.pipelineVersion == memory.pipelineVersion,
                  memoryIDs.insert(memory.id).inserted, Self.isValid(memory.createdAt),
                  !memory.text.allSatisfy(\.isWhitespace), memory.text.utf8.count <= 64 * 1_024 else {
                throw ArchiveError.invalidRecords
            }
        }

        var turnIDs: Set<UUID> = []
        for turn in history {
            guard turnIDs.insert(turn.id).inserted, Self.isValid(turn.createdAt),
                  !turn.question.allSatisfy(\.isWhitespace), turn.question.utf8.count <= 1_200,
                  !turn.answer.allSatisfy(\.isWhitespace), turn.answer.utf8.count <= 8_000,
                  turn.citations.count <= 6 else {
                throw ArchiveError.invalidRecords
            }
            var citedEntries: Set<UUID> = []
            for citation in turn.citations {
                guard (1...1_000_000_000).contains(citation.revision),
                      Self.isValid(citation.createdAt), citedEntries.insert(citation.entryID).inserted else {
                    throw ArchiveError.invalidRecords
                }
                if let entry = sourceByID[citation.entryID] {
                    guard citation.revision <= entry.revision, citation.createdAt == entry.createdAt else {
                        throw ArchiveError.invalidRecords
                    }
                }
            }
        }
    }

    private static func isValid(_ date: Date) -> Bool {
        let seconds = date.timeIntervalSince1970
        return seconds.isFinite && (-62_135_596_800...253_402_300_799).contains(seconds)
    }

    private static func isValidPipeline(_ value: String) -> Bool {
        !value.allSatisfy(\.isWhitespace) && value.utf8.count <= 64
    }
}

enum ArchiveError: Error {
    case tooLarge
    case unsupportedFormat
    case checksumMismatch
    case invalidRecords
}

actor ArchiveFiles {
    private static let format = "OpenLocalSimpleBrain"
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
        let envelope = Envelope(
            format: Self.format, version: 1, exportedAt: .now,
            sha256: Self.checksum(payload), payload: payload
        )
        let bytes = try encoder.encode(envelope)
        guard bytes.count <= Self.maximumFileBytes else { throw ArchiveError.tooLarge }
        return bytes
    }

    func read(_ url: URL) throws -> JournalArchive {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        var coordinationError: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { location in
            result = Result { try Self.readBoundedFile(location) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw ArchiveError.unsupportedFormat }
        let bytes = try result.get()

        let decoder = JSONDecoder()
        let envelope = try decoder.decode(Envelope.self, from: bytes)
        guard envelope.format == Self.format, envelope.version == 1 else { throw ArchiveError.unsupportedFormat }
        guard envelope.sha256 == Self.checksum(envelope.payload) else { throw ArchiveError.checksumMismatch }
        let archive = try decoder.decode(JournalArchive.self, from: envelope.payload)
        try archive.validate()
        return archive
    }

    private static func readBoundedFile(_ url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw ArchiveError.unsupportedFormat }
        if let size = values.fileSize, size > maximumFileBytes { throw ArchiveError.tooLarge }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while let chunk = try handle.read(upToCount: 256 * 1_024), !chunk.isEmpty {
            guard data.count + chunk.count <= maximumFileBytes else { throw ArchiveError.tooLarge }
            data.append(chunk)
        }
        return data
    }

    private static func checksum(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
