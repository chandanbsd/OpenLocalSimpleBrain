import Foundation

/// A passage of a note with its vector.
struct EmbeddedPassage: Sendable {
    let text: String
    let embedding: NoteEmbedder.Embedding
}

struct IndexCounts: Sendable {
    var total = 0
    var indexed = 0
}

extension JournalStore {
    /// Notes whose vectors are missing or out of date, newest first.
    func unindexedEntryIDs() throws -> [UUID] {
        try database().rows("""
            SELECT e.id FROM entries AS e LEFT JOIN embedded_entries AS x ON x.entry_id = e.id
                AND x.revision = e.revision AND x.source_updated_at = e.updated_at AND x.pipeline = ?
            WHERE x.entry_id IS NULL ORDER BY e.created_at DESC, e.id
            """, NoteEmbedder.pipeline) { try $0.uuid(0) }
    }

    func indexCounts() throws -> IndexCounts {
        try database().firstRow("""
            SELECT count(*), count(x.entry_id) FROM entries AS e LEFT JOIN embedded_entries AS x ON x.entry_id = e.id
                AND x.revision = e.revision AND x.source_updated_at = e.updated_at AND x.pipeline = ?
            """, NoteEmbedder.pipeline) { row in
            IndexCounts(total: Int(row.integer(0)), indexed: Int(row.integer(1)))
        } ?? IndexCounts()
    }

    /// Replaces a note's vectors if the note is still the version that was embedded.
    func index(_ passages: [EmbeddedPassage], for entry: JournalEntry, generation: Int) throws {
        try requireGeneration(generation)
        let database = try database()
        try database.transaction {
            let isCurrent = try database.firstRow(
                "SELECT 1 FROM entries WHERE id = ? AND revision = ? AND updated_at = ?",
                entry.id, entry.revision, entry.updatedAt
            ) { _ in true } ?? false
            guard isCurrent else { return }

            try database.run("DELETE FROM chunks WHERE entry_id = ?", entry.id)
            for (ordinal, passage) in passages.enumerated() {
                try database.run("""
                    INSERT INTO chunks (id, entry_id, revision, ordinal, body, model_id, vector)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """, UUID(), entry.id, entry.revision, ordinal, passage.text, passage.embedding.modelID,
                    passage.embedding.vector.withUnsafeBufferPointer { Data(buffer: $0) })
            }
            try database.run("""
                INSERT OR REPLACE INTO embedded_entries (entry_id, revision, source_updated_at, pipeline, embedded_at)
                VALUES (?, ?, ?, ?, ?)
                """, entry.id, entry.revision, entry.updatedAt, NoteEmbedder.pipeline, Date())
            try Task.checkCancellation()
        }
    }
}
