import Foundation
import NaturalLanguage
import Observation

/// Keeps the on-device vector index of the notes up to date.
/// It runs after notes change when automatic indexing is on, or when the user asks. It works only while
/// the app is active, never sends text anywhere, and can be stopped.
@MainActor @Observable
final class SearchIndexer {
    enum ModelState {
        case checking, ready, needsDownload, unavailable
        /// The model is on this device but would not load, as in the iOS Simulator.
        case failed
    }

    private static let automaticKey = "automaticallyIndexNotes"

    private let store: JournalStore
    private let embedder: NoteEmbedder
    private var task: Task<Void, Never>?
    /// Set when notes change during a run, or when a stopped run is asked to start again before it has ended.
    private var needsAnotherRun = false
    private var loadFailed = false
    private(set) var modelState = ModelState.checking
    private(set) var counts = IndexCounts()
    private(set) var status: String?
    private(set) var isDownloading = false

    var isRunning: Bool { task != nil }
    var isComplete: Bool { counts.indexed == counts.total }
    var automaticIndexing: Bool {
        didSet {
            UserDefaults.standard.set(automaticIndexing, forKey: Self.automaticKey)
            if automaticIndexing { notesChanged() }
        }
    }

    init(store: JournalStore, embedder: NoteEmbedder) {
        self.store = store
        self.embedder = embedder
        UserDefaults.standard.register(defaults: [Self.automaticKey: true])
        automaticIndexing = UserDefaults.standard.bool(forKey: Self.automaticKey)
    }

    /// Call when notes are saved, deleted or restored, and when the app becomes active.
    func notesChanged() {
        Task {
            await refresh()
            if automaticIndexing, modelState != .unavailable { run() }
        }
    }

    /// Indexes every note that needs it. A run already in progress makes another pass when it ends.
    func run() {
        guard task == nil else {
            needsAnotherRun = true
            return
        }
        status = nil
        task = Task {
            repeat {
                needsAnotherRun = false
                status = await indexPendingNotes()
            } while needsAnotherRun && !Task.isCancelled
            await refresh()
            task = nil
            if needsAnotherRun { run() }
        }
    }

    func stop() {
        needsAnotherRun = false
        task?.cancel()
    }

    /// Asks the system to fetch the search model. Nothing is sent but the request for Apple's model files.
    func downloadModel() async {
        guard !isDownloading else { return }
        isDownloading = true
        let succeeded = await embedder.requestAssets(for: NoteEmbedder.preferredLanguages)
        isDownloading = false
        await refresh()
        if succeeded {
            if automaticIndexing { run() }
        } else {
            status = "Couldn’t download the search model. Check your connection and try again."
        }
    }

    private func refresh() async {
        var hasModel = false
        var isMissingAssets = false
        for language in NoteEmbedder.preferredLanguages where await embedder.isSupported(language) {
            hasModel = true
            if await !embedder.hasAssets(for: language) { isMissingAssets = true }
        }
        modelState = !hasModel ? .unavailable : isMissingAssets ? .needsDownload : loadFailed ? .failed : .ready
        if let latest = try? await store.indexCounts() { counts = latest }
    }

    /// Makes one pass over the notes that need indexing. Returns what the user should know about it, if anything.
    private func indexPendingNotes() async -> String? {
        do {
            let generation = await store.generation
            var skippedNotes = false
            loadFailed = false
            for id in try await store.unindexedEntryIDs() {
                try Task.checkCancellation()
                guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
                    return "Indexing paused while this iPad cools down."
                }
                guard let entry = try await store.entry(id: id) else { continue }
                do {
                    try await store.index(passages(of: entry), for: entry, generation: generation)
                    counts = try await store.indexCounts()
                } catch NoteEmbedder.Failure.loadFailed {
                    loadFailed = true
                    return "This device couldn’t load the search model, so Ask uses keyword search."
                } catch is NoteEmbedder.Failure {
                    skippedNotes = true
                }
            }
            return skippedNotes ? "Some notes need a search model that isn’t on this iPad yet." : nil
        } catch {
            return Task.isCancelled
                ? "Indexing paused. It continues the next time you open the app or tap Index Notes Now."
                : "Couldn’t finish indexing. Try again."
        }
    }

    /// The note's passages with their vectors. A note with only a title has one empty passage.
    private func passages(of entry: JournalEntry) async throws -> [EmbeddedPassage] {
        let titlePrefix = entry.title.map { $0 + ". " } ?? ""
        let language = NoteEmbedder.dominantLanguage(of: entry.hasText ? entry.text : titlePrefix)
        var result: [EmbeddedPassage] = []
        for passage in entry.hasText ? await Self.split(entry.text) : [""] {
            let embedding = try await embedder.embed(titlePrefix + passage, language: language)
            result.append(EmbeddedPassage(text: passage, embedding: embedding))
        }
        return result
    }

    @concurrent
    private static func split(_ text: String) async -> [String] {
        NoteChunker.passages(in: text)
    }
}
