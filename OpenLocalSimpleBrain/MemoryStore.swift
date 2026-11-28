import Foundation

struct JournalMemory: Identifiable, Codable, Sendable {
    let id: UUID
    let text: String
    let createdAt: Date
    let sourceID: UUID
    let sourceRevision: Int64
    let pipelineVersion: String
}

struct MemoryRecord: Identifiable, Sendable {
    let memory: JournalMemory
    let source: JournalEntry

    var id: UUID { memory.id }
    var isStale: Bool { memory.sourceRevision != source.revision }
}

struct MemorySnapshot: Sendable {
    var records: [MemoryRecord] = []
    var pendingCount = 0
}

extension JournalStore {
    func memorySnapshot() throws -> MemorySnapshot {
        let database = try database()
        let count = try database.prepare("""
            SELECT count(*) FROM entries AS e
            LEFT JOIN processing AS p ON p.entry_id = e.id AND p.revision = e.revision
            WHERE p.entry_id IS NULL
            """)
        guard try count.next() else { throw StorageError.corruptRecord }
        let pendingCount = Int(count.integer(at: 0))

        let statement = try database.prepare("""
            SELECT e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision,
                   m.id, m.body, m.created_at, m.source_revision, m.pipeline_version
            FROM memories AS m JOIN entries AS e ON e.id = m.entry_id
            ORDER BY m.created_at DESC, m.id ASC
            """)
        var records: [MemoryRecord] = []
        while try statement.next() {
            let source = try Self.readEntry(statement)
            guard let id = try UUID(uuidString: statement.text(at: 6)) else {
                throw StorageError.corruptRecord
            }
            let memory = JournalMemory(
                id: id, text: try statement.text(at: 7),
                createdAt: Date(timeIntervalSince1970: statement.double(at: 8)),
                sourceID: source.id, sourceRevision: statement.integer(at: 9),
                pipelineVersion: try statement.text(at: 10)
            )
            records.append(MemoryRecord(memory: memory, source: source))
        }
        return MemorySnapshot(records: records, pendingCount: pendingCount)
    }

    func pendingEntries(limit: Int) throws -> [JournalEntry] {
        let statement = try database().prepare("""
            SELECT e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision
            FROM entries AS e
            LEFT JOIN processing AS p ON p.entry_id = e.id AND p.revision = e.revision
            WHERE p.entry_id IS NULL
            ORDER BY e.created_at ASC, e.id ASC
            LIMIT ?
            """)
        try statement.bind(Int64(limit), at: 1)
        var entries: [JournalEntry] = []
        while try statement.next() {
            entries.append(try Self.readEntry(statement))
        }
        return entries
    }

    func commitMemories(
        _ texts: [String], for entry: JournalEntry, pipeline: String, generation: Int
    ) throws -> Bool {
        try requireCurrentDataset(generation)
        let database = try database()
        return try database.transaction {
            try Task.checkCancellation()
            let current = try database.prepare("""
                SELECT 1 FROM entries AS e
                LEFT JOIN processing AS p ON p.entry_id = e.id AND p.revision = e.revision
                WHERE e.id = ? AND e.revision = ? AND p.entry_id IS NULL
                """)
            try current.bind(entry.id.uuidString, at: 1)
            try current.bind(entry.revision, at: 2)
            guard try current.next() else { return false }

            let remove = try database.prepare("DELETE FROM memories WHERE entry_id = ?")
            try remove.bind(entry.id.uuidString, at: 1)
            _ = try remove.next()

            let now = Date().timeIntervalSince1970
            for text in texts {
                let insert = try database.prepare("""
                    INSERT INTO memories (id, body, created_at, entry_id, source_revision, pipeline_version)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """)
                try insert.bind(UUID().uuidString, at: 1)
                try insert.bind(text, at: 2)
                try insert.bind(now, at: 3)
                try insert.bind(entry.id.uuidString, at: 4)
                try insert.bind(entry.revision, at: 5)
                try insert.bind(pipeline, at: 6)
                _ = try insert.next()
            }

            let checkpoint = try database.prepare("""
                INSERT INTO processing (entry_id, revision, processed_at, pipeline_version)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(entry_id) DO UPDATE SET
                    revision = excluded.revision,
                    processed_at = excluded.processed_at,
                    pipeline_version = excluded.pipeline_version
                """)
            try checkpoint.bind(entry.id.uuidString, at: 1)
            try checkpoint.bind(entry.revision, at: 2)
            try checkpoint.bind(now, at: 3)
            try checkpoint.bind(pipeline, at: 4)
            _ = try checkpoint.next()
            try Task.checkCancellation()
            return true
        }
    }
}
