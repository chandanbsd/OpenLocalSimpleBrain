import Foundation

struct JournalEntry: Identifiable, Codable, Sendable {
    let id: UUID
    let text: String
    let createdAt: Date
    let captureTimeZone: String
    let updatedAt: Date
    let revision: Int64
    let title: String?
    let tagID: UUID?

    static let maximumTitleBytes = 512

    /// What lists show for the note: its title, else the start of its text.
    var headline: String {
        title ?? String(text.prefix(120)).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
    }
}

actor JournalStore {
    private let directoryName: String
    private var connection: SQLiteDatabase?
    var datasetGeneration = 0
    static let entryColumns = "id, body, created_at, capture_time_zone, updated_at, revision, title, tag_id"

    init(directoryName: String = "Journal") {
        self.directoryName = directoryName
    }

    func entries() throws -> [JournalEntry] {
        let statement = try database().prepare("""
            SELECT \(Self.entryColumns)
            FROM entries
            ORDER BY created_at DESC, id ASC
            """)
        var result: [JournalEntry] = []
        while try statement.next() {
            result.append(try Self.readEntry(statement))
        }
        return result
    }

    func addEntry(text: String, title: String?, tagID: UUID?, generation: Int) throws -> JournalEntry {
        try requireCurrentDataset(generation)
        let title = try Self.validate(text: text, title: title)
        let now = Date()
        let entry = JournalEntry(
            id: UUID(), text: text, createdAt: now, captureTimeZone: TimeZone.current.identifier,
            updatedAt: now, revision: 1, title: title, tagID: tagID
        )
        let statement = try database().prepare("""
            INSERT INTO entries (id, body, created_at, capture_time_zone, updated_at, revision, title, tag_id)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """)
        try Self.bind(entry, to: statement)
        _ = try statement.next()
        return entry
    }

    /// Saves a note. Only a change to the text starts a new revision, which invalidates its search vectors
    /// and the sources of earlier Ask answers. A title or tag change keeps the revision.
    func editEntry(
        _ entry: JournalEntry, text: String, title: String?, tagID: UUID?, generation: Int
    ) throws -> JournalEntry {
        try requireCurrentDataset(generation)
        let title = try Self.validate(text: text, title: title)
        let textChanged = !text.utf8.elementsEqual(entry.text.utf8)
        let statement = try database().prepare(textChanged ? """
            UPDATE entries SET body = ?, title = ?, tag_id = ?, updated_at = ?, revision = revision + 1
            WHERE id = ? AND revision = ?
            RETURNING \(Self.entryColumns)
            """ : """
            UPDATE entries SET title = ?, tag_id = ?, updated_at = ?
            WHERE id = ? AND revision = ?
            RETURNING \(Self.entryColumns)
            """)
        var index: Int32 = 1
        func next() -> Int32 { defer { index += 1 }; return index }
        if textChanged { try statement.bind(text, at: next()) }
        try statement.bind(title, nullAt: next())
        try statement.bind(tagID?.uuidString, nullAt: next())
        try statement.bind(Date().timeIntervalSince1970, at: next())
        try statement.bind(entry.id.uuidString, at: next())
        try statement.bind(entry.revision, at: next())
        guard try statement.next() else { throw StorageError.changedEntry }
        let updated = try Self.readEntry(statement)
        _ = try statement.next()
        return updated
    }

    func deleteEntry(_ entry: JournalEntry, generation: Int) throws {
        try requireCurrentDataset(generation)
        let statement = try database().prepare("""
            DELETE FROM entries WHERE id = ? AND revision = ? RETURNING id
            """)
        try statement.bind(entry.id.uuidString, at: 1)
        try statement.bind(entry.revision, at: 2)
        guard try statement.next() else { throw StorageError.changedEntry }
        _ = try statement.next()
    }

    func requireCurrentDataset(_ generation: Int) throws {
        guard generation == datasetGeneration else { throw StorageError.changedEntry }
    }

    func database() throws -> SQLiteDatabase {
        if let connection { return connection }

        let directory = URL.applicationSupportDirectory
            .appending(path: directoryName, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path(percentEncoded: false)
        )
        var protectedDirectory = directory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try protectedDirectory.setResourceValues(resourceValues)

        let url = directory.appending(path: "Journal.sqlite3")
        let databasePath = url.path(percentEncoded: false)
        let opened = try SQLiteDatabase(path: databasePath)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.complete], ofItemAtPath: databasePath
        )
        try opened.execute("""
            PRAGMA foreign_keys = ON;
            PRAGMA secure_delete = ON;
            PRAGMA journal_mode = DELETE;
            PRAGMA temp_store = MEMORY;
            """)
        try migrate(opened)
        connection = opened
        return opened
    }

    private func migrate(_ database: SQLiteDatabase) throws {
        let versionQuery = try database.prepare("PRAGMA user_version")
        guard try versionQuery.next() else { throw StorageError.corruptRecord }
        let version = versionQuery.integer(at: 0)
        _ = try versionQuery.next()
        guard (0...7).contains(version) else { throw StorageError.unsupportedVersion(version) }
        if version == 0 {
            try database.transaction {
                try database.execute("""
                    CREATE TABLE entries (
                        id TEXT PRIMARY KEY NOT NULL,
                        body TEXT NOT NULL,
                        created_at REAL NOT NULL,
                        capture_time_zone TEXT NOT NULL,
                        updated_at REAL NOT NULL,
                        revision INTEGER NOT NULL CHECK (revision > 0)
                    );
                    PRAGMA user_version = 1;
                    """)
            }
        }
        if version <= 1 {
            try database.transaction {
                try database.execute("""
                    CREATE TABLE memories (
                        id TEXT PRIMARY KEY NOT NULL,
                        body TEXT NOT NULL,
                        created_at REAL NOT NULL,
                        entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                        source_revision INTEGER NOT NULL CHECK (source_revision > 0),
                        pipeline_version TEXT NOT NULL
                    );
                    CREATE INDEX memories_by_entry ON memories(entry_id);
                    CREATE TABLE processing (
                        entry_id TEXT PRIMARY KEY NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                        revision INTEGER NOT NULL CHECK (revision > 0),
                        processed_at REAL NOT NULL,
                        pipeline_version TEXT NOT NULL
                    );
                    PRAGMA user_version = 2;
                    """)
            }
        }
        if version <= 2 {
            try database.transaction {
                try database.execute("""
                    CREATE TABLE ask_turns (
                        id TEXT PRIMARY KEY NOT NULL,
                        question TEXT NOT NULL,
                        answer TEXT NOT NULL,
                        created_at REAL NOT NULL,
                        citations TEXT NOT NULL
                    );
                    CREATE INDEX entries_by_date ON entries(created_at);
                    CREATE INDEX ask_turns_by_date ON ask_turns(created_at);
                    CREATE VIRTUAL TABLE journal_search USING fts5(
                        body, entry_id UNINDEXED, memory_id UNINDEXED,
                        tokenize='unicode61 remove_diacritics 2'
                    );
                    INSERT INTO journal_search(journal_search, rank) VALUES ('secure-delete', 1);
                    INSERT INTO journal_search(body, entry_id, memory_id)
                    SELECT body, id, '' FROM entries;
                    INSERT INTO journal_search(body, entry_id, memory_id)
                    SELECT m.body, m.entry_id, m.id FROM memories AS m
                    JOIN entries AS e ON e.id = m.entry_id AND e.revision = m.source_revision;
                    CREATE TRIGGER entry_search_insert AFTER INSERT ON entries BEGIN
                        INSERT INTO journal_search(body, entry_id, memory_id)
                        VALUES (new.body, new.id, '');
                    END;
                    CREATE TRIGGER entry_search_update AFTER UPDATE OF body, revision ON entries BEGIN
                        DELETE FROM journal_search WHERE entry_id = old.id;
                        INSERT INTO journal_search(body, entry_id, memory_id)
                        VALUES (new.body, new.id, '');
                    END;
                    CREATE TRIGGER entry_search_delete AFTER DELETE ON entries BEGIN
                        DELETE FROM journal_search WHERE entry_id = old.id;
                    END;
                    CREATE TRIGGER memory_search_insert AFTER INSERT ON memories
                    WHEN EXISTS (SELECT 1 FROM entries WHERE id = new.entry_id AND revision = new.source_revision)
                    BEGIN
                        INSERT INTO journal_search(body, entry_id, memory_id)
                        VALUES (new.body, new.entry_id, new.id);
                    END;
                    CREATE TRIGGER memory_search_delete AFTER DELETE ON memories BEGIN
                        DELETE FROM journal_search WHERE memory_id = old.id;
                    END;
                    PRAGMA user_version = 3;
                    """)
            }
        }
        if version <= 3 {
            try database.transaction {
                try database.execute("""
                    CREATE TABLE tags (
                        id TEXT PRIMARY KEY NOT NULL,
                        name TEXT NOT NULL,
                        name_key TEXT NOT NULL UNIQUE,
                        created_at REAL NOT NULL
                    );
                    ALTER TABLE entries ADD COLUMN title TEXT;
                    ALTER TABLE entries ADD COLUMN tag_id TEXT REFERENCES tags(id) ON DELETE SET NULL;
                    CREATE INDEX entries_by_tag ON entries(tag_id);
                    PRAGMA user_version = 4;
                    """)
            }
        }
        if version <= 4 {
            try database.transaction {
                try database.execute("""
                    CREATE TABLE channels (
                        id TEXT PRIMARY KEY NOT NULL,
                        name TEXT NOT NULL,
                        created_at REAL NOT NULL,
                        is_scoped INTEGER NOT NULL CHECK (is_scoped IN (0, 1))
                    );
                    CREATE TABLE channel_notes (
                        channel_id TEXT NOT NULL REFERENCES channels(id) ON DELETE CASCADE,
                        entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                        PRIMARY KEY (channel_id, entry_id)
                    );
                    CREATE INDEX channel_notes_by_entry ON channel_notes(entry_id);
                    ALTER TABLE ask_turns ADD COLUMN channel_id TEXT REFERENCES channels(id) ON DELETE CASCADE;
                    CREATE INDEX ask_turns_by_channel ON ask_turns(channel_id, created_at);
                    PRAGMA user_version = 5;
                    """)
            }
        }
        if version <= 5 {
            try database.transaction {
                try database.execute("""
                    CREATE TABLE embedded_entries (
                        entry_id TEXT PRIMARY KEY NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                        revision INTEGER NOT NULL,
                        source_updated_at REAL NOT NULL,
                        pipeline TEXT NOT NULL,
                        embedded_at REAL NOT NULL
                    );
                    CREATE TABLE chunks (
                        id TEXT PRIMARY KEY NOT NULL,
                        entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
                        revision INTEGER NOT NULL,
                        ordinal INTEGER NOT NULL,
                        body TEXT NOT NULL,
                        model_id TEXT NOT NULL,
                        vector BLOB NOT NULL
                    );
                    CREATE INDEX chunks_by_entry ON chunks(entry_id);
                    CREATE INDEX chunks_by_model ON chunks(model_id);
                    PRAGMA user_version = 6;
                    """)
            }
        }
        if version <= 6 {
            // Extracted memories were removed. Dropping their tables also drops their search triggers.
            try database.transaction {
                try database.execute("""
                    DELETE FROM journal_search WHERE memory_id != '';
                    DROP TABLE memories;
                    DROP TABLE processing;
                    PRAGMA user_version = 7;
                    """)
            }
        }
    }

    static func readEntry(_ statement: SQLiteStatement) throws -> JournalEntry {
        guard let id = try UUID(uuidString: statement.text(at: 0)) else {
            throw StorageError.corruptRecord
        }
        return JournalEntry(
            id: id,
            text: try statement.text(at: 1),
            createdAt: Date(timeIntervalSince1970: statement.double(at: 2)),
            captureTimeZone: try statement.text(at: 3),
            updatedAt: Date(timeIntervalSince1970: statement.double(at: 4)),
            revision: statement.integer(at: 5),
            title: try statement.optionalText(at: 6),
            tagID: try statement.optionalText(at: 7).flatMap { UUID(uuidString: $0) }
        )
    }

    static func bind(_ entry: JournalEntry, to statement: SQLiteStatement) throws {
        try statement.bind(entry.id.uuidString, at: 1)
        try statement.bind(entry.text, at: 2)
        try statement.bind(entry.createdAt.timeIntervalSince1970, at: 3)
        try statement.bind(entry.captureTimeZone, at: 4)
        try statement.bind(entry.updatedAt.timeIntervalSince1970, at: 5)
        try statement.bind(entry.revision, at: 6)
        try statement.bind(entry.title, nullAt: 7)
        try statement.bind(entry.tagID?.uuidString, nullAt: 8)
    }

    /// A note needs a title or text. Returns the title without surrounding whitespace, or nil if blank.
    private static func validate(text: String, title: String?) throws -> String? {
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = title?.isEmpty == false ? title : nil
        guard normalized != nil || text.contains(where: { !$0.isWhitespace }) else {
            throw StorageError.blankText
        }
        guard (normalized?.utf8.count ?? 0) <= JournalEntry.maximumTitleBytes else {
            throw StorageError.invalidTitle
        }
        return normalized
    }
}
