import SwiftUI

@main
struct OpenLocalSimpleBrainApp: App {
    private let store = JournalStore()

    var body: some Scene {
        WindowGroup {
            MemoryWorkspace(store: store)
        }
    }
}

private struct MemoryWorkspace: View {
    let store: JournalStore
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
                CaptureView(store: store, session: captureSession)
            } else if let selection {
                ContentUnavailableView(selection.emptyTitle, systemImage: selection.symbol)
                    .navigationTitle(selection.title)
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

    var emptyTitle: String {
        switch self {
        case .capture: "No saved entries"
        case .memory: "No extracted memories"
        case .ask: "No questions yet"
        }
    }
}
