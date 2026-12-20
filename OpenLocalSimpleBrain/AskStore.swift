import Foundation

struct AskCitation: Codable, Hashable, Sendable {
    let entryID: UUID
    let revision: Int64
    let createdAt: Date
    /// The part of the note, at this revision, that was shown to the model.
    let excerpt: String?

    init(entry: JournalEntry, excerpt: String? = nil) {
        entryID = entry.id
        revision = entry.revision
        createdAt = entry.createdAt
        self.excerpt = excerpt
    }
}

struct AskTurn: Identifiable, Codable, Sendable {
    let id: UUID
    let question: String
    let answer: String
    let createdAt: Date
    let citations: [AskCitation]
    /// The channel this turn belongs to. Nil means General.
    let channelID: UUID?
}

extension JournalStore {
    /// A channel's conversation, oldest first.
    func askHistory(in channel: AskChannel, limit: Int = -1) throws -> [AskTurn] {
        let statement = try database().prepare("""
            SELECT \(Self.turnColumns) FROM (
                SELECT * FROM ask_turns WHERE channel_id IS ?
                ORDER BY created_at DESC, id ASC LIMIT ?
            ) ORDER BY created_at ASC, id DESC
            """)
        try statement.bind(channel.storedID, nullAt: 1)
        try statement.bind(Int64(limit), at: 2)
        var turns: [AskTurn] = []
        while try statement.next() {
            turns.append(try Self.readTurn(statement))
        }
        return turns
    }

    func allAskTurns() throws -> [AskTurn] {
        let statement = try database().prepare("""
            SELECT \(Self.turnColumns) FROM ask_turns ORDER BY created_at, id
            """)
        var turns: [AskTurn] = []
        while try statement.next() {
            turns.append(try Self.readTurn(statement))
        }
        return turns
    }

    /// Up to two recent turns of this channel that are still valid context for a follow-up:
    /// every cited note is unchanged and inside the channel's scope.
    func recentAskContext(in channel: AskChannel) throws -> [AskTurn] {
        let history = try askHistory(in: channel, limit: 5).reversed()
        var eligible: [AskTurn] = []
        for turn in history {
            guard !turn.citations.isEmpty else { continue }
            var usable = true
            for citation in turn.citations {
                let isCurrent = try source(for: citation) != nil
                if !channel.covers(citation.entryID) || !isCurrent {
                    usable = false
                    break
                }
            }
            if usable { eligible.append(turn) }
            if eligible.count == 2 { break }
        }
        return eligible.reversed()
    }

    private static let turnColumns = "id, question, answer, created_at, citations, channel_id"

    private static func readTurn(_ statement: SQLiteStatement) throws -> AskTurn {
        guard let id = try UUID(uuidString: statement.text(at: 0)) else { throw StorageError.corruptRecord }
        return AskTurn(
            id: id,
            question: try statement.text(at: 1),
            answer: try statement.text(at: 2),
            createdAt: Date(timeIntervalSince1970: statement.double(at: 3)),
            citations: try JSONDecoder().decode([AskCitation].self, from: Data(statement.text(at: 4).utf8)),
            channelID: try statement.optionalText(at: 5).flatMap { UUID(uuidString: $0) }
        )
    }

    func source(for citation: AskCitation) throws -> JournalEntry? {
        try source(id: citation.entryID, revision: citation.revision)
    }

    func source(id: UUID, revision: Int64) throws -> JournalEntry? {
        let statement = try database().prepare("""
            SELECT \(Self.entryColumns)
            FROM entries WHERE id = ? AND revision = ?
            """)
        try statement.bind(id.uuidString, at: 1)
        try statement.bind(revision, at: 2)
        guard try statement.next() else { return nil }
        return try Self.readEntry(statement)
    }

    func saveAskTurn(_ turn: AskTurn, evidence: [AskCitation], generation: Int) throws {
        try requireCurrentDataset(generation)
        let database = try database()
        try database.transaction {
            try Task.checkCancellation()
            for reference in evidence where try source(for: reference) == nil {
                throw StorageError.changedEntry
            }
            try Self.insertAskTurn(turn, into: database)
            try Task.checkCancellation()
        }
    }

    static func insertAskTurn(_ turn: AskTurn, into database: SQLiteDatabase) throws {
        let statement = try database.prepare("""
            INSERT INTO ask_turns (id, question, answer, created_at, citations, channel_id)
            VALUES (?, ?, ?, ?, ?, ?)
            """)
        let citations = try JSONEncoder().encode(turn.citations)
        try statement.bind(turn.id.uuidString, at: 1)
        try statement.bind(turn.question, at: 2)
        try statement.bind(turn.answer, at: 3)
        try statement.bind(turn.createdAt.timeIntervalSince1970, at: 4)
        try statement.bind(String(decoding: citations, as: UTF8.self), at: 5)
        try statement.bind(turn.channelID?.uuidString, nullAt: 6)
        _ = try statement.next()
    }

    /// Notes matching any of the phrases, best first, limited to the channel's notes when it has a scope.
    func searchEntries(for phrases: [String], limit: Int = 12, in channel: AskChannel) throws -> [JournalEntry] {
        let terms = Self.searchTerms(in: phrases)
        guard !terms.isEmpty else { return [] }
        let query = terms.map { $0.count >= 3 ? "\"\($0)\"*" : "\"\($0)\"" }.joined(separator: " OR ")
        let statement = try database().prepare("""
            SELECT e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision, e.title, e.tag_id
            FROM (
                SELECT entry_id, min(rank) AS best_rank FROM journal_search
                WHERE journal_search MATCH ?
                  AND (? = 0 OR entry_id IN (SELECT entry_id FROM channel_notes WHERE channel_id = ?))
                GROUP BY entry_id
            ) AS hits JOIN entries AS e ON e.id = hits.entry_id
            ORDER BY hits.best_rank, e.created_at DESC, e.id ASC LIMIT ?
            """)
        try statement.bind(query, at: 1)
        try statement.bind(channel.isScoped ? Int64(1) : 0, at: 2)
        try statement.bind(channel.id.uuidString, at: 3)
        try statement.bind(Int64(limit), at: 4)
        var entries: [JournalEntry] = []
        while try statement.next() {
            try Task.checkCancellation()
            entries.append(try Self.readEntry(statement))
        }
        return entries
    }

    static func searchTerms(in phrases: [String], limit: Int = 16) -> [String] {
        let common: Set<String> = [
            "about", "and", "are", "been", "can", "did", "does", "for", "from", "had", "has",
            "have", "how", "into", "its", "may", "might", "my", "not", "one", "our", "should",
            "that", "the", "their", "them", "then", "there", "these", "they", "this", "those",
            "was", "were", "what", "when", "where", "which", "who", "will", "with", "would", "you", "your"
        ]
        var seen: Set<String> = []
        var result: [String] = []
        for phrase in phrases {
            let text = phrase.lowercased()
            for part in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                let term = String(part)
                // A lone letter is a term only in names such as C#, F# and C++.
                let followedBySymbol = text[part.endIndex...].hasPrefix("#") || text[part.endIndex...].hasPrefix("++")
                guard term.count >= 2 || (term.count == 1 && term.first?.isLetter == true && followedBySymbol),
                      term.utf8.count <= 80, !common.contains(term),
                      seen.insert(term).inserted else { continue }
                result.append(term)
                if result.count == limit { return result }
            }
        }
        return result
    }
}
