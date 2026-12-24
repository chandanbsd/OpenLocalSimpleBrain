import SwiftUI

@main
struct OpenLocalSimpleBrainApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .environment(app)
                .task { await app.loadLibrary() }
        }
        .onChange(of: scenePhase, initial: true) { app.scenePhaseChanged(to: scenePhase) }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Note", systemImage: "square.and.pencil") { app.composeNote() }
                    .keyboardShortcut("n")
                    .disabled(app.editor != nil)
            }
            CommandMenu("Go") {
                ForEach(Array(AppSection.journal.enumerated()), id: \.element) { index, section in
                    Button(section.title, systemImage: section.symbol) { app.section = section }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
                .disabled(app.editor != nil)
            }
        }
    }
}
