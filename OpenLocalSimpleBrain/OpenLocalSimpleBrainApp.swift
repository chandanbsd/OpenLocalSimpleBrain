import SwiftUI

@main
struct OpenLocalSimpleBrainApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var memoryProcessor: MemoryProcessor
    @State private var askSession: AskSession
    @State private var archiveSession: ArchiveSession
    private let store: JournalStore

    init() {
        let directory = JournalRuntime.usesSyntheticModel ? "Journal-Synthetic" : "Journal"
        let store = JournalStore(directoryName: directory)
        let model = JournalRuntime.model()
        self.store = store
        _memoryProcessor = State(initialValue: MemoryProcessor(store: store, model: model))
        _askSession = State(initialValue: AskSession(store: store, model: model))
        _archiveSession = State(initialValue: ArchiveSession(store: store))
    }

    var body: some Scene {
        WindowGroup {
            MemoryWorkspace(
                store: store, memoryProcessor: memoryProcessor,
                askSession: askSession, archiveSession: archiveSession
            )
            .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                memoryProcessor.thermalStateChanged()
            }
        }
        .onChange(of: archiveSession.generation) {
            memoryProcessor.clearForRestoredArchive()
            askSession.clearForRestoredArchive()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                memoryProcessor.cancel(message: "Processing paused when the app became inactive.")
                askSession.cancel()
            }
        }
    }
}

private struct MemoryWorkspace: View {
    let store: JournalStore
    let memoryProcessor: MemoryProcessor
    let askSession: AskSession
    let archiveSession: ArchiveSession
    @State private var captureSession = CaptureSession()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection: Destination? = .capture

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
            captureSession = CaptureSession()
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .capture:
            CaptureView(store: store, session: captureSession, generation: archiveSession.generation) {
                selection = .memory
            }
        case .memory:
            MemoryView(processor: memoryProcessor, isAsking: askSession.isWorking)
        case .ask:
            AskView(session: askSession, isProcessingMemories: memoryProcessor.isRunning)
        case .data:
            ArchiveView(session: archiveSession, isModelBusy: memoryProcessor.isRunning || askSession.isWorking)
        case nil:
            ContentUnavailableView("Select a section", systemImage: "sidebar.left")
        }
    }
}

private enum Destination: CaseIterable, Identifiable {
    case capture
    case memory
    case ask
    case data

    var id: Self { self }

    var title: String {
        switch self {
        case .capture: "Capture"
        case .memory: "Memory"
        case .ask: "Ask"
        case .data: "Data"
        }
    }

    var symbol: String {
        switch self {
        case .capture: "square.and.pencil"
        case .memory: "tray"
        case .ask: "bubble.left"
        case .data: "externaldrive"
        }
    }
}
