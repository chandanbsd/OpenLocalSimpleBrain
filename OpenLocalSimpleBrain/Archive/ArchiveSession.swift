import Foundation
import Observation

/// Exports the journal, and imports an archive in two steps: read and validate, then replace once confirmed.
@MainActor @Observable
final class ArchiveSession {
    enum Activity: String {
        case exporting = "Preparing archive"
        case reading = "Checking archive"
        case restoring = "Restoring journal"
    }

    private let store: JournalStore
    private let files = ArchiveFiles()
    private(set) var activity: Activity?
    /// A validated archive waiting for the user to confirm the replacement.
    var stagedArchive: JournalArchive?
    var message: String?

    var isBusy: Bool { activity != nil }
    var isRestoring: Bool { activity == .restoring }

    init(store: JournalStore) {
        self.store = store
    }

    /// The archive file's contents, or nil if it could not be made.
    func export() async -> Data? {
        await perform(.exporting, failure: "Couldn’t prepare the archive. Try again.") {
            try await files.export(store.archive())
        }
    }

    /// Reads and validates an archive, and stages it if it is sound.
    func read(_ url: URL) async {
        stagedArchive = nil
        stagedArchive = await perform(
            .reading, failure: "This file isn’t an archive the app can restore. Your journal is unchanged."
        ) { try await files.read(url) }
    }

    /// Replaces the journal with an archive the user confirmed. Returns whether it did.
    func restore(_ archive: JournalArchive) async -> Bool {
        let restored: Void? = await perform(
            .restoring, failure: "Couldn’t restore this archive. Your journal is unchanged."
        ) { try await store.replace(with: archive) }
        if restored != nil { message = "Journal restored." }
        return restored != nil
    }

    private func perform<Value: Sendable>(
        _ activity: Activity, failure: String, _ work: () async throws -> Value
    ) async -> Value? {
        guard !isBusy else { return nil }
        self.activity = activity
        message = nil
        defer { self.activity = nil }
        do {
            return try await work()
        } catch ArchiveError.tooLarge {
            message = "Archives can be up to 64 MB. Your journal is unchanged."
        } catch {
            message = failure
        }
        return nil
    }
}
