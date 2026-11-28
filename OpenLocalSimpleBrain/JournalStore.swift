import Foundation

struct JournalEntry: Identifiable, Codable, Sendable {
    let id: UUID
    let text: String
    let createdAt: Date
    let captureTimeZone: String
    let updatedAt: Date
    let revision: Int64
}

actor JournalStore {
    private let directoryName: String
    private var connection: SQLiteDatabase?
    var datasetGeneration = 0

    init(directoryName: String = "Journal") {
        self.directoryName = directoryName
    }

    func entries() throws -> [JournalEntry] {
        let statement = try database().prepare("""
            SELECT id, body, created_at, capture_time_zone, updated_at, revision
            FROM entries
            ORDER BY created_at DESC, id ASC
            """)
        var result: [JournalEntry] = []
        while try statement.next() {
            result.append(try Self.readEntry(statement))
        }
        return result
    }

    func addEntry(text: String, generation: Int) throws -> JournalEntry {
        try requireCurrentDataset(generation)
        try Self.validate(text: text)
        let now = Date()
        let entry = JournalEntry(
            id: UUID(), text: text, createdAt: now, captureTimeZone: TimeZone.current.identifier,
            updatedAt: now, revision: 1
        )
        let statement = try database().prepare("""
            INSERT INTO entries (id, body, created_at, capture_time_zone, updated_at, revision)
            VALUES (?, ?, ?, ?, ?, ?)
            """)
        try Self.bind(entry, to: statement)
        _ = try statement.next()
        return entry
    }

    func editEntry(_ entry: JournalEntry, text: String, generation: Int) throws -> JournalEntry {
        try requireCurrentDataset(generation)
        try Self.validate(text: text)
        let statement = try database().prepare("""
            UPDATE entries SET body = ?, updated_at = ?, revision = revision + 1
            WHERE id = ? AND revision = ?
            RETURNING id, body, created_at, capture_time_zone, updated_at, revision
            """)
        try statement.bind(text, at: 1)
        try statement.bind(Date().timeIntervalSince1970, at: 2)
        try statement.bind(entry.id.uuidString, at: 3)
        try statement.bind(entry.revision, at: 4)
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
        guard (0...3).contains(version) else { throw StorageError.unsupportedVersion(version) }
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
            revision: statement.integer(at: 5)
        )
    }

    static func bind(_ entry: JournalEntry, to statement: SQLiteStatement) throws {
        try statement.bind(entry.id.uuidString, at: 1)
        try statement.bind(entry.text, at: 2)
        try statement.bind(entry.createdAt.timeIntervalSince1970, at: 3)
        try statement.bind(entry.captureTimeZone, at: 4)
        try statement.bind(entry.updatedAt.timeIntervalSince1970, at: 5)
        try statement.bind(entry.revision, at: 6)
    }

    private static func validate(text: String) throws {
        guard text.contains(where: { !$0.isWhitespace }) else { throw StorageError.blankText }
    }
}
