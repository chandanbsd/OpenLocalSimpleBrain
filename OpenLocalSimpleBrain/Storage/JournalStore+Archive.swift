import Foundation

extension JournalStore {
    func archive() throws -> JournalArchive {
        let database = try database()
        let size = try database.firstRow("""
            SELECT coalesce((SELECT sum(length(CAST(body AS BLOB))) FROM entries), 0)
                 + coalesce((SELECT sum(length(CAST(question AS BLOB)) + length(CAST(answer AS BLOB))
                                        + length(CAST(citations AS BLOB))) FROM ask_turns), 0)
            """) { $0.integer(0) } ?? 0
        guard size <= ArchiveFiles.maximumPayloadBytes else { throw ArchiveError.tooLarge }
        return try JournalArchive(entries: entries(), history: allTurns(), tags: tags(), channels: channels())
    }

    /// Replaces the whole journal with a validated archive, or changes nothing if any part fails.
    func replace(with archive: JournalArchive) throws {
        let database = try database()
        try database.transaction {
            try database.execute("""
                DELETE FROM note_draft;
                DELETE FROM ask_turns;
                DELETE FROM channels;
                DELETE FROM entries;
                DELETE FROM tags;
                """)
            for tag in archive.tags { try Self.insert(tag, into: database) }
            for entry in archive.entries { try Self.insert(entry, into: database) }
            for channel in archive.channels { try Self.insert(channel, into: database) }
            for turn in archive.history { try Self.insert(turn, into: database) }
            let hasViolations = try database.firstRow("PRAGMA foreign_key_check") { _ in true } ?? false
            guard !hasViolations else { throw ArchiveError.invalidRecords }
            // Rank 1 also compares the index with the notes it was built from.
            try database.execute("INSERT INTO note_search(note_search, rank) VALUES ('integrity-check', 1)")
        }
        generation += 1
    }
}
