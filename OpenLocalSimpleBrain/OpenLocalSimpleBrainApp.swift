import SwiftUI

@main
struct OpenLocalSimpleBrainApp: App {
    var body: some Scene {
        WindowGroup {
            MemoryWorkspace()
        }
    }
}

private struct MemoryWorkspace: View {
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
            if let selection {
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
