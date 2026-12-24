import Foundation

/// The journal on disk. One actor owns the only connection, so each method is one atomic step.
/// The methods for each kind of record are in the `JournalStore+…` files.
actor JournalStore {
    private let directoryName: String
    private var connection: SQLiteDatabase?
    /// Rises when an import replaces the journal. Work that spans an import compares it before writing.
    var generation = 0

    init(directoryName: String) {
        self.directoryName = directoryName
    }

    func requireGeneration(_ expected: Int) throws {
        guard expected == generation else { throw StorageError.staleRecord }
    }

    /// The open database, which is created, protected and migrated on first use.
    func database() throws -> SQLiteDatabase {
        if let connection { return connection }

        var directory = URL.applicationSupportDirectory.appending(path: directoryName, directoryHint: .isDirectory)
        let protection = [FileAttributeKey.protectionKey: FileProtectionType.complete]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes(protection, ofItemAtPath: directory.path(percentEncoded: false))
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try directory.setResourceValues(resourceValues)

        let path = directory.appending(path: "Journal.sqlite3").path(percentEncoded: false)
        let database = try SQLiteDatabase(path: path)
        try FileManager.default.setAttributes(protection, ofItemAtPath: path)
        try database.execute("""
            PRAGMA foreign_keys = ON;
            PRAGMA secure_delete = ON;
            PRAGMA journal_mode = DELETE;
            PRAGMA temp_store = MEMORY;
            """)
        try JournalSchema.migrate(database)
        connection = database
        return database
    }
}
