import Foundation
import NaturalLanguage
import Observation

/// Builds and refreshes the on-device vector index of the notes.
/// It runs after notes change when automatic indexing is on, or when the user asks. It works only while
/// the app is active, never sends text anywhere, and can be cancelled.
@MainActor @Observable
final class EmbeddingProcessor {
    enum ModelState {
        case checking
        case ready
        case needsDownload
        case unavailable
    }

    private static let automaticKey = "automaticallyIndexNotes"

    private let store: JournalStore
    private let embedder: NoteEmbedder
    private var task: Task<Void, Never>?
    private(set) var modelState = ModelState.checking
    private(set) var counts = EmbeddingCounts()
    private(set) var unsupportedNotes = 0
    private var failure: NoteEmbedder.Failure?
    private(set) var status: String?
    private(set) var isDownloading = false

    var isRunning: Bool { task != nil }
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

    func refresh() async {
        let languages = NoteEmbedder.preferredLanguages
        var supported = false
        var allAvailable = true
        for language in languages where await embedder.isSupported(language) {
            supported = true
            if await !embedder.hasAssets(for: language) { allAvailable = false }
        }
        modelState = !supported ? .unavailable : (allAvailable ? .ready : .needsDownload)
        if let latest = try? await store.embeddingCounts() { counts = latest }
    }

    /// Call after notes are saved, deleted, imported or the app becomes active.
    func notesChanged() {
        Task {
            await refresh()
            if automaticIndexing, modelState != .unavailable { start() }
        }
    }

    func start() {
        guard task == nil else { return }
        status = nil
        unsupportedNotes = 0
        failure = nil
        task = Task {
            defer { task = nil }
            var skipped: Set<UUID> = []
            do {
                let generation = await store.datasetGeneration
                while true {
                    let pending = try await store.entriesNeedingEmbedding(limit: 50)
                        .filter { !skipped.contains($0.id) }
                    if pending.isEmpty { break }
                    for entry in pending {
                        try Task.checkCancellation()
                        if let chunks = await embed(entry) {
                            _ = try await store.commitEmbeddings(chunks, for: entry, generation: generation)
                        } else {
                            skipped.insert(entry.id)
                        }
                        counts = try await store.embeddingCounts()
                    }
                }
                unsupportedNotes = skipped.count
                switch failure {
                case .none: status = nil
                case .assetsMissing?, .unsupported?: status = "Some notes need a search model that isn’t on this iPad yet."
                case .loadFailed?: status = "This device couldn’t load the search model, so Ask uses keyword search."
                }
            } catch {
                status = Task.isCancelled ? "Indexing paused. It continues the next time you open the app or tap Index Notes Now."
                    : "Couldn’t finish indexing. Try again."
            }
            await refresh()
        }
    }

    func cancel() {
        task?.cancel()
    }

    /// Asks the system to fetch the search model. Nothing is sent but the request for Apple's model files.
    func downloadModel() async {
        guard !isDownloading else { return }
        isDownloading = true
        defer { isDownloading = false }
        let succeeded = await embedder.requestAssets(for: NoteEmbedder.preferredLanguages)
        status = succeeded ? nil : "Couldn’t download the search model. Check your connection and try again."
        await refresh()
        if succeeded, automaticIndexing { start() }
    }

    func clearForRestoredArchive() {
        task?.cancel()
        counts = EmbeddingCounts()
        status = nil
    }

    /// Embeds one note's passages, or returns nil if the note's language has no available model.
    private func embed(_ entry: JournalEntry) async -> [EmbeddedChunk]? {
        let titlePrefix = entry.title.map { $0 + ". " } ?? ""
        let passages = entry.text.contains(where: { !$0.isWhitespace }) ? NoteChunker.passages(in: entry.text) : [""]
        let language = NoteEmbedder.dominantLanguage(of: entry.text.isEmpty ? (entry.title ?? "") : entry.text)
        var chunks: [EmbeddedChunk] = []
        for passage in passages {
            let embedding: NoteEmbedder.Embedding
            do {
                embedding = try await embedder.embed(titlePrefix + passage, language: language)
            } catch let error as NoteEmbedder.Failure {
                failure = error
                return nil
            } catch {
                return nil
            }
            chunks.append(EmbeddedChunk(text: passage, modelID: embedding.modelID, vector: embedding.vector))
        }
        return chunks
    }
}
