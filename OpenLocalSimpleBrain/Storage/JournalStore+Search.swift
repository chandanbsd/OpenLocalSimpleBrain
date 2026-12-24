import Accelerate
import Foundation

/// The best-matching passage of one note for a question.
struct VectorMatch: Sendable {
    let entryID: UUID
    let passage: String
}

extension JournalStore {
    /// Notes containing any of the terms, best first, limited to the notes the channel covers.
    /// A match in the title counts for more than one in the text.
    func keywordMatches(for terms: [String], in channel: AskChannel, limit: Int) throws -> [JournalEntry] {
        guard !terms.isEmpty else { return [] }
        return try database().rows("""
            SELECT \(Self.entryColumns) FROM note_search JOIN entries AS e ON e.rowid = note_search.rowid
            WHERE note_search MATCH ?
              AND (NOT ? OR e.id IN (SELECT entry_id FROM channel_notes WHERE channel_id = ?))
            ORDER BY bm25(note_search, 4.0, 1.0), e.created_at DESC, e.id LIMIT ?
            """, SearchTerms.keywordQuery(for: terms), channel.isScoped, channel.id, limit) { row in
            try Task.checkCancellation()
            return try Self.readEntry(row)
        }
    }

    /// Notes ranked by how similar their best passage is to the query. Vectors are centred on the mean of
    /// all current vectors first, which removes the shared direction that makes unrelated notes look alike.
    func vectorMatches(
        for query: NoteEmbedder.Embedding, in channel: AskChannel, limit: Int
    ) throws -> [VectorMatch] {
        let database = try database()
        let dimension = query.vector.count
        var vectors: [Float] = []
        let passages = try database.rows("""
            SELECT c.id, c.entry_id, c.vector FROM chunks AS c
            JOIN embedded_entries AS x ON x.entry_id = c.entry_id
            JOIN entries AS e ON e.id = c.entry_id
            WHERE c.model_id = ? AND c.revision = e.revision AND x.revision = e.revision
              AND x.source_updated_at = e.updated_at AND x.pipeline = ? AND length(c.vector) = ?
              AND (NOT ? OR c.entry_id IN (SELECT entry_id FROM channel_notes WHERE channel_id = ?))
            """, query.modelID, NoteEmbedder.pipeline, dimension * MemoryLayout<Float>.size,
            channel.isScoped, channel.id) { row in
            try Task.checkCancellation()
            try row.data(2).withUnsafeBytes { vectors.append(contentsOf: $0.bindMemory(to: Float.self)) }
            return (id: try row.uuid(0), entryID: try row.uuid(1))
        }
        guard !passages.isEmpty else { return [] }

        func vector(_ index: Int) -> ArraySlice<Float> {
            vectors[index * dimension..<(index + 1) * dimension]
        }
        var mean = [Float](repeating: 0, count: dimension)
        for index in passages.indices { vDSP.add(mean, vector(index), result: &mean) }
        vDSP.divide(mean, Float(passages.count), result: &mean)
        let centeredQuery = vDSP.subtract(query.vector, mean)

        var best: [UUID: (passage: UUID, score: Float)] = [:]
        for (index, passage) in passages.enumerated() {
            let score = Self.cosine(centeredQuery, vDSP.subtract(vector(index), mean))
            if score > best[passage.entryID]?.score ?? -.infinity { best[passage.entryID] = (passage.id, score) }
        }
        return try best.sorted { $0.value.score > $1.value.score }.prefix(limit).compactMap { entryID, match in
            try database.firstRow("SELECT body FROM chunks WHERE id = ?", match.passage) { row in
                VectorMatch(entryID: entryID, passage: try row.text(0))
            }
        }
    }

    private static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        let denominator = (vDSP.sumOfSquares(a) * vDSP.sumOfSquares(b)).squareRoot()
        return denominator > 0 ? vDSP.dot(a, b) / denominator : 0
    }
}
