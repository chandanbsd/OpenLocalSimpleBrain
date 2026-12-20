import Foundation

struct JournalTag: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date

    static let maximumNameBytes = 64

    /// The comparison form that makes tag names unique regardless of case and diacritics.
    static func key(for name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The trimmed name, or nil if it is blank or too long.
    static func normalized(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.utf8.count <= maximumNameBytes ? name : nil
    }
}

struct TagSummary: Identifiable, Sendable {
    let tag: JournalTag
    let noteCount: Int

    var id: UUID { tag.id }
}

struct TagContents: Sendable {
    let notes: [JournalEntry]
}

extension JournalStore {
    func tags() throws -> [JournalTag] {
        let statement = try database().prepare("SELECT id, name, created_at FROM tags ORDER BY name_key, id")
        var result: [JournalTag] = []
        while try statement.next() {
            result.append(try Self.readTag(statement))
        }
        return result
    }

    func tagSummaries() throws -> [TagSummary] {
        let statement = try database().prepare("""
            SELECT t.id, t.name, t.created_at, count(e.id)
            FROM tags AS t LEFT JOIN entries AS e ON e.tag_id = t.id
            GROUP BY t.id ORDER BY t.name_key, t.id
            """)
        var result: [TagSummary] = []
        while try statement.next() {
            result.append(TagSummary(tag: try Self.readTag(statement), noteCount: Int(statement.integer(at: 3))))
        }
        return result
    }

    func createTag(named name: String, generation: Int) throws -> JournalTag {
        try requireCurrentDataset(generation)
        guard let name = JournalTag.normalized(name) else { throw StorageError.invalidTagName }
        let tag = JournalTag(id: UUID(), name: name, createdAt: Date())
        let statement = try database().prepare("""
            INSERT INTO tags (id, name, name_key, created_at) VALUES (?, ?, ?, ?)
            ON CONFLICT(name_key) DO NOTHING RETURNING id
            """)
        try statement.bind(tag.id.uuidString, at: 1)
        try statement.bind(tag.name, at: 2)
        try statement.bind(JournalTag.key(for: tag.name), at: 3)
        try statement.bind(tag.createdAt.timeIntervalSince1970, at: 4)
        guard try statement.next() else { throw StorageError.duplicateTag }
        _ = try statement.next()
        return tag
    }

    /// Removes the tag. Its notes stay and become untagged.
    func deleteTag(_ tag: JournalTag, generation: Int) throws {
        try requireCurrentDataset(generation)
        let statement = try database().prepare("DELETE FROM tags WHERE id = ?")
        try statement.bind(tag.id.uuidString, at: 1)
        _ = try statement.next()
    }

    func contents(of tag: JournalTag) throws -> TagContents {
        let database = try database()
        let notes = try database.prepare("""
            SELECT \(Self.entryColumns) FROM entries WHERE tag_id = ?
            ORDER BY created_at DESC, id ASC
            """)
        try notes.bind(tag.id.uuidString, at: 1)
        var entries: [JournalEntry] = []
        while try notes.next() {
            entries.append(try Self.readEntry(notes))
        }
        return TagContents(notes: entries)
    }

    static func readTag(_ statement: SQLiteStatement) throws -> JournalTag {
        guard let id = try UUID(uuidString: statement.text(at: 0)) else { throw StorageError.corruptRecord }
        return JournalTag(
            id: id, name: try statement.text(at: 1),
            createdAt: Date(timeIntervalSince1970: statement.double(at: 2))
        )
    }
}
