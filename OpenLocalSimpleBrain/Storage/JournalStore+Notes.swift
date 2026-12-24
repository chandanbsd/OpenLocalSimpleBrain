import Foundation

/// Everything the note lists show, read in one step.
struct LibrarySnapshot: Sendable {
    let entries: [JournalEntry]
    let tags: [JournalTag]
    let draft: NoteDraft?
}

extension JournalStore {
    /// The columns `readEntry` expects, from a query that names the table `e`.
    static let entryColumns = """
        e.id, e.body, e.created_at, e.capture_time_zone, e.updated_at, e.revision, e.title, e.tag_id
        """

    func librarySnapshot() throws -> LibrarySnapshot {
        try LibrarySnapshot(entries: entries(), tags: tags(), draft: draft())
    }

    /// Every note, newest first.
    func entries() throws -> [JournalEntry] {
        try database().rows(
            "SELECT \(Self.entryColumns) FROM entries AS e ORDER BY e.created_at DESC, e.id", read: Self.readEntry
        )
    }

    func entry(id: UUID) throws -> JournalEntry? {
        try database().firstRow(
            "SELECT \(Self.entryColumns) FROM entries AS e WHERE e.id = ?", id, read: Self.readEntry
        )
    }

    /// The cited note, or nil if it was deleted or its text has changed since.
    func source(for citation: AskCitation) throws -> JournalEntry? {
        try entry(id: citation.entryID).flatMap { $0.revision == citation.revision ? $0 : nil }
    }

    /// The most recent notes a channel covers.
    func recentEntries(in channel: AskChannel, limit: Int) throws -> [JournalEntry] {
        try database().rows("""
            SELECT \(Self.entryColumns) FROM entries AS e
            WHERE NOT ? OR e.id IN (SELECT entry_id FROM channel_notes WHERE channel_id = ?)
            ORDER BY e.created_at DESC, e.id LIMIT ?
            """, channel.isScoped, channel.id, limit, read: Self.readEntry)
    }

    /// Saves a new note, or changes to `entry`, and clears the editor's draft in the same step.
    /// Only a change to the text starts a new revision, which outdates the note's search vectors and
    /// the sources of earlier Ask answers.
    func save(_ content: NoteContent, to entry: JournalEntry?) throws -> JournalEntry {
        guard !content.isEmpty else { throw StorageError.emptyNote }
        let title = content.normalizedTitle
        guard (title?.utf8.count ?? 0) <= JournalEntry.maximumTitleBytes else { throw StorageError.titleTooLong }

        let database = try database()
        let id = entry?.id ?? UUID()
        let now = Date()
        try database.transaction {
            if let entry {
                let textChanged = !content.text.utf8.elementsEqual(entry.text.utf8)
                let changed = try database.run("""
                    UPDATE entries SET body = ?, title = ?, tag_id = ?, updated_at = ?, revision = revision + ?
                    WHERE id = ? AND revision = ? AND updated_at = ?
                    """, content.text, title, content.tagID, now, textChanged, id, entry.revision, entry.updatedAt)
                guard changed == 1 else { throw StorageError.staleRecord }
            } else {
                try Self.insert(JournalEntry(
                    id: id, text: content.text, createdAt: now, captureTimeZone: TimeZone.current.identifier,
                    updatedAt: now, revision: 1, title: title, tagID: content.tagID
                ), into: database)
            }
            try database.run("DELETE FROM note_draft")
        }
        guard let saved = try self.entry(id: id) else { throw StorageError.corruptRecord }
        return saved
    }

    /// Deletes a note. Its vectors, its draft and its place in channels go with it.
    func delete(_ entry: JournalEntry) throws {
        let deleted = try database().run(
            "DELETE FROM entries WHERE id = ? AND revision = ?", entry.id, entry.revision
        )
        guard deleted == 1 else { throw StorageError.staleRecord }
    }

    // MARK: Draft

    func draft() throws -> NoteDraft? {
        try database().firstRow("SELECT entry_id, title, body, tag_id FROM note_draft") { row in
            NoteDraft(
                entryID: try row.optionalUUID(0),
                content: NoteContent(title: try row.text(1), text: try row.text(2), tagID: try row.optionalUUID(3))
            )
        }
    }

    /// Replaces the stored draft. Nil removes it.
    func setDraft(_ draft: NoteDraft?) throws {
        let database = try database()
        guard let draft else {
            try database.run("DELETE FROM note_draft")
            return
        }
        try database.run(
            "INSERT OR REPLACE INTO note_draft (id, entry_id, title, body, tag_id) VALUES (1, ?, ?, ?, ?)",
            draft.entryID, draft.content.title, draft.content.text, draft.content.tagID
        )
    }

    // MARK: Records

    static func readEntry(_ row: SQLiteRow) throws -> JournalEntry {
        JournalEntry(
            id: try row.uuid(0), text: try row.text(1), createdAt: row.date(2), captureTimeZone: try row.text(3),
            updatedAt: row.date(4), revision: row.integer(5), title: try row.optionalText(6),
            tagID: try row.optionalUUID(7)
        )
    }

    static func insert(_ entry: JournalEntry, into database: SQLiteDatabase) throws {
        try database.run("""
            INSERT INTO entries (id, body, created_at, capture_time_zone, updated_at, revision, title, tag_id)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, entry.id, entry.text, entry.createdAt, entry.captureTimeZone, entry.updatedAt, entry.revision,
            entry.title, entry.tagID)
    }
}
