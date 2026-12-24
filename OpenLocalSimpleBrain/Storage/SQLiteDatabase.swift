import Foundation
import SQLite3

/// A thin wrapper over one SQLite connection. It is not thread safe; `JournalStore` isolates it.
final class SQLiteDatabase {
    private let handle: OpaquePointer

    init(path: String) throws {
        var database: OpaquePointer?
        let result = sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard result == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw StorageError.sqlite(result)
        }
        handle = database
    }

    deinit {
        sqlite3_close(handle)
    }

    /// Runs one or more statements that take no values.
    func execute(_ sql: String) throws {
        let result = sqlite3_exec(handle, sql, nil, nil, nil)
        guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
    }

    /// Runs one statement and returns the number of rows it inserted, updated or deleted.
    @discardableResult
    func run(_ sql: String, _ values: (any SQLiteValue)?...) throws -> Int {
        try withStatement(sql, values) { statement in
            while try Self.step(statement) {}
        }
        return Int(sqlite3_changes64(handle))
    }

    func rows<Value>(
        _ sql: String, _ values: (any SQLiteValue)?..., read: (SQLiteRow) throws -> Value
    ) throws -> [Value] {
        try withStatement(sql, values) { statement in
            var result: [Value] = []
            while try Self.step(statement) {
                result.append(try read(SQLiteRow(statement: statement)))
            }
            return result
        }
    }

    func firstRow<Value>(
        _ sql: String, _ values: (any SQLiteValue)?..., read: (SQLiteRow) throws -> Value
    ) throws -> Value? {
        try withStatement(sql, values) { statement in
            try Self.step(statement) ? try read(SQLiteRow(statement: statement)) : nil
        }
    }

    func transaction<Value>(_ work: () throws -> Value) throws -> Value {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try work()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func withStatement<Value>(
        _ sql: String, _ values: [(any SQLiteValue)?], _ body: (OpaquePointer) throws -> Value
    ) throws -> Value {
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else { throw StorageError.sqlite(result) }
        defer { sqlite3_finalize(statement) }
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let result = value?.bind(to: statement, at: index) ?? sqlite3_bind_null(statement, index)
            guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
        }
        return try body(statement)
    }

    private static func step(_ statement: OpaquePointer) throws -> Bool {
        let result = sqlite3_step(statement)
        switch result {
        case SQLITE_ROW: return true
        case SQLITE_DONE: return false
        default: throw StorageError.sqlite(result)
        }
    }
}

/// The current row of a query. Use it only inside the closure that receives it.
struct SQLiteRow {
    fileprivate let statement: OpaquePointer

    func text(_ column: Int32) throws -> String {
        guard let bytes = sqlite3_column_text(statement, column) else { throw StorageError.corruptRecord }
        let length = Int(sqlite3_column_bytes(statement, column))
        return String(decoding: UnsafeBufferPointer(start: bytes, count: length), as: UTF8.self)
    }

    func optionalText(_ column: Int32) throws -> String? {
        isNull(column) ? nil : try text(column)
    }

    func uuid(_ column: Int32) throws -> UUID {
        guard let id = UUID(uuidString: try text(column)) else { throw StorageError.corruptRecord }
        return id
    }

    func optionalUUID(_ column: Int32) throws -> UUID? {
        isNull(column) ? nil : try uuid(column)
    }

    func data(_ column: Int32) throws -> Data {
        guard let bytes = sqlite3_column_blob(statement, column) else { throw StorageError.corruptRecord }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }

    func integer(_ column: Int32) -> Int64 {
        sqlite3_column_int64(statement, column)
    }

    func date(_ column: Int32) -> Date {
        Date(timeIntervalSince1970: sqlite3_column_double(statement, column))
    }

    private func isNull(_ column: Int32) -> Bool {
        sqlite3_column_type(statement, column) == SQLITE_NULL
    }
}

/// A value that can be bound to a statement. Nil binds NULL.
protocol SQLiteValue {
    /// Returns the SQLite result code.
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32
}

private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension String: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        withCString { bytes in
            sqlite3_bind_text64(statement, index, bytes, UInt64(utf8.count), transient, UInt8(SQLITE_UTF8))
        }
    }
}

extension Data: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        withUnsafeBytes { bytes in
            sqlite3_bind_blob64(statement, index, bytes.baseAddress, UInt64(count), transient)
        }
    }
}

extension Int64: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        sqlite3_bind_int64(statement, index, self)
    }
}

extension Int: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        Int64(self).bind(to: statement, at: index)
    }
}

extension Bool: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        Int64(self ? 1 : 0).bind(to: statement, at: index)
    }
}

extension UUID: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        uuidString.bind(to: statement, at: index)
    }
}

extension Date: SQLiteValue {
    func bind(to statement: OpaquePointer, at index: Int32) -> Int32 {
        sqlite3_bind_double(statement, index, timeIntervalSince1970)
    }
}
