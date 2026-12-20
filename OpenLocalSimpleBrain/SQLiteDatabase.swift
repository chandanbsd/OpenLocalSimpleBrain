import Foundation
import SQLite3

enum StorageError: Error {
    case sqlite(Int32)
    case corruptRecord
    case unsupportedVersion(Int64)
    case changedEntry
    case blankText
    case duplicateTag
    case invalidTitle
    case invalidTagName
    case invalidChannelName
}

final class SQLiteDatabase {
    private let handle: OpaquePointer

    init(path: String) throws {
        var database: OpaquePointer?
        let result = sqlite3_open_v2(
            path, &database, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil
        )
        guard result == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw StorageError.sqlite(result)
        }
        handle = database
    }

    deinit {
        sqlite3_close(handle)
    }

    func execute(_ sql: String) throws {
        let result = sqlite3_exec(handle, sql, nil, nil, nil)
        guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
    }

    func prepare(_ sql: String) throws -> SQLiteStatement {
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else { throw StorageError.sqlite(result) }
        return SQLiteStatement(handle: statement)
    }

    func transaction<T>(_ work: () throws -> T) throws -> T {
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
}

final class SQLiteStatement {
    private let handle: OpaquePointer

    init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit {
        sqlite3_finalize(handle)
    }

    func bind(_ value: String, at index: Int32) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let result = value.withCString { bytes in
            sqlite3_bind_text64(
                handle, index, bytes, UInt64(value.utf8.count), transient, UInt8(SQLITE_UTF8)
            )
        }
        guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
    }

    func bind(_ value: String?, nullAt index: Int32) throws {
        guard let value else {
            let result = sqlite3_bind_null(handle, index)
            guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
            return
        }
        try bind(value, at: index)
    }

    func bind(_ value: Data, at index: Int32) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let result = value.withUnsafeBytes { bytes in
            sqlite3_bind_blob64(handle, index, bytes.baseAddress, UInt64(value.count), transient)
        }
        guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
    }

    func bind(_ value: Int64, at index: Int32) throws {
        let result = sqlite3_bind_int64(handle, index, value)
        guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
    }

    func bind(_ value: Double, at index: Int32) throws {
        let result = sqlite3_bind_double(handle, index, value)
        guard result == SQLITE_OK else { throw StorageError.sqlite(result) }
    }

    func next() throws -> Bool {
        let result = sqlite3_step(handle)
        switch result {
        case SQLITE_ROW: return true
        case SQLITE_DONE: return false
        default: throw StorageError.sqlite(result)
        }
    }

    func text(at index: Int32) throws -> String {
        guard let bytes = sqlite3_column_text(handle, index) else {
            throw StorageError.corruptRecord
        }
        let length = Int(sqlite3_column_bytes(handle, index))
        return String(decoding: UnsafeBufferPointer(start: bytes, count: length), as: UTF8.self)
    }

    func blob(at index: Int32) throws -> Data {
        guard let bytes = sqlite3_column_blob(handle, index) else { throw StorageError.corruptRecord }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(handle, index)))
    }

    func optionalText(at index: Int32) throws -> String? {
        sqlite3_column_type(handle, index) == SQLITE_NULL ? nil : try text(at: index)
    }

    func integer(at index: Int32) -> Int64 {
        sqlite3_column_int64(handle, index)
    }

    func double(at index: Int32) -> Double {
        sqlite3_column_double(handle, index)
    }
}
