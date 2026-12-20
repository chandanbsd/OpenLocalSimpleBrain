import Foundation

extension JournalStore {
    func archiveSnapshot() throws -> JournalArchive {
        let database = try database()
        return try database.transaction {
            let totalSize = try database.prepare("""
                SELECT
                    coalesce((SELECT sum(length(CAST(body AS BLOB))) FROM entries), 0) +
                    coalesce((SELECT sum(length(CAST(question AS BLOB)) +
                                         length(CAST(answer AS BLOB)) +
                                         length(CAST(citations AS BLOB))) FROM ask_turns), 0)
                """)
            guard try totalSize.next() else { throw StorageError.corruptRecord }
            guard totalSize.integer(at: 0) <= ArchiveFiles.maximumPayloadBytes else {
                throw ArchiveError.tooLarge
            }
            _ = try totalSize.next()

            return try JournalArchive(
                entries: entries(), history: allAskTurns(), tags: tags(), channels: channels()
            )
        }
    }

    func replaceWithArchive(_ archive: JournalArchive) throws -> Int {
        let database = try database()
        try database.transaction {
            try database.execute("DELETE FROM ask_turns; DELETE FROM channels; DELETE FROM entries; DELETE FROM tags; DELETE FROM journal_search;")
            for tag in archive.tags {
                let insert = try database.prepare("""
                    INSERT INTO tags (id, name, name_key, created_at) VALUES (?, ?, ?, ?)
                    """)
                try insert.bind(tag.id.uuidString, at: 1)
                try insert.bind(tag.name, at: 2)
                try insert.bind(JournalTag.key(for: tag.name), at: 3)
                try insert.bind(tag.createdAt.timeIntervalSince1970, at: 4)
                _ = try insert.next()
            }
            for entry in archive.entries {
                let insert = try database.prepare("""
                    INSERT INTO entries (id, body, created_at, capture_time_zone, updated_at, revision, title, tag_id)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """)
                try Self.bind(entry, to: insert)
                _ = try insert.next()
            }
            for channel in archive.channels {
                let insert = try database.prepare("""
                    INSERT INTO channels (id, name, created_at, is_scoped) VALUES (?, ?, ?, ?)
                    """)
                try insert.bind(channel.id.uuidString, at: 1)
                try insert.bind(channel.name, at: 2)
                try insert.bind(channel.createdAt.timeIntervalSince1970, at: 3)
                try insert.bind(channel.isScoped ? Int64(1) : 0, at: 4)
                _ = try insert.next()
                try Self.replaceMembers(of: channel, in: database)
            }
            for turn in archive.history {
                try Self.insertAskTurn(turn, into: database)
            }
            let violations = try database.prepare("PRAGMA foreign_key_check")
            guard try !violations.next() else { throw ArchiveError.invalidRecords }
            try database.execute("INSERT INTO journal_search(journal_search) VALUES ('integrity-check')")
        }
        datasetGeneration += 1
        return datasetGeneration
    }
}
