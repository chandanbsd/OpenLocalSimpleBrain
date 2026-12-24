import SwiftUI

/// Every saved note, newest first, with search and a tag filter.
struct NotesView: View {
    @Environment(AppModel.self) private var app
    @State private var filter = NoteFilter()
    /// The notes that pass the filter, or nil while no filter is active.
    @State private var matches: [JournalEntry]?
    @State private var entryToDelete: JournalEntry?
    @State private var problem: String?

    private struct FilterInput: Equatable {
        let filter: NoteFilter
        let changeCount: Int
    }

    var body: some View {
        content
            .navigationTitle("Notes")
            .searchable(text: $filter.query, prompt: "Search notes")
            .toolbar { tagFilter }
            .task(id: FilterInput(filter: filter, changeCount: app.library.changeCount)) { await applyFilter() }
            .alert("Delete This Note?", isPresented: .presence(of: $entryToDelete), presenting: entryToDelete) { entry in
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { delete(entry) }
            } message: { _ in
                Text("Saved Ask answers stay in history.")
            }
            .problemAlert("Couldn’t Update Notes", message: $problem)
    }

    @ViewBuilder
    private var content: some View {
        switch app.library.state {
        case .failed:
            LoadFailureView(title: "Can’t Open Notes") { await app.loadLibrary() }
        case .loading:
            ProgressView("Loading notes")
        case .loaded:
            List(matches ?? app.library.entries) { entry in
                Button {
                    app.open(entry)
                } label: {
                    NoteRow(entry: entry, tag: app.library.tag(of: entry))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the note")
                .swipeActions {
                    deleteButton(for: entry)
                    askButton(for: entry)
                }
                .contextMenu {
                    askButton(for: entry)
                    deleteButton(for: entry)
                }
            }
            .overlay { emptyState }
            .floatingButton("New Note", systemImage: "square.and.pencil") { app.composeNote() }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if app.library.entries.isEmpty {
            ContentUnavailableView(
                "No Notes", systemImage: "note.text",
                description: Text("Write down anything you want to remember. Tap the pencil to start.")
            )
        } else if matches?.isEmpty == true {
            if filter.query.isBlank {
                ContentUnavailableView("No Notes with This Tag", systemImage: "tag")
            } else {
                ContentUnavailableView.search(text: filter.query)
            }
        }
    }

    @ToolbarContentBuilder
    private var tagFilter: some ToolbarContent {
        ToolbarItem {
            Menu("Filter", systemImage: filter.tag == .any
                ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill") {
                Picker("Tag", selection: $filter.tag) {
                    Text("All Notes").tag(NoteFilter.TagChoice.any)
                    Text("Untagged").tag(NoteFilter.TagChoice.untagged)
                    ForEach(app.library.tags) { tag in
                        Label(tag.name, systemImage: "tag").tag(NoteFilter.TagChoice.tag(tag.id))
                    }
                }
                .pickerStyle(.inline)
            }
        }
    }

    private func askButton(for entry: JournalEntry) -> some View {
        Button("Ask About This Note", systemImage: "sparkles") { ask(about: entry) }
            .tint(.accentColor)
    }

    private func deleteButton(for entry: JournalEntry) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) { entryToDelete = entry }
    }

    private func applyFilter() async {
        guard filter.isActive else {
            matches = nil
            return
        }
        if case .tag(let id) = filter.tag, !app.library.tags.contains(where: { $0.id == id }) {
            filter.tag = .any
            return
        }
        // Typing restarts this task, so a short wait skips the searches in between.
        if matches != nil { try? await Task.sleep(for: .milliseconds(120)) }
        guard !Task.isCancelled else { return }
        let found = await filter.matches(in: app.library.entries)
        if !Task.isCancelled { matches = found }
    }

    private func delete(_ entry: JournalEntry) {
        Task {
            do { try await app.library.delete(entry) } catch { problem = "The note wasn’t deleted. Try again." }
        }
    }

    private func ask(about entry: JournalEntry) {
        Task {
            do { try await app.startChannel(about: entry) } catch { problem = "Couldn’t start a channel. Try again." }
        }
    }
}

private struct NoteRow: View {
    let entry: JournalEntry
    let tag: JournalTag?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title = entry.title {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
            }
            if entry.hasText {
                Text(entry.text.prefix(400))
                    .lineLimit(entry.title == nil ? 3 : 2)
                    .foregroundStyle(entry.title == nil ? .primary : .secondary)
            }
            HStack(spacing: 12) {
                Text(entry.createdAt, format: .dateTime.month().day().year().hour().minute())
                if let tag {
                    // A label in a list row reserves a wide column for its icon.
                    HStack(spacing: 4) {
                        Image(systemName: "tag")
                            .accessibilityHidden(true)
                        Text(tag.name)
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .contentShape(.rect)
    }
}
