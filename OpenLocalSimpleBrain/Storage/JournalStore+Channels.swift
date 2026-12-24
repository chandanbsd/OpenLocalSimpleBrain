import Foundation

extension JournalStore {
    /// The user's channels, newest first. General is not stored.
    func channels() throws -> [AskChannel] {
        let database = try database()
        let members = try database.rows("SELECT channel_id, entry_id FROM channel_notes ORDER BY rowid") { row in
            (channel: try row.uuid(0), note: try row.uuid(1))
        }
        let notes = Dictionary(grouping: members, by: \.channel).mapValues { $0.map(\.note) }
        return try database.rows(
            "SELECT id, name, created_at, is_scoped FROM channels ORDER BY created_at DESC, id"
        ) { row in
            let id = try row.uuid(0)
            return AskChannel(
                id: id, name: try row.text(1), createdAt: row.date(2),
                noteIDs: row.integer(3) == 1 ? notes[id, default: []] : nil
            )
        }
    }

    func createChannel(name: String, noteIDs: [UUID]?) throws -> AskChannel {
        guard let name = AskChannel.normalized(name) else { throw StorageError.invalidName }
        let channel = AskChannel(id: UUID(), name: name, createdAt: Date(), noteIDs: noteIDs)
        let database = try database()
        try database.transaction { try Self.insert(channel, into: database) }
        return channel
    }

    func update(_ channel: AskChannel, name: String, noteIDs: [UUID]?) throws {
        guard !channel.isGeneral, let name = AskChannel.normalized(name) else { throw StorageError.invalidName }
        let database = try database()
        try database.transaction {
            let changed = try database.run(
                "UPDATE channels SET name = ?, is_scoped = ? WHERE id = ?", name, noteIDs != nil, channel.id
            )
            guard changed == 1 else { throw StorageError.staleRecord }
            try database.run("DELETE FROM channel_notes WHERE channel_id = ?", channel.id)
            try Self.insertMembers(noteIDs ?? [], of: channel.id, into: database)
        }
    }

    /// Deletes the channel and its conversation. Notes are untouched.
    func delete(_ channel: AskChannel) throws {
        guard !channel.isGeneral else { return }
        try database().run("DELETE FROM channels WHERE id = ?", channel.id)
    }

    static func insert(_ channel: AskChannel, into database: SQLiteDatabase) throws {
        try database.run(
            "INSERT INTO channels (id, name, created_at, is_scoped) VALUES (?, ?, ?, ?)",
            channel.id, channel.name, channel.createdAt, channel.isScoped
        )
        try insertMembers(channel.noteIDs ?? [], of: channel.id, into: database)
    }

    private static func insertMembers(_ noteIDs: [UUID], of channelID: UUID, into database: SQLiteDatabase) throws {
        for noteID in noteIDs {
            try database.run("INSERT INTO channel_notes (channel_id, entry_id) VALUES (?, ?)", channelID, noteID)
        }
    }
}
