import Foundation

extension JournalStore {
    func tags() throws -> [JournalTag] {
        try database().rows("SELECT id, name, created_at FROM tags ORDER BY name_key, id") { row in
            JournalTag(id: try row.uuid(0), name: try row.text(1), createdAt: row.date(2))
        }
    }

    func createTag(named name: String) throws -> JournalTag {
        guard let name = JournalTag.normalized(name) else { throw StorageError.invalidName }
        let database = try database()
        let tag = JournalTag(id: UUID(), name: name, createdAt: Date())
        try Self.requireUnusedName(name, for: tag.id, in: database)
        try Self.insert(tag, into: database)
        return tag
    }

    func rename(_ tag: JournalTag, to name: String) throws {
        guard let name = JournalTag.normalized(name) else { throw StorageError.invalidName }
        let database = try database()
        try Self.requireUnusedName(name, for: tag.id, in: database)
        let changed = try database.run(
            "UPDATE tags SET name = ?, name_key = ? WHERE id = ?", name, JournalTag.key(for: name), tag.id
        )
        guard changed == 1 else { throw StorageError.staleRecord }
    }

    /// Removes the tag. Its notes stay and become untagged.
    func delete(_ tag: JournalTag) throws {
        try database().run("DELETE FROM tags WHERE id = ?", tag.id)
    }

    static func insert(_ tag: JournalTag, into database: SQLiteDatabase) throws {
        try database.run(
            "INSERT INTO tags (id, name, name_key, created_at) VALUES (?, ?, ?, ?)",
            tag.id, tag.name, JournalTag.key(for: tag.name), tag.createdAt
        )
    }

    private static func requireUnusedName(_ name: String, for id: UUID, in database: SQLiteDatabase) throws {
        let holder = try database.firstRow(
            "SELECT id FROM tags WHERE name_key = ? AND id != ?", JournalTag.key(for: name), id
        ) { try $0.uuid(0) }
        guard holder == nil else { throw StorageError.duplicateTag }
    }
}
