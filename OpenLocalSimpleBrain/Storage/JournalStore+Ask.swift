import Foundation

extension JournalStore {
    /// A channel's conversation, oldest first. `limit` keeps only the latest turns.
    func turns(in channel: AskChannel, limit: Int = -1) throws -> [AskTurn] {
        try database().rows("""
            SELECT id, question, answer, created_at, citations, channel_id FROM ask_turns
            WHERE channel_id IS ? ORDER BY created_at DESC, id LIMIT ?
            """, channel.storedID, limit, read: Self.readTurn).reversed()
    }

    func allTurns() throws -> [AskTurn] {
        try database().rows("""
            SELECT id, question, answer, created_at, citations, channel_id FROM ask_turns ORDER BY created_at, id
            """, read: Self.readTurn)
    }

    /// Up to two recent turns of this channel that are still valid context for a follow-up:
    /// every cited note is unchanged and inside the channel's scope.
    func recentContext(in channel: AskChannel) throws -> [AskTurn] {
        try turns(in: channel, limit: 5).filter { turn in
            try !turn.citations.isEmpty && turn.citations.allSatisfy { citation in
                try channel.covers(citation.entryID) && source(for: citation) != nil
            }
        }.suffix(2)
    }

    /// Saves an answer if every note it relied on is still the version the model read.
    func save(_ turn: AskTurn, evidence: [AskCitation], generation: Int) throws {
        try requireGeneration(generation)
        let database = try database()
        try database.transaction {
            guard try evidence.allSatisfy({ try source(for: $0) != nil }) else { throw StorageError.staleRecord }
            try Self.insert(turn, into: database)
            try Task.checkCancellation()
        }
    }

    /// Deletes every question and answer in the channel.
    func clearConversation(in channel: AskChannel) throws {
        try database().run("DELETE FROM ask_turns WHERE channel_id IS ?", channel.storedID)
    }

    static func insert(_ turn: AskTurn, into database: SQLiteDatabase) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let citations = String(decoding: try encoder.encode(turn.citations), as: UTF8.self)
        try database.run("""
            INSERT INTO ask_turns (id, question, answer, created_at, citations, channel_id)
            VALUES (?, ?, ?, ?, ?, ?)
            """, turn.id, turn.question, turn.answer, turn.createdAt, citations, turn.channelID)
    }

    private static func readTurn(_ row: SQLiteRow) throws -> AskTurn {
        AskTurn(
            id: try row.uuid(0), question: try row.text(1), answer: try row.text(2), createdAt: row.date(3),
            citations: try JSONDecoder().decode([AskCitation].self, from: Data(row.text(4).utf8)),
            channelID: try row.optionalUUID(5)
        )
    }
}
