enum StorageError: Error {
    case sqlite(Int32)
    case corruptRecord
    /// The journal was written by a newer version of the app.
    case unsupportedVersion(Int64)
    /// The record changed or was removed since it was read.
    case staleRecord
    case emptyNote
    case titleTooLong
    case duplicateTag
    case invalidName
}
