import Observation
import SwiftUI

@MainActor @Observable
final class CaptureSession {
    var draft = ""
    var entries: [JournalEntry] = []
    var loaded = false
    var isSaving = false
    var showingLoadError = false
    var showingSaveError = false
    var offersReprocessing = false
}

struct CaptureView: View {
    let store: JournalStore
    @Bindable var session: CaptureSession
    let generation: Int
    let openMemory: () -> Void
    @State private var editingEntry: JournalEntry?

    var body: some View {
        List {
            Section("New entry") {
                TextEditor(text: $session.draft)
                    .accessibilityLabel("New entry")
                    .frame(minHeight: 150)
                    .disabled(session.isSaving)
                Button(action: save) {
                    if session.isSaving {
                        ProgressView("Saving")
                    } else {
                        Label("Save Entry", systemImage: "checkmark")
                    }
                }
                .disabled(!session.loaded || session.isSaving || session.draft.allSatisfy(\.isWhitespace))
            }

            if session.offersReprocessing {
                Button("Review Pending Memories", systemImage: "arrow.right") {
                    session.offersReprocessing = false
                    openMemory()
                }
            }

            Section("Saved entries") {
                if session.showingLoadError {
                    ContentUnavailableView {
                        Label("Can’t Open Entries", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Retry") { Task { await load() } }
                    }
                } else if !session.loaded {
                    ProgressView("Loading entries")
                } else if session.entries.isEmpty {
                    Text("No saved entries")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(session.entries) { entry in
                        Button {
                            editingEntry = entry
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(entry.text)
                                        .lineLimit(2)
                                    Text(entry.createdAt, format: .dateTime.month().day().year().hour().minute())
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "pencil")
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(.primary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the entry editor")
                    }
                }
            }
        }
        .task { await load() }
        .navigationTitle("Capture")
        .sheet(item: $editingEntry) { entry in
            EntryEditor(entry: entry, store: store, generation: generation) { updated in
                if let updated {
                    if let index = session.entries.firstIndex(where: { $0.id == updated.id }) {
                        session.entries[index] = updated
                    }
                    session.offersReprocessing = true
                } else {
                    session.entries.removeAll { $0.id == entry.id }
                }
            }
        }
        .alert("Couldn’t Save Entry", isPresented: $session.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your draft is still here. Try saving again.")
        }
    }

    private func load() async {
        guard !session.isSaving else { return }
        do {
            let entries = try await store.entries()
            guard !Task.isCancelled, !session.isSaving else { return }
            session.entries = entries
            session.loaded = true
            session.showingLoadError = false
        } catch {
            guard !Task.isCancelled else { return }
            session.showingLoadError = true
        }
    }

    private func save() {
        guard !session.isSaving else { return }
        let submittedText = session.draft
        session.isSaving = true
        Task {
            defer { session.isSaving = false }
            do {
                let entry = try await store.addEntry(text: submittedText, generation: generation)
                session.entries.insert(entry, at: 0)
                if session.draft.utf8.elementsEqual(submittedText.utf8) { session.draft = "" }
            } catch {
                session.showingSaveError = true
            }
        }
    }
}

private struct EntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    let entry: JournalEntry
    let store: JournalStore
    let generation: Int
    let didCommit: (JournalEntry?) -> Void
    @State private var text: String
    @State private var isWorking = false
    @State private var confirmingDeletion = false
    @State private var confirmingDiscard = false
    @State private var showingError = false
    private var hasChanges: Bool { !text.utf8.elementsEqual(entry.text.utf8) }

    init(
        entry: JournalEntry, store: JournalStore, generation: Int,
        didCommit: @escaping (JournalEntry?) -> Void
    ) {
        self.entry = entry
        self.store = store
        self.generation = generation
        self.didCommit = didCommit
        _text = State(initialValue: entry.text)
    }

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .accessibilityLabel("Entry text")
                .padding()
                .disabled(isWorking)
                .navigationTitle("Edit Entry")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            if hasChanges { confirmingDiscard = true } else { dismiss() }
                        }
                        .alert("Discard your changes?", isPresented: $confirmingDiscard) {
                            Button("Keep Editing", role: .cancel) {}
                            Button("Discard Changes", role: .destructive) { dismiss() }
                        }
                        .disabled(isWorking)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { commit(delete: false) }
                            .disabled(isWorking || !hasChanges || text.allSatisfy(\.isWhitespace))
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete Entry", systemImage: "trash", role: .destructive) {
                            confirmingDeletion = true
                        }
                        .disabled(isWorking)
                    }
                }
                .alert("Delete this entry?", isPresented: $confirmingDeletion) {
                    Button("Cancel", role: .cancel) {}
                    Button("Delete", role: .destructive) { commit(delete: true) }
                } message: {
                    Text("This entry and its extracted memories will be deleted. Saved Ask answers stay in history.")
                }
                .alert("Couldn’t Update Entry", isPresented: $showingError) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text("The entry was left unchanged.")
                }
        }
        .interactiveDismissDisabled(isWorking || hasChanges)
    }

    private func commit(delete: Bool) {
        let submittedText = text
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let updated: JournalEntry?
                if delete {
                    try await store.deleteEntry(entry, generation: generation)
                    updated = nil
                } else {
                    updated = try await store.editEntry(entry, text: submittedText, generation: generation)
                }
                didCommit(updated)
                dismiss()
            } catch {
                showingError = true
            }
        }
    }
}
