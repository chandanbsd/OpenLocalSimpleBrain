import SwiftUI

@main
struct OpenLocalSimpleBrainApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var memoryProcessor: MemoryProcessor
    private let store: JournalStore

    init() {
        let directory = JournalRuntime.usesSyntheticModel ? "Journal-Synthetic" : "Journal"
        let store = JournalStore(directoryName: directory)
        self.store = store
        _memoryProcessor = State(initialValue: MemoryProcessor(store: store, model: JournalRuntime.model()))
    }

    var body: some Scene {
        WindowGroup {
            MemoryWorkspace(store: store, memoryProcessor: memoryProcessor)
                .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in
                    memoryProcessor.thermalStateChanged()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                memoryProcessor.cancel(message: "Processing paused when the app became inactive.")
            }
        }
    }
}

private struct MemoryWorkspace: View {
    let store: JournalStore
    let memoryProcessor: MemoryProcessor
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
            if selection == .capture {
                CaptureView(store: store, session: captureSession) { selection = .memory }
            } else if selection == .memory {
                MemoryView(processor: memoryProcessor)
            } else if selection == .ask {
                ContentUnavailableView("No questions yet", systemImage: Destination.ask.symbol)
                    .navigationTitle(Destination.ask.title)
            } else {
                ContentUnavailableView("Select a section", systemImage: "sidebar.left")
            }
        }
    }
}

private enum Destination: CaseIterable, Identifiable {
    case capture
    case memory
    case ask

    var id: Self { self }

    var title: String {
        switch self {
        case .capture: "Capture"
        case .memory: "Memory"
        case .ask: "Ask"
        }
    }

    var symbol: String {
        switch self {
        case .capture: "square.and.pencil"
        case .memory: "tray"
        case .ask: "bubble.left"
        }
    }

}
