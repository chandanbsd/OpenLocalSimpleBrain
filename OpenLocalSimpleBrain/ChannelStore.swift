import Foundation

/// A conversation in Ask. General has no stored row and covers every note.
/// A custom channel either covers every note or is limited to `noteIDs`.
struct AskChannel: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date
    /// The notes this channel is limited to, or nil when it covers every note.
    let noteIDs: [UUID]?

    static let maximumNameBytes = 80
    static let generalID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let general = AskChannel(id: generalID, name: "General", createdAt: .distantPast, noteIDs: nil)

    var isGeneral: Bool { id == Self.generalID }
    var isScoped: Bool { noteIDs != nil }
    /// The stored identifier; General uses NULL.
    var storedID: String? { isGeneral ? nil : id.uuidString }

    /// The trimmed name, or nil if it is blank or too long.
    static func normalized(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.utf8.count <= maximumNameBytes ? name : nil
    }

    func covers(_ entryID: UUID) -> Bool {
        noteIDs?.contains(entryID) ?? true
    }
}

extension JournalStore {
    func channels() throws -> [AskChannel] {
        let database = try database()
        let members = try database.prepare("SELECT channel_id, entry_id FROM channel_notes ORDER BY rowid")
        var notesByChannel: [String: [UUID]] = [:]
        while try members.next() {
            guard let entryID = try UUID(uuidString: members.text(at: 1)) else { throw StorageError.corruptRecord }
            notesByChannel[try members.text(at: 0), default: []].append(entryID)
        }

        let statement = try database.prepare("""
            SELECT id, name, created_at, is_scoped FROM channels ORDER BY created_at DESC, id ASC
            """)
        var result: [AskChannel] = []
        while try statement.next() {
            let storedID = try statement.text(at: 0)
            guard let id = UUID(uuidString: storedID) else { throw StorageError.corruptRecord }
            result.append(AskChannel(
                id: id, name: try statement.text(at: 1),
                createdAt: Date(timeIntervalSince1970: statement.double(at: 2)),
                noteIDs: statement.integer(at: 3) == 1 ? notesByChannel[storedID, default: []] : nil
            ))
        }
        return result
    }

    func createChannel(name: String, noteIDs: [UUID]?, generation: Int) throws -> AskChannel {
        try requireCurrentDataset(generation)
        guard let name = AskChannel.normalized(name) else { throw StorageError.invalidChannelName }
        let channel = AskChannel(id: UUID(), name: name, createdAt: Date(), noteIDs: noteIDs.map(Self.unique))
        let database = try database()
        try database.transaction {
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
        return channel
    }

    func updateChannel(_ channel: AskChannel, name: String, noteIDs: [UUID]?, generation: Int) throws -> AskChannel {
        try requireCurrentDataset(generation)
        guard !channel.isGeneral, let name = AskChannel.normalized(name) else {
            throw StorageError.invalidChannelName
        }
        let updated = AskChannel(
            id: channel.id, name: name, createdAt: channel.createdAt, noteIDs: noteIDs.map(Self.unique)
        )
        let database = try database()
        try database.transaction {
            let update = try database.prepare("UPDATE channels SET name = ?, is_scoped = ? WHERE id = ? RETURNING id")
            try update.bind(updated.name, at: 1)
            try update.bind(updated.isScoped ? Int64(1) : 0, at: 2)
            try update.bind(updated.id.uuidString, at: 3)
            guard try update.next() else { throw StorageError.changedEntry }
            _ = try update.next()
            try Self.replaceMembers(of: updated, in: database)
        }
        return updated
    }

    /// Deletes the channel and its conversation. Notes are untouched.
    func deleteChannel(_ channel: AskChannel, generation: Int) throws {
        try requireCurrentDataset(generation)
        guard !channel.isGeneral else { return }
        let statement = try database().prepare("DELETE FROM channels WHERE id = ?")
        try statement.bind(channel.id.uuidString, at: 1)
        _ = try statement.next()
    }

    /// The channel's notes, newest first, for filling out a limited channel's evidence.
    func scopedEntries(in channel: AskChannel, limit: Int) throws -> [JournalEntry] {
        guard channel.isScoped else { return [] }
        let statement = try database().prepare("""
            SELECT e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision, e.title, e.tag_id
            FROM entries AS e JOIN channel_notes AS c ON c.entry_id = e.id
            WHERE c.channel_id = ? ORDER BY e.created_at DESC, e.id ASC LIMIT ?
            """)
        try statement.bind(channel.id.uuidString, at: 1)
        try statement.bind(Int64(limit), at: 2)
        var entries: [JournalEntry] = []
        while try statement.next() {
            entries.append(try Self.readEntry(statement))
        }
        return entries
    }

    func entry(id: UUID) throws -> JournalEntry? {
        let statement = try database().prepare("SELECT \(Self.entryColumns) FROM entries WHERE id = ?")
        try statement.bind(id.uuidString, at: 1)
        guard try statement.next() else { return nil }
        return try Self.readEntry(statement)
    }

    static func replaceMembers(of channel: AskChannel, in database: SQLiteDatabase) throws {
        let remove = try database.prepare("DELETE FROM channel_notes WHERE channel_id = ?")
        try remove.bind(channel.id.uuidString, at: 1)
        _ = try remove.next()
        for entryID in channel.noteIDs ?? [] {
            let insert = try database.prepare("INSERT INTO channel_notes (channel_id, entry_id) VALUES (?, ?)")
            try insert.bind(channel.id.uuidString, at: 1)
            try insert.bind(entryID.uuidString, at: 2)
            _ = try insert.next()
        }
    }

    private static func unique(_ ids: [UUID]) -> [UUID] {
        var seen: Set<UUID> = []
        return ids.filter { seen.insert($0).inserted }
    }
}
