import SwiftUI

/// The sidebar and the section it selects.
struct WorkspaceView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            List(selection: $app.section) {
                Section {
                    ForEach(AppSection.journal, content: link)
                }
                Section("Settings") {
                    ForEach(AppSection.settings, content: link)
                }
            }
            .navigationTitle(AppModel.name)
            .navigationBarTitleDisplayMode(.inline)
            .navigationSplitViewColumnWidth(ideal: dynamicTypeSize.isAccessibilitySize ? 410 : 300)
        } detail: {
            detail
                .disabled(app.archive.isRestoring)
        }
        .fullScreenCover(item: $app.editor) { target in
            NoteEditor(target: target)
        }
    }

    private func link(to section: AppSection) -> some View {
        NavigationLink(value: section) {
            Label(section.title, systemImage: section.symbol)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch app.section {
        case .notes: NotesView()
        case .tags: TagsView()
        case .wordCloud: WordCloudView()
        case .ask: AskView(session: app.ask)
        case .model: ModelSettingsView(settings: app.modelSettings, indexer: app.indexer, isBusy: app.ask.isAnswering)
        case .data: ArchiveView(session: app.archive, isBusy: app.ask.isAnswering)
        case .about: AboutView()
        case nil: ContentUnavailableView("Select a Section", systemImage: "sidebar.left")
        }
    }
}
