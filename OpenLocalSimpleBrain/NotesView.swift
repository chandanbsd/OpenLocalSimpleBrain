import Observation
import SwiftUI

@MainActor @Observable
final class NotesSession {
    var entries: [JournalEntry] = []
    var tags: [JournalTag] = []
    var loaded = false
    var showingLoadError = false
    /// A note another section asked Notes to open.
    var requestedNoteID: UUID?
}

private enum NoteChange {
    case saved(JournalEntry, isNew: Bool, textChanged: Bool)
    case deleted(JournalEntry)
}

private enum EditorTarget: Identifiable {
    case new
    case existing(JournalEntry)

    var id: String {
        switch self {
        case .new: "new"
        case .existing(let entry): entry.id.uuidString
        }
    }
}

struct NotesView: View {
    let store: JournalStore
    @Bindable var session: NotesSession
    let generation: Int
    let askAboutNote: (JournalEntry) async throws -> Void
    let notesDidChange: () -> Void
    @State private var editor: EditorTarget?

    var body: some View {
        List {
            if session.showingLoadError {
                ContentUnavailableView {
                    Label("Can’t Open Notes", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Retry") { Task { await load() } }
                }
            } else if !session.loaded {
                ProgressView("Loading notes")
            } else if session.entries.isEmpty {
                ContentUnavailableView(
                    "No Notes", systemImage: "note.text",
                    description: Text("Tap the pencil to write your first note.")
                )
            } else {
                ForEach(session.entries) { entry in
                    Button {
                        editor = .existing(entry)
                    } label: {
                        NoteRow(entry: entry, tag: session.tags.first { $0.id == entry.tagID })
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the note")
                }
            }
        }
        .safeAreaPadding(.bottom, 88)
        .overlay(alignment: .bottomTrailing) {
            Button {
                editor = .new
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.title2.weight(.semibold))
                    .frame(width: 56, height: 56)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .shadow(radius: 6, y: 3)
            .padding(24)
            .accessibilityLabel("New Note")
        }
        .task { await load() }
        .onChange(of: session.requestedNoteID) { presentRequestedNote() }
        .navigationTitle("Notes")
        .fullScreenCover(item: $editor) { target in
            NoteEditor(
                entry: { if case .existing(let entry) = target { entry } else { nil } }(),
                tags: session.tags, store: store, generation: generation, askAbout: askAboutNote
            ) { change in
                apply(change)
            }
        }
    }

    private func apply(_ change: NoteChange) {
        notesDidChange()
        switch change {
        case .saved(let entry, let isNew, let textChanged):
            if isNew {
                session.entries.insert(entry, at: 0)
            } else if let index = session.entries.firstIndex(where: { $0.id == entry.id }) {
                session.entries[index] = entry
            }
        case .deleted(let entry):
            session.entries.removeAll { $0.id == entry.id }
        }
    }

    private func presentRequestedNote() {
        guard session.loaded, editor == nil, let id = session.requestedNoteID else { return }
        session.requestedNoteID = nil
        if let entry = session.entries.first(where: { $0.id == id }) { editor = .existing(entry) }
    }

    private func load() async {
        do {
            async let entries = store.entries()
            async let tags = store.tags()
            let (loadedEntries, loadedTags) = try await (entries, tags)
            guard !Task.isCancelled else { return }
            session.entries = loadedEntries
            session.tags = loadedTags
            session.loaded = true
            session.showingLoadError = false
            presentRequestedNote()
        } catch {
            guard !Task.isCancelled else { return }
            session.showingLoadError = true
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
                if entry.text.contains(where: { !$0.isWhitespace }) {
                    Text(entry.text)
                        .lineLimit(2)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(entry.text)
                    .lineLimit(3)
            }
            HStack {
                Text(entry.createdAt, format: .dateTime.month().day().year().hour().minute())
                if let tag {
                    Label(tag.name, systemImage: "tag")
                        .labelStyle(.titleAndIcon)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .foregroundStyle(.primary)
        .contentShape(Rectangle())
    }
}

/// Full-screen editor for a new or existing note. A note needs a title or some text.
private struct NoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    let entry: JournalEntry?
    let store: JournalStore
    let generation: Int
    let askAbout: (JournalEntry) async throws -> Void
    let didCommit: (NoteChange) -> Void
    @State private var title: String
    @State private var text: String
    @State private var tagID: UUID?
    @State private var tags: [JournalTag]
    @State private var isWorking = false
    @State private var confirmingDeletion = false
    @State private var confirmingDiscard = false
    @State private var showingError = false
    @State private var showingAskError = false
    @FocusState private var focusedField: Field?

    private enum Field { case title, text }

    private var hasContent: Bool {
        !title.allSatisfy(\.isWhitespace) || !text.allSatisfy(\.isWhitespace)
    }

    private var hasChanges: Bool {
        guard let entry else { return hasContent || tagID != nil }
        return title.trimmingCharacters(in: .whitespacesAndNewlines) != (entry.title ?? "")
            || !text.utf8.elementsEqual(entry.text.utf8) || tagID != entry.tagID
    }

    init(
        entry: JournalEntry?, tags: [JournalTag], store: JournalStore, generation: Int,
        askAbout: @escaping (JournalEntry) async throws -> Void, didCommit: @escaping (NoteChange) -> Void
    ) {
        self.entry = entry
        self.askAbout = askAbout
        self.store = store
        self.generation = generation
        self.didCommit = didCommit
        _title = State(initialValue: entry?.title ?? "")
        _text = State(initialValue: entry?.text ?? "")
        _tagID = State(initialValue: entry?.tagID)
        _tags = State(initialValue: tags)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Title (optional)", text: $title, axis: .vertical)
                    .font(.title.weight(.bold))
                    .focused($focusedField, equals: .title)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .text }
                    .accessibilityLabel("Title")
                Picker(selection: $tagID) {
                    Text("No Tag").tag(UUID?.none)
                    ForEach(tags) { tag in
                        Text(tag.name).tag(UUID?.some(tag.id))
                    }
                } label: {
                    Label("Tag", systemImage: "tag")
                }
                .pickerStyle(.menu)
                .fixedSize()
                Divider()
                TextEditor(text: $text)
                    .font(.body)
                    .focused($focusedField, equals: .text)
                    .scrollContentBackground(.hidden)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Write a note (optional)")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Note text")
            }
            .padding(.horizontal)
            .padding(.top)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
            .disabled(isWorking)
            .navigationTitle(entry == nil ? "New Note" : "Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { confirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(isWorking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { commit(delete: false) }
                        .disabled(isWorking || !hasChanges || !hasContent)
                }
                if let entry {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete Note", systemImage: "trash", role: .destructive) {
                            confirmingDeletion = true
                        }
                        .disabled(isWorking)
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    ToolbarItem(placement: .bottomBar) {
                        Button("Ask", systemImage: "sparkles") { ask(about: entry) }
                            .labelStyle(.titleAndIcon)
                            .disabled(isWorking || hasChanges)
                            .accessibilityHint(hasChanges ? "Save your changes first" : "Starts a channel about this note")
                    }
                }
            }
            .alert("Discard your changes?", isPresented: $confirmingDiscard) {
                Button("Keep Editing", role: .cancel) {}
                Button("Discard Changes", role: .destructive) { dismiss() }
            }
            .alert("Delete this note?", isPresented: $confirmingDeletion) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { commit(delete: true) }
            } message: {
                Text("This note will be deleted. Saved Ask answers stay in history.")
            }
            .alert("Couldn’t Start Channel", isPresented: $showingAskError) {
                Button("OK", role: .cancel) {}
            }
            .alert("Couldn’t Save Note", isPresented: $showingError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your changes are still here. Try again.")
            }
            .task {
                if let latest = try? await store.tags() { tags = latest }
                if entry == nil { focusedField = .title }
            }
        }
        .interactiveDismissDisabled(isWorking || hasChanges)
    }

    private func ask(about entry: JournalEntry) {
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                try await askAbout(entry)
                dismiss()
            } catch {
                showingAskError = true
            }
        }
    }

    private func commit(delete: Bool) {
        let submittedText = text
        let submittedTitle = title
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                if delete, let entry {
                    try await store.deleteEntry(entry, generation: generation)
                    didCommit(.deleted(entry))
                } else if let entry {
                    let updated = try await store.editEntry(
                        entry, text: submittedText, title: submittedTitle, tagID: tagID, generation: generation
                    )
                    didCommit(.saved(updated, isNew: false, textChanged: updated.revision != entry.revision))
                } else {
                    let created = try await store.addEntry(
                        text: submittedText, title: submittedTitle, tagID: tagID, generation: generation
                    )
                    didCommit(.saved(created, isNew: true, textChanged: true))
                }
                dismiss()
            } catch {
                showingError = true
            }
        }
    }
}
