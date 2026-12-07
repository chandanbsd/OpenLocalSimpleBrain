import Foundation

extension JournalStore {
    func archiveSnapshot() throws -> JournalArchive {
        let database = try database()
        return try database.transaction {
            let totalSize = try database.prepare("""
                SELECT
                    coalesce((SELECT sum(length(CAST(body AS BLOB))) FROM entries), 0) +
                    coalesce((SELECT sum(length(CAST(body AS BLOB))) FROM memories), 0) +
                    coalesce((SELECT sum(length(CAST(question AS BLOB)) +
                                         length(CAST(answer AS BLOB)) +
                                         length(CAST(citations AS BLOB))) FROM ask_turns), 0)
                """)
            guard try totalSize.next() else { throw StorageError.corruptRecord }
            guard totalSize.integer(at: 0) <= ArchiveFiles.maximumPayloadBytes else {
                throw ArchiveError.tooLarge
            }
            _ = try totalSize.next()

            let memories = try database.prepare("""
                SELECT id, body, created_at, entry_id, source_revision, pipeline_version
                FROM memories ORDER BY id
                """)
            var memoryRecords: [JournalMemory] = []
            while try memories.next() {
                guard let id = try UUID(uuidString: memories.text(at: 0)),
                      let source = try UUID(uuidString: memories.text(at: 3)) else {
                    throw StorageError.corruptRecord
                }
                memoryRecords.append(JournalMemory(
                    id: id, text: try memories.text(at: 1),
                    createdAt: Date(timeIntervalSince1970: memories.double(at: 2)),
                    sourceID: source, sourceRevision: memories.integer(at: 4),
                    pipelineVersion: try memories.text(at: 5)
                ))
            }

            let checkpoints = try database.prepare("""
                SELECT entry_id, revision, processed_at, pipeline_version FROM processing ORDER BY entry_id
                """)
            var processingRecords: [ProcessingCheckpoint] = []
            while try checkpoints.next() {
                guard let id = try UUID(uuidString: checkpoints.text(at: 0)) else {
                    throw StorageError.corruptRecord
                }
                processingRecords.append(ProcessingCheckpoint(
                    entryID: id, revision: checkpoints.integer(at: 1),
                    processedAt: Date(timeIntervalSince1970: checkpoints.double(at: 2)),
                    pipelineVersion: try checkpoints.text(at: 3)
                ))
            }
            return try JournalArchive(
                entries: entries(), memories: memoryRecords,
                processing: processingRecords, history: askHistory()
            )
        }
    }

    func replaceWithArchive(_ archive: JournalArchive) throws -> Int {
        let database = try database()
        try database.transaction {
            try database.execute("DELETE FROM ask_turns; DELETE FROM entries; DELETE FROM journal_search;")
            for entry in archive.entries {
                let insert = try database.prepare("""
                    INSERT INTO entries (id, body, created_at, capture_time_zone, updated_at, revision)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """)
                try Self.bind(entry, to: insert)
                _ = try insert.next()
            }
            for checkpoint in archive.processing {
                let insert = try database.prepare("""
                    INSERT INTO processing (entry_id, revision, processed_at, pipeline_version) VALUES (?, ?, ?, ?)
                    """)
                try insert.bind(checkpoint.entryID.uuidString, at: 1)
                try insert.bind(checkpoint.revision, at: 2)
                try insert.bind(checkpoint.processedAt.timeIntervalSince1970, at: 3)
                try insert.bind(checkpoint.pipelineVersion, at: 4)
                _ = try insert.next()
            }
            for memory in archive.memories {
                let insert = try database.prepare("""
                    INSERT INTO memories (id, body, created_at, entry_id, source_revision, pipeline_version)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """)
                try insert.bind(memory.id.uuidString, at: 1)
                try insert.bind(memory.text, at: 2)
                try insert.bind(memory.createdAt.timeIntervalSince1970, at: 3)
                try insert.bind(memory.sourceID.uuidString, at: 4)
                try insert.bind(memory.sourceRevision, at: 5)
                try insert.bind(memory.pipelineVersion, at: 6)
                _ = try insert.next()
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
