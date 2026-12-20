import CryptoKit
import Foundation

struct JournalArchive: Codable, Sendable {
    let entries: [JournalEntry]
    let history: [AskTurn]
    /// Archives from before memories were removed carry `memories` and `processing` arrays, which are ignored.
    /// Absent from archives exported before tags existed.
    let tags: [JournalTag]
    /// Ask channels other than General. Absent from archives exported before channels existed.
    let channels: [AskChannel]

    init(
        entries: [JournalEntry], history: [AskTurn], tags: [JournalTag], channels: [AskChannel]
    ) {
        self.channels = channels
        self.entries = entries
        self.history = history
        self.tags = tags
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        entries = try container.decode([JournalEntry].self, forKey: .entries)
        history = try container.decode([AskTurn].self, forKey: .history)
        tags = try container.decodeIfPresent([JournalTag].self, forKey: .tags) ?? []
        channels = try container.decodeIfPresent([AskChannel].self, forKey: .channels) ?? []
    }

    func validate() throws {
        var tagIDs: Set<UUID> = []
        var tagKeys: Set<String> = []
        for tag in tags {
            guard tagIDs.insert(tag.id).inserted, Self.isValid(tag.createdAt),
                  JournalTag.normalized(tag.name) == tag.name,
                  tagKeys.insert(JournalTag.key(for: tag.name)).inserted else {
                throw ArchiveError.invalidRecords
            }
        }

        var sourceByID: [UUID: JournalEntry] = [:]
        for entry in entries {
            let title = entry.title?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard sourceByID.updateValue(entry, forKey: entry.id) == nil,
                  (1...1_000_000_000).contains(entry.revision),
                  Self.isValid(entry.createdAt), Self.isValid(entry.updatedAt),
                  !entry.captureTimeZone.isEmpty, entry.captureTimeZone.utf8.count <= 128,
                  title == entry.title, title?.isEmpty != true,
                  (title?.utf8.count ?? 0) <= JournalEntry.maximumTitleBytes,
                  title != nil || !entry.text.allSatisfy(\.isWhitespace),
                  entry.tagID.map(tagIDs.contains) ?? true else {
                throw ArchiveError.invalidRecords
            }
        }

        var channelIDs: Set<UUID> = []
        for channel in channels {
            guard channel.id != AskChannel.generalID, channelIDs.insert(channel.id).inserted,
                  Self.isValid(channel.createdAt), AskChannel.normalized(channel.name) == channel.name,
                  let notes = Optional(channel.noteIDs ?? []), Set(notes).count == notes.count,
                  notes.allSatisfy({ sourceByID[$0] != nil }) else {
                throw ArchiveError.invalidRecords
            }
        }

        var turnIDs: Set<UUID> = []
        for turn in history {
            guard turnIDs.insert(turn.id).inserted, Self.isValid(turn.createdAt),
                  turn.channelID.map(channelIDs.contains) ?? true,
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
                if let excerpt = citation.excerpt {
                    guard !excerpt.allSatisfy(\.isWhitespace), excerpt.utf8.count <= 8 * 1_024 else {
                        throw ArchiveError.invalidRecords
                    }
                }
                if let entry = sourceByID[citation.entryID] {
                    guard citation.revision <= entry.revision, citation.createdAt == entry.createdAt else {
                        throw ArchiveError.invalidRecords
                    }
                    // A quotation from the current revision must really come from it.
                    if citation.revision == entry.revision, let excerpt = citation.excerpt,
                       entry.text.utf8.firstRange(of: excerpt.utf8) == nil {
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
