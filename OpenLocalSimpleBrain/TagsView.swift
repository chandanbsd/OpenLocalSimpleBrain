import SwiftUI

struct TagsView: View {
    let store: JournalStore
    let generation: Int
    @State private var summaries: [TagSummary] = []
    @State private var loaded = false
    @State private var loadFailed = false
    @State private var newName = ""
    @State private var isCreating = false
    @State private var createMessage: String?
    @State private var tagToDelete: JournalTag?
    @State private var showingError = false

    private var canCreate: Bool {
        !isCreating && !newName.allSatisfy(\.isWhitespace)
    }

    var body: some View {
        NavigationStack {
            content
        }
    }

    private var content: some View {
        List {
            Section {
                HStack {
                    TextField("New tag name", text: $newName)
                        .submitLabel(.done)
                        .onSubmit(create)
                        .disabled(isCreating)
                    Button("Add Tag", systemImage: "plus.circle.fill", action: create)
                        .labelStyle(.iconOnly)
                        .disabled(!canCreate)
                }
            } header: {
                Text("Create a tag")
            } footer: {
                if let createMessage { Text(createMessage).foregroundStyle(.red) }
            }

            Section("Tags") {
                if loadFailed {
                    ContentUnavailableView {
                        Label("Can’t Open Tags", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Retry") { Task { await load() } }
                    }
                } else if !loaded {
                    ProgressView("Loading tags")
                } else if summaries.isEmpty {
                    Text("No tags yet. Create one above, then assign it to notes.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(summaries) { summary in
                        NavigationLink(value: summary.tag) {
                            LabeledContent {
                                Text(summary.noteCount.formatted())
                            } label: {
                                Label(summary.tag.name, systemImage: "tag")
                            }
                        }
                        .accessibilityValue(summary.noteCount == 1 ? "1 note" : "\(summary.noteCount) notes")
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                tagToDelete = summary.tag
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Tags")
        .onChange(of: newName) { createMessage = nil }
        .navigationDestination(for: JournalTag.self) { tag in
            TagDetailView(store: store, tag: tag)
        }
        .task { await load() }
        .alert("Delete This Tag?", isPresented: Binding(
            get: { tagToDelete != nil }, set: { if !$0 { tagToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Tag", role: .destructive) {
                if let tag = tagToDelete { delete(tag) }
            }
        } message: {
            Text("Notes using “\(tagToDelete?.name ?? "")” stay in your journal and become untagged.")
        }
        .alert("Couldn’t Update Tags", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        }
    }

    private func load() async {
        do {
            summaries = try await store.tagSummaries()
            loaded = true
            loadFailed = false
        } catch {
            if !Task.isCancelled { loadFailed = true }
        }
    }

    private func create() {
        guard canCreate else { return }
        let name = newName
        isCreating = true
        createMessage = nil
        Task {
            defer { isCreating = false }
            do {
                _ = try await store.createTag(named: name, generation: generation)
                newName = ""
                await load()
            } catch StorageError.duplicateTag {
                createMessage = "A tag with that name already exists."
            } catch StorageError.invalidTagName {
                createMessage = "Use a name up to \(JournalTag.maximumNameBytes) bytes."
            } catch {
                showingError = true
            }
        }
    }

    private func delete(_ tag: JournalTag) {
        Task {
            do {
                try await store.deleteTag(tag, generation: generation)
                await load()
            } catch {
                showingError = true
            }
        }
    }
}

private struct TagDetailView: View {
    let store: JournalStore
    let tag: JournalTag
    @State private var contents: TagContents?
    @State private var failed = false
    @State private var selectedNote: JournalEntry?

    var body: some View {
        List {
            if let contents {
                Section("Notes") {
                    if contents.notes.isEmpty {
                        Text("No notes use this tag.").foregroundStyle(.secondary)
                    }
                    ForEach(contents.notes) { note in
                        Button {
                            selectedNote = note
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(note.headline.isEmpty ? "Untitled" : note.headline)
                                    .font(.headline)
                                    .lineLimit(2)
                                Text(note.createdAt, format: .dateTime.month().day().year())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .foregroundStyle(.primary)
                            .contentShape(Rectangle())
                        }
                    }
                }
            } else if failed {
                ContentUnavailableView {
                    Label("Can’t Open Tag", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Retry") { Task { await load() } }
                }
            } else {
                ProgressView("Loading")
            }
        }
        .navigationTitle(tag.name)
        .task { await load() }
        .sheet(item: $selectedNote) { OriginalEntryView(entry: $0) }
    }

    private func load() async {
        do {
            contents = try await store.contents(of: tag)
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }
}
