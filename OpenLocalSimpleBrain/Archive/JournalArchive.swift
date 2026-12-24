import Foundation

/// Every durable record of the journal, as it is written to an archive.
/// Property names are the archive format, so changing one breaks existing archives.
struct JournalArchive: Codable, Sendable {
    let entries: [JournalEntry]
    let history: [AskTurn]
    /// Absent from archives exported before tags existed.
    let tags: [JournalTag]
    /// Channels other than General. Absent from archives exported before channels existed.
    let channels: [AskChannel]

    init(entries: [JournalEntry], history: [AskTurn], tags: [JournalTag], channels: [AskChannel]) {
        self.entries = entries
        self.history = history
        self.tags = tags
        self.channels = channels
    }

    /// Older archives also carry `memories` and `processing` arrays, which are ignored.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        entries = try container.decode([JournalEntry].self, forKey: .entries)
        history = try container.decode([AskTurn].self, forKey: .history)
        tags = try container.decodeIfPresent([JournalTag].self, forKey: .tags) ?? []
        channels = try container.decodeIfPresent([AskChannel].self, forKey: .channels) ?? []
    }

    /// Checks every record and reference, so that a damaged archive is refused before anything is replaced.
    func validate() throws {
        guard tagsAreValid, entriesAreValid, channelsAreValid, historyIsValid else { throw ArchiveError.invalidRecords }
    }

    private var tagsAreValid: Bool {
        Self.areUnique(tags.map(\.id)) && Self.areUnique(tags.map { JournalTag.key(for: $0.name) })
            && tags.allSatisfy { Self.isValid($0.createdAt) && JournalTag.normalized($0.name) == $0.name }
    }

    private var entriesAreValid: Bool {
        let tagIDs = Set(tags.map(\.id))
        return Self.areUnique(entries.map(\.id)) && entries.allSatisfy { entry in
            Self.isValid(entry.revision) && Self.isValid(entry.createdAt) && Self.isValid(entry.updatedAt)
                && (1...128).contains(entry.captureTimeZone.utf8.count)
                && !entry.content.isEmpty && entry.content.normalizedTitle == entry.title
                && (entry.title?.utf8.count ?? 0) <= JournalEntry.maximumTitleBytes
                && entry.tagID.map(tagIDs.contains) ?? true
        }
    }

    private var channelsAreValid: Bool {
        let entryIDs = Set(entries.map(\.id))
        return Self.areUnique(channels.map(\.id)) && channels.allSatisfy { channel in
            !channel.isGeneral && Self.isValid(channel.createdAt)
                && AskChannel.normalized(channel.name) == channel.name
                && Self.areUnique(channel.noteIDs ?? []) && entryIDs.isSuperset(of: channel.noteIDs ?? [])
        }
    }

    private var historyIsValid: Bool {
        let channelIDs = Set(channels.map(\.id))
        let entriesByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        return Self.areUnique(history.map(\.id)) && history.allSatisfy { turn in
            Self.isValid(turn.createdAt) && turn.channelID.map(channelIDs.contains) ?? true
                && !turn.question.isBlank && turn.question.utf8.count <= AskTurn.maximumQuestionBytes
                && !turn.answer.isBlank && turn.answer.utf8.count <= AskTurn.maximumAnswerBytes
                && turn.citations.count <= AskTurn.maximumCitations
                && Self.areUnique(turn.citations.map(\.entryID))
                && turn.citations.allSatisfy { Self.isValid($0, for: entriesByID[$0.entryID]) }
        }
    }

    /// A citation may name a note that is gone. If the note is present, the two must agree, and a quotation
    /// from its current revision must really come from it.
    private static func isValid(_ citation: AskCitation, for entry: JournalEntry?) -> Bool {
        guard isValid(citation.revision), isValid(citation.createdAt),
              citation.excerpt.map({ !$0.isBlank && $0.utf8.count <= 8 * 1_024 }) ?? true else { return false }
        guard let entry else { return true }
        guard citation.revision <= entry.revision, citation.createdAt == entry.createdAt else { return false }
        guard citation.revision == entry.revision, let excerpt = citation.excerpt else { return true }
        return entry.text.utf8.firstRange(of: excerpt.utf8) != nil
    }

    private static func isValid(_ revision: Int64) -> Bool {
        (1...1_000_000_000).contains(revision)
    }

    /// Whether the date is within the years 1 to 9999.
    private static func isValid(_ date: Date) -> Bool {
        (-62_135_596_800...253_402_300_799).contains(date.timeIntervalSince1970)
    }

    private static func areUnique(_ values: [some Hashable]) -> Bool {
        Set(values).count == values.count
    }
}
