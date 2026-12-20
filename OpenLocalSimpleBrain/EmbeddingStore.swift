import Accelerate
import Foundation

struct EmbeddedChunk: Sendable {
    let text: String
    let modelID: String
    let vector: [Float]
}

/// The best-matching passage of one note for a question.
struct VectorMatch: Sendable {
    let entryID: UUID
    let passage: String
    let score: Float
}

struct EmbeddingCounts: Sendable {
    var total = 0
    var indexed = 0
}

extension JournalStore {
    private static let entryColumnsPrefixed = "e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision, e.title, e.tag_id"

    /// Notes whose vectors are missing or out of date, newest first.
    func entriesNeedingEmbedding(limit: Int) throws -> [JournalEntry] {
        let statement = try database().prepare("""
            SELECT \(Self.entryColumnsPrefixed) FROM entries AS e
            LEFT JOIN embedded_entries AS x ON x.entry_id = e.id
            WHERE x.entry_id IS NULL OR x.revision != e.revision
               OR x.source_updated_at != e.updated_at OR x.pipeline != ?
            ORDER BY e.created_at DESC, e.id ASC LIMIT ?
            """)
        try statement.bind(NoteEmbedder.pipeline, at: 1)
        try statement.bind(Int64(limit), at: 2)
        var entries: [JournalEntry] = []
        while try statement.next() {
            entries.append(try Self.readEntry(statement))
        }
        return entries
    }

    func embeddingCounts() throws -> EmbeddingCounts {
        let statement = try database().prepare("""
            SELECT count(*), count(x.entry_id) FROM entries AS e
            LEFT JOIN embedded_entries AS x ON x.entry_id = e.id AND x.revision = e.revision
                AND x.source_updated_at = e.updated_at AND x.pipeline = ?
            """)
        try statement.bind(NoteEmbedder.pipeline, at: 1)
        guard try statement.next() else { throw StorageError.corruptRecord }
        return EmbeddingCounts(total: Int(statement.integer(at: 0)), indexed: Int(statement.integer(at: 1)))
    }

    /// Replaces a note's vectors if the note is still the version that was embedded.
    func commitEmbeddings(_ chunks: [EmbeddedChunk], for entry: JournalEntry, generation: Int) throws -> Bool {
        try requireCurrentDataset(generation)
        let database = try database()
        return try database.transaction {
            try Task.checkCancellation()
            let current = try database.prepare("SELECT 1 FROM entries WHERE id = ? AND revision = ? AND updated_at = ?")
            try current.bind(entry.id.uuidString, at: 1)
            try current.bind(entry.revision, at: 2)
            try current.bind(entry.updatedAt.timeIntervalSince1970, at: 3)
            guard try current.next() else { return false }

            let remove = try database.prepare("DELETE FROM chunks WHERE entry_id = ?")
            try remove.bind(entry.id.uuidString, at: 1)
            _ = try remove.next()

            for (ordinal, chunk) in chunks.enumerated() {
                let insert = try database.prepare("""
                    INSERT INTO chunks (id, entry_id, revision, ordinal, body, model_id, vector)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """)
                try insert.bind(UUID().uuidString, at: 1)
                try insert.bind(entry.id.uuidString, at: 2)
                try insert.bind(entry.revision, at: 3)
                try insert.bind(Int64(ordinal), at: 4)
                try insert.bind(chunk.text, at: 5)
                try insert.bind(chunk.modelID, at: 6)
                let vectorData = chunk.vector.withUnsafeBufferPointer { Data(buffer: $0) }
                try insert.bind(vectorData, at: 7)
                _ = try insert.next()
            }

            let state = try database.prepare("""
                INSERT INTO embedded_entries (entry_id, revision, source_updated_at, pipeline, embedded_at)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(entry_id) DO UPDATE SET
                    revision = excluded.revision, source_updated_at = excluded.source_updated_at,
                    pipeline = excluded.pipeline, embedded_at = excluded.embedded_at
                """)
            try state.bind(entry.id.uuidString, at: 1)
            try state.bind(entry.revision, at: 2)
            try state.bind(entry.updatedAt.timeIntervalSince1970, at: 3)
            try state.bind(NoteEmbedder.pipeline, at: 4)
            try state.bind(Date().timeIntervalSince1970, at: 5)
            _ = try state.next()
            try Task.checkCancellation()
            return true
        }
    }

    /// Notes ranked by the similarity of their best passage to the query vector. Vectors are centred on the
    /// mean of all current vectors first, which removes the shared direction that makes unrelated notes look alike.
    func vectorMatches(
        for query: [Float], modelID: String, in channel: AskChannel, limit: Int
    ) throws -> [VectorMatch] {
        let statement = try database().prepare("""
            SELECT c.entry_id, c.body, c.vector FROM chunks AS c
            JOIN embedded_entries AS x ON x.entry_id = c.entry_id
            JOIN entries AS e ON e.id = c.entry_id
            WHERE c.model_id = ? AND c.revision = e.revision AND x.revision = e.revision
              AND x.source_updated_at = e.updated_at AND x.pipeline = ?
              AND (? = 0 OR c.entry_id IN (SELECT entry_id FROM channel_notes WHERE channel_id = ?))
            """)
        try statement.bind(modelID, at: 1)
        try statement.bind(NoteEmbedder.pipeline, at: 2)
        try statement.bind(channel.isScoped ? Int64(1) : 0, at: 3)
        try statement.bind(channel.id.uuidString, at: 4)

        var ids: [UUID] = []
        var passages: [String] = []
        var vectors: [[Float]] = []
        while try statement.next() {
            try Task.checkCancellation()
            guard let id = try UUID(uuidString: statement.text(at: 0)) else { throw StorageError.corruptRecord }
            let data = try statement.blob(at: 2)
            guard data.count == query.count * MemoryLayout<Float>.size else { continue }
            ids.append(id)
            passages.append(try statement.text(at: 1))
            vectors.append(data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) })
        }
        guard !vectors.isEmpty else { return [] }

        var mean = [Float](repeating: 0, count: query.count)
        for vector in vectors { vDSP.add(mean, vector, result: &mean) }
        mean = vDSP.divide(mean, Float(vectors.count))
        let centeredQuery = vDSP.subtract(query, mean)

        var best: [UUID: VectorMatch] = [:]
        for index in vectors.indices {
            let centered = vDSP.subtract(vectors[index], mean)
            let score = Self.cosine(centeredQuery, centered)
            if best[ids[index]].map({ score > $0.score }) ?? true {
                best[ids[index]] = VectorMatch(entryID: ids[index], passage: passages[index], score: score)
            }
        }
        return Array(best.values.sorted { $0.score > $1.score }.prefix(limit))
    }

    /// The channel's most recent notes, used to fill out a short candidate list.
    func recentEntries(in channel: AskChannel, limit: Int) throws -> [JournalEntry] {
        if channel.isScoped { return try scopedEntries(in: channel, limit: limit) }
        let statement = try database().prepare("""
            SELECT \(Self.entryColumns) FROM entries ORDER BY created_at DESC, id ASC LIMIT ?
            """)
        try statement.bind(Int64(limit), at: 1)
        var entries: [JournalEntry] = []
        while try statement.next() {
            entries.append(try Self.readEntry(statement))
        }
        return entries
    }

    private static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        let denominator = (vDSP.sumOfSquares(a) * vDSP.sumOfSquares(b)).squareRoot()
        return denominator > 0 ? vDSP.dot(a, b) / denominator : 0
    }
}
