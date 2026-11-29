import Foundation

struct AskCitation: Codable, Hashable, Sendable {
    let entryID: UUID
    let revision: Int64
    let createdAt: Date

    init(entry: JournalEntry) {
        entryID = entry.id
        revision = entry.revision
        createdAt = entry.createdAt
    }
}

struct AskTurn: Identifiable, Codable, Sendable {
    let id: UUID
    let question: String
    let answer: String
    let createdAt: Date
    let citations: [AskCitation]
}

extension JournalStore {
    func askHistory(limit: Int = -1) throws -> [AskTurn] {
        let statement = try database().prepare("""
            SELECT id, question, answer, created_at, citations
            FROM ask_turns ORDER BY created_at DESC, id ASC LIMIT ?
            """)
        try statement.bind(Int64(limit), at: 1)
        var turns: [AskTurn] = []
        while try statement.next() {
            guard let id = try UUID(uuidString: statement.text(at: 0)) else {
                throw StorageError.corruptRecord
            }
            turns.append(AskTurn(
                id: id,
                question: try statement.text(at: 1),
                answer: try statement.text(at: 2),
                createdAt: Date(timeIntervalSince1970: statement.double(at: 3)),
                citations: try JSONDecoder().decode(
                    [AskCitation].self, from: Data(statement.text(at: 4).utf8)
                )
            ))
        }
        return turns
    }

    func recentAskContext() throws -> [AskTurn] {
        let history = try askHistory(limit: 5)
        var eligible: [AskTurn] = []
        for turn in history {
            guard !turn.citations.isEmpty else { continue }
            var sameSources = true
            for citation in turn.citations where try source(for: citation) == nil {
                sameSources = false
                break
            }
            if sameSources { eligible.append(turn) }
            if eligible.count == 2 { break }
        }
        return eligible.reversed()
    }

    func source(for citation: AskCitation) throws -> JournalEntry? {
        try source(id: citation.entryID, revision: citation.revision)
    }

    func source(id: UUID, revision: Int64) throws -> JournalEntry? {
        let statement = try database().prepare("""
            SELECT id, body, created_at, capture_time_zone, updated_at, revision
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
            INSERT INTO ask_turns (id, question, answer, created_at, citations)
            VALUES (?, ?, ?, ?, ?)
            """)
        let citations = try JSONEncoder().encode(turn.citations)
        try statement.bind(turn.id.uuidString, at: 1)
        try statement.bind(turn.question, at: 2)
        try statement.bind(turn.answer, at: 3)
        try statement.bind(turn.createdAt.timeIntervalSince1970, at: 4)
        try statement.bind(String(decoding: citations, as: UTF8.self), at: 5)
        _ = try statement.next()
    }

    func searchEntries(for phrases: [String], limit: Int = 12) throws -> [JournalEntry] {
        let terms = Self.searchTerms(in: phrases)
        guard !terms.isEmpty else { return [] }
        let query = terms.map { "\"\($0)\"*" }.joined(separator: " OR ")
        let statement = try database().prepare("""
            SELECT e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision
            FROM journal_search JOIN entries AS e ON e.id = journal_search.entry_id
            WHERE journal_search MATCH ?
            ORDER BY journal_search.rank, e.created_at DESC, e.id ASC
            LIMIT ?
            """)
        try statement.bind(query, at: 1)
        try statement.bind(Int64(limit * 4), at: 2)
        var entries: [JournalEntry] = []
        var seen: Set<UUID> = []
        while entries.count < limit, try statement.next() {
            let entry = try Self.readEntry(statement)
            if seen.insert(entry.id).inserted { entries.append(entry) }
        }
        return entries
    }

    func neighboringEntries(for anchors: [JournalEntry]) throws -> [JournalEntry] {
        guard let first = anchors.map(\.createdAt).min(),
              let last = anchors.map(\.createdAt).max() else { return [] }
        let oneWeek: TimeInterval = 7 * 24 * 60 * 60
        let minimum = max(first, last.addingTimeInterval(-oneWeek))
        let statement = try database().prepare("""
            SELECT id, body, created_at, capture_time_zone, updated_at, revision
            FROM entries WHERE created_at BETWEEN ? AND ?
            ORDER BY created_at, id LIMIT 20
            """)
        try statement.bind(minimum.timeIntervalSince1970, at: 1)
        try statement.bind(last.timeIntervalSince1970, at: 2)
        let anchorIDs = Set(anchors.map(\.id))
        var entries: [JournalEntry] = []
        while entries.count < 2, try statement.next() {
            let entry = try Self.readEntry(statement)
            if !anchorIDs.contains(entry.id) { entries.append(entry) }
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
            for part in phrase.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
                let term = String(part)
                guard term.count >= 2, term.utf8.count <= 80, !common.contains(term),
                      seen.insert(term).inserted else { continue }
                result.append(term)
                if result.count == limit { return result }
            }
        }
        return result
    }
}
