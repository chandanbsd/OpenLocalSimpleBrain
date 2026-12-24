import Foundation

/// The journal's database schema, as the ordered steps that build it.
/// A released step never changes. Add a new one at the end instead.
enum JournalSchema {
    static func migrate(_ database: SQLiteDatabase) throws {
        let version = try database.firstRow("PRAGMA user_version") { $0.integer(0) } ?? 0
        guard (0...Int64(steps.count)).contains(version) else { throw StorageError.unsupportedVersion(version) }
        for (index, step) in steps.enumerated().dropFirst(Int(version)) {
            try database.transaction {
                try database.execute(step)
                try database.execute("PRAGMA user_version = \(index + 1)")
            }
        }
    }

    private static let steps = [
        // 1: notes
        """
        CREATE TABLE entries (
            id TEXT PRIMARY KEY NOT NULL,
            body TEXT NOT NULL,
            created_at REAL NOT NULL,
            capture_time_zone TEXT NOT NULL,
            updated_at REAL NOT NULL,
            revision INTEGER NOT NULL CHECK (revision > 0)
        );
        """,
        // 2: extracted memories, removed again in step 7
        """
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
        """,
        // 3: Ask history and keyword search
        """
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
        """,
        // 4: titles and tags
        """
        CREATE TABLE tags (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL,
            name_key TEXT NOT NULL UNIQUE,
            created_at REAL NOT NULL
        );
        ALTER TABLE entries ADD COLUMN title TEXT;
        ALTER TABLE entries ADD COLUMN tag_id TEXT REFERENCES tags(id) ON DELETE SET NULL;
        CREATE INDEX entries_by_tag ON entries(tag_id);
        """,
        // 5: Ask channels
        """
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
        """,
        // 6: the vector index
        """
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
        """,
        // 7: memories removed. Dropping their tables also drops their search triggers.
        """
        DELETE FROM journal_search WHERE memory_id != '';
        DROP TABLE memories;
        DROP TABLE processing;
        """,
        // 8: titles become searchable, the keyword index reads notes instead of copying them,
        // and the editor keeps one draft. The index follows entries.rowid, so never VACUUM.
        """
        DROP TRIGGER entry_search_insert;
        DROP TRIGGER entry_search_update;
        DROP TRIGGER entry_search_delete;
        DROP TABLE journal_search;
        CREATE VIRTUAL TABLE note_search USING fts5(
            title, body, content='entries', content_rowid='rowid',
            tokenize='unicode61 remove_diacritics 2'
        );
        INSERT INTO note_search(note_search, rank) VALUES ('secure-delete', 1);
        INSERT INTO note_search(note_search) VALUES ('rebuild');
        CREATE TRIGGER note_search_insert AFTER INSERT ON entries BEGIN
            INSERT INTO note_search(rowid, title, body) VALUES (new.rowid, new.title, new.body);
        END;
        CREATE TRIGGER note_search_update AFTER UPDATE OF title, body ON entries BEGIN
            INSERT INTO note_search(note_search, rowid, title, body)
            VALUES ('delete', old.rowid, old.title, old.body);
            INSERT INTO note_search(rowid, title, body) VALUES (new.rowid, new.title, new.body);
        END;
        CREATE TRIGGER note_search_delete AFTER DELETE ON entries BEGIN
            INSERT INTO note_search(note_search, rowid, title, body)
            VALUES ('delete', old.rowid, old.title, old.body);
        END;
        CREATE TABLE note_draft (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            entry_id TEXT REFERENCES entries(id) ON DELETE CASCADE,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            tag_id TEXT REFERENCES tags(id) ON DELETE SET NULL
        );
        """
    ]
}
