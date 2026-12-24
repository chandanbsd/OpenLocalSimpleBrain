import Foundation
import Observation

/// The notes and tags every section shows, and the one place that changes them.
@MainActor @Observable
final class NoteLibrary {
    private let store: JournalStore
    private let indexer: SearchIndexer
    private var draftWrite: Task<Void, Never>?
    /// Newest first.
    private(set) var entries: [JournalEntry] = []
    private(set) var tags: [JournalTag] = []
    private(set) var state = LoadState.loading
    /// Rises with every change, so views know when to compute derived content again.
    private(set) var changeCount = 0

    init(store: JournalStore, indexer: SearchIndexer) {
        self.store = store
        self.indexer = indexer
    }

    /// Reads the journal. Returns editor content that was left unsaved when the app last closed.
    @discardableResult
    func load() async -> NoteDraft? {
        do {
            let snapshot = try await store.librarySnapshot()
            entries = snapshot.entries
            tags = snapshot.tags
            state = .loaded
            changeCount += 1
            return snapshot.draft
        } catch {
            state = .failed
            return nil
        }
    }

    // MARK: Notes

    func entry(id: UUID) -> JournalEntry? {
        entries.first { $0.id == id }
    }

    /// Saves a new note, or changes to `entry`.
    func save(_ content: NoteContent, to entry: JournalEntry?) async throws {
        await draftWrite?.value
        let saved = try await store.save(content, to: entry)
        if let index = entries.firstIndex(where: { $0.id == saved.id }) {
            entries[index] = saved
        } else {
            entries.insert(saved, at: 0)
        }
        notesChanged()
    }

    func delete(_ entry: JournalEntry) async throws {
        await draftWrite?.value
        try await store.delete(entry)
        entries.removeAll { $0.id == entry.id }
        notesChanged()
    }

    /// Remembers unsaved editor content in case the app closes. Nil forgets it. Failing to keep a draft is
    /// not reported, because the content is still on screen and Save reports its own errors.
    func keepDraft(_ draft: NoteDraft?) {
        let previous = draftWrite
        draftWrite = Task {
            await previous?.value
            try? await store.setDraft(draft)
        }
    }

    // MARK: Tags

    func tag(of entry: JournalEntry) -> JournalTag? {
        tags.first { $0.id == entry.tagID }
    }

    func createTag(named name: String) async throws -> JournalTag {
        let tag = try await store.createTag(named: name)
        await load()
        return tag
    }

    func rename(_ tag: JournalTag, to name: String) async throws {
        try await store.rename(tag, to: name)
        await load()
    }

    func delete(_ tag: JournalTag) async throws {
        try await store.delete(tag)
        await load()
    }

    private func notesChanged() {
        changeCount += 1
        indexer.notesChanged()
    }
}
