import Observation
import SwiftUI

/// The app's composition root. It owns the journal, the sessions that work on it and where the user is.
@MainActor @Observable
final class AppModel {
    static let name = "A Simple Local Brain"

    let library: NoteLibrary
    let indexer: SearchIndexer
    let ask: AskSession
    let archive: ArchiveSession
    let modelSettings: ModelSettings

    var section: AppSection? = .notes
    /// The note open in the full-screen editor, over whichever section is showing.
    var editor: NoteEditorTarget?

    init() {
        let store = JournalStore(directoryName: DevelopmentOptions.usesSyntheticModel ? "Journal-Synthetic" : "Journal")
        let embedder = NoteEmbedder()
        modelSettings = ModelSettings()
        indexer = SearchIndexer(store: store, embedder: embedder)
        library = NoteLibrary(store: store, indexer: indexer)
        ask = AskSession(store: store, engine: AnswerEngine(store: store, embedder: embedder), settings: modelSettings)
        archive = ArchiveSession(store: store)
    }

    /// Reads the journal. If the app closed with unsaved changes in the editor, opens them again.
    func loadLibrary() async {
        guard let draft = await library.load(), editor == nil else { return }
        let entry = draft.entryID.flatMap(library.entry(id:))
        editor = NoteEditorTarget(entry: entry, content: draft.content, isRecovered: true)
    }

    func scenePhaseChanged(to phase: ScenePhase) {
        switch phase {
        case .active:
            modelSettings.retryLoadIfNeeded()
            indexer.notesChanged()
        case .inactive:
            // A system alert also makes the app inactive, so a question keeps running.
            indexer.stop()
        case .background:
            indexer.stop()
            ask.stop()
        @unknown default:
            break
        }
    }

    func composeNote() {
        editor = NoteEditorTarget(entry: nil, content: NoteContent(), isRecovered: false)
    }

    func open(_ entry: JournalEntry) {
        editor = NoteEditorTarget(entry: entry, content: entry.content, isRecovered: false)
    }

    /// Creates a channel limited to one note and shows it.
    func startChannel(about entry: JournalEntry) async throws {
        try await ask.createChannel(about: entry)
        editor = nil
        section = .ask
    }

    /// Replaces the journal with the archive the user confirmed.
    func restore(_ archive: JournalArchive) async {
        indexer.stop()
        guard await self.archive.restore(archive) else { return }
        ask.reset()
        await library.load()
        indexer.notesChanged()
    }
}
