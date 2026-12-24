import SwiftUI

/// The user's tags with their note counts. A tag opens its notes.
struct TagsView: View {
    @Environment(AppModel.self) private var app
    @State private var prompt: TagNamePrompt?
    @State private var tagToDelete: JournalTag?
    @State private var problem: String?

    var body: some View {
        // Links in a split view's detail column push only inside a navigation stack of their own.
        NavigationStack {
            content
                .navigationTitle("Tags")
                .navigationDestination(for: JournalTag.ID.self) { TagDetailView(tagID: $0) }
        }
        .tagNamePrompt($prompt)
        .alert("Delete This Tag?", isPresented: .presence(of: $tagToDelete), presenting: tagToDelete) { tag in
            Button("Cancel", role: .cancel) {}
            Button("Delete Tag", role: .destructive) { delete(tag) }
        } message: { tag in
            Text("Notes using “\(tag.name)” stay in your journal and become untagged.")
        }
        .problemAlert("Couldn’t Delete Tag", message: $problem)
    }

    @ViewBuilder
    private var content: some View {
        switch app.library.state {
        case .failed:
            LoadFailureView(title: "Can’t Open Tags") { await app.loadLibrary() }
        case .loading:
            ProgressView("Loading tags")
        case .loaded:
            let counts = Dictionary(grouping: app.library.entries, by: \.tagID).mapValues(\.count)
            List(app.library.tags) { tag in
                let count = counts[tag.id, default: 0]
                NavigationLink(value: tag.id) {
                    LabeledContent {
                        Text(count, format: .number)
                    } label: {
                        Label(tag.name, systemImage: "tag")
                    }
                }
                .accessibilityValue(count.noteCount)
                .swipeActions {
                    deleteButton(for: tag)
                    renameButton(for: tag)
                }
                .contextMenu {
                    renameButton(for: tag)
                    deleteButton(for: tag)
                }
            }
            .overlay {
                if app.library.tags.isEmpty {
                    ContentUnavailableView(
                        "No Tags", systemImage: "tag",
                        description: Text("Create a tag here or while writing a note, then use it to group notes.")
                    )
                }
            }
            .floatingButton("New Tag", systemImage: "plus") { prompt = .create }
        }
    }

    private func renameButton(for tag: JournalTag) -> some View {
        Button("Rename", systemImage: "pencil") { prompt = .rename(tag) }
            .tint(.accentColor)
    }

    private func deleteButton(for tag: JournalTag) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) { tagToDelete = tag }
    }

    private func delete(_ tag: JournalTag) {
        Task {
            do { try await app.library.delete(tag) } catch { problem = "Try again." }
        }
    }
}

private struct TagDetailView: View {
    @Environment(AppModel.self) private var app
    let tagID: JournalTag.ID

    var body: some View {
        let notes = app.library.entries.filter { $0.tagID == tagID }
        List(notes) { note in
            Button { app.open(note) } label: { NoteSummary(note: note) }
        }
        .overlay {
            if notes.isEmpty {
                ContentUnavailableView(
                    "No Notes", systemImage: "note.text", description: Text("Choose this tag while editing a note.")
                )
            }
        }
        .navigationTitle(app.library.tags.first { $0.id == tagID }?.name ?? "Tag")
    }
}
