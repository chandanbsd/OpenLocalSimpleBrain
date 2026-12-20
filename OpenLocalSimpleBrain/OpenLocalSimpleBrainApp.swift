import SwiftUI

@main
struct OpenLocalSimpleBrainApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var askSession: AskSession
    @State private var archiveSession: ArchiveSession
    @State private var embeddingProcessor: EmbeddingProcessor
    private let store: JournalStore
    private let modelSettings: ModelSettings

    init() {
        let directory = JournalRuntime.usesSyntheticModel ? "Journal-Synthetic" : "Journal"
        let store = JournalStore(directoryName: directory)
        let settings = ModelSettings()
        self.store = store
        modelSettings = settings
        let embedder = NoteEmbedder()
        _askSession = State(initialValue: AskSession(store: store, settings: settings, embedder: embedder))
        _embeddingProcessor = State(initialValue: EmbeddingProcessor(store: store, embedder: embedder))
        _archiveSession = State(initialValue: ArchiveSession(store: store))
    }

    var body: some Scene {
        WindowGroup {
            Workspace(
                store: store, askSession: askSession, archiveSession: archiveSession, modelSettings: modelSettings,
                embeddingProcessor: embeddingProcessor
            )
            .task { embeddingProcessor.notesChanged() }
        }
        .onChange(of: archiveSession.generation) {
            askSession.clearForRestoredArchive()
            embeddingProcessor.clearForRestoredArchive()
            embeddingProcessor.notesChanged()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                askSession.cancel()
                embeddingProcessor.cancel()
            } else {
                embeddingProcessor.notesChanged()
            }
        }
    }
}

private struct Workspace: View {
    let store: JournalStore
    let askSession: AskSession
    let archiveSession: ArchiveSession
    let modelSettings: ModelSettings
    let embeddingProcessor: EmbeddingProcessor
    @State private var notesSession = NotesSession()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: Destination? = .notes

    var body: some View {
        NavigationSplitView {
            List(Destination.allCases, selection: $selection) { destination in
                NavigationLink(value: destination) {
                    Label(destination.title, systemImage: destination.symbol)
                }
            }
            .navigationTitle("Simple Brain")
            .navigationSplitViewColumnWidth(ideal: dynamicTypeSize.isAccessibilitySize ? 410 : 320)
        } detail: {
            detail
                .id(archiveSession.generation)
                .disabled(archiveSession.isReplacing && selection != .data)
        }
        .onChange(of: archiveSession.generation) {
            notesSession = NotesSession()
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .notes:
            NotesView(
                store: store, session: notesSession, generation: archiveSession.generation,
                askAboutNote: { entry in
                    try await askSession.askAbout(entry)
                    selection = .ask
                },
                notesDidChange: { embeddingProcessor.notesChanged() }
            )
        case .tags:
            TagsView(store: store, generation: archiveSession.generation)
        case .wordCloud:
            WordCloudView(store: store)
        case .ask:
            AskView(session: askSession) { id in
                notesSession.requestedNoteID = id
                selection = .notes
            }
        case .data:
            ArchiveView(session: archiveSession, isModelBusy: askSession.isWorking)
        case .model:
            ModelSettingsView(
                settings: modelSettings, isBusy: askSession.isWorking,
                embeddings: embeddingProcessor
            )
        case nil:
            ContentUnavailableView("Select a section", systemImage: "sidebar.left")
        }
    }
}

private enum Destination: CaseIterable, Identifiable {
    case notes
    case tags
    case wordCloud
    case ask
    case data
    case model

    var id: Self { self }

    var title: String {
        switch self {
        case .notes: "Notes"
        case .tags: "Tags"
        case .wordCloud: "Word Cloud"
        case .ask: "Ask"
        case .data: "Data"
        case .model: "Model"
        }
    }

    var symbol: String {
        switch self {
        case .notes: "note.text"
        case .tags: "tag"
        case .wordCloud: "cloud"
        case .ask: "bubble.left"
        case .data: "externaldrive"
        case .model: "slider.horizontal.3"
        }
    }
}
