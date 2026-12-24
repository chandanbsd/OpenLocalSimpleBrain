import SwiftUI

/// What the full-screen editor opens with.
struct NoteEditorTarget: Identifiable {
    let id = UUID()
    /// The saved note being edited, or nil for a new note.
    let entry: JournalEntry?
    let content: NoteContent
    /// The content was left unsaved when the app last closed.
    let isRecovered: Bool
}

/// Full-screen editor for a new or existing note. Unsaved content is kept as a draft while the editor is
/// open, so it survives the app being closed.
struct NoteEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let target: NoteEditorTarget
    @State private var content: NoteContent
    @State private var isWorking = false
    @State private var confirmingDeletion = false
    @State private var confirmingDiscard = false
    @State private var tagPrompt: TagNamePrompt?
    @State private var problem: String?
    @FocusState private var focusedField: Field?

    private enum Field { case title, text }

    private var entry: JournalEntry? { target.entry }
    private var library: NoteLibrary { app.library }

    private var hasChanges: Bool {
        guard let entry else { return !content.isEmpty || content.tagID != nil }
        return !content.isSame(as: entry.content)
    }

    init(target: NoteEditorTarget) {
        self.target = target
        _content = State(initialValue: target.content)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if target.isRecovered {
                    Label("Restored from your last session. Save to keep it.", systemImage: "clock.arrow.circlepath")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                titleField
                tagMenu
                Divider()
                textField
            }
            .padding([.horizontal, .top])
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
            .disabled(isWorking)
            .navigationTitle(entry == nil ? "New Note" : "Edit Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .alert("Discard Your Changes?", isPresented: $confirmingDiscard) {
                Button("Keep Editing", role: .cancel) {}
                Button("Discard Changes", role: .destructive, action: close)
            }
            .alert("Delete This Note?", isPresented: $confirmingDeletion) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive, action: delete)
            } message: {
                Text("Saved Ask answers stay in history.")
            }
            .problemAlert("Couldn’t Update Note", message: $problem)
            .tagNamePrompt($tagPrompt) { content.tagID = $0.id }
        }
        .task { if entry == nil, !target.isRecovered { focusedField = .title } }
        .task(id: draftKey) {
            // Typing restarts this task, so the draft is written once the user pauses.
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            keepDraft()
        }
        .onChange(of: scenePhase) { if scenePhase != .active { keepDraft() } }
    }

    private var titleField: some View {
        TextField("Title (optional)", text: $content.title, axis: .vertical)
            .font(.title.weight(.bold))
            .focused($focusedField, equals: .title)
            .submitLabel(.next)
            .onChange(of: content.title) {
                // A multi-line field inserts a line break for Return. A title has one line, so move on instead.
                guard content.title.contains(where: \.isNewline) else { return }
                content.title = content.title.split(whereSeparator: \.isNewline).joined(separator: " ")
                focusedField = .text
            }
            .accessibilityLabel("Title")
    }

    private var tagMenu: some View {
        Menu {
            Picker("Tag", selection: $content.tagID) {
                Text("No Tag").tag(UUID?.none)
                ForEach(library.tags) { tag in
                    Text(tag.name).tag(UUID?.some(tag.id))
                }
            }
            .pickerStyle(.inline)
            Button("New Tag…", systemImage: "plus") { tagPrompt = .create }
        } label: {
            Label(library.tags.first { $0.id == content.tagID }?.name ?? "Add Tag", systemImage: "tag")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Tag")
        .accessibilityValue(library.tags.first { $0.id == content.tagID }?.name ?? "None")
    }

    private var textField: some View {
        TextEditor(text: $content.text)
            .focused($focusedField, equals: .text)
            .scrollContentBackground(.hidden)
            .accessibilityLabel("Note text")
            // Lines the text up with the title, past the editor's own inset.
            .padding(.horizontal, -5)
            .overlay(alignment: .topLeading) {
                if content.text.isEmpty {
                    Text("Write anything")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
                if hasChanges { confirmingDiscard = true } else { close() }
            }
            .keyboardShortcut(.cancelAction)
            .disabled(isWorking)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Save", action: save)
                .keyboardShortcut("s")
                .disabled(isWorking || !hasChanges || content.isEmpty)
        }
        if let entry {
            ToolbarItem(placement: .bottomBar) {
                Button("Delete Note", systemImage: "trash", role: .destructive) { confirmingDeletion = true }
                    .disabled(isWorking)
            }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                // Text only, because a toolbar would show a label as just its icon.
                Button("Ask About This Note") { ask(about: entry) }
                    .disabled(isWorking || hasChanges)
                    .accessibilityHint(hasChanges ? "Save your changes first" : "Starts a channel limited to this note")
            }
        }
    }

    // MARK: Draft

    private struct DraftKey: Equatable {
        let title: String
        let text: String
        let tagID: UUID?
    }

    private var draftKey: DraftKey {
        DraftKey(title: content.title, text: content.text, tagID: content.tagID)
    }

    private func keepDraft() {
        guard !isWorking else { return }
        library.keepDraft(hasChanges ? NoteDraft(entryID: entry?.id, content: content) : nil)
    }

    // MARK: Actions

    /// Closes the editor without saving.
    private func close() {
        isWorking = true
        library.keepDraft(nil)
        dismiss()
    }

    private func save() {
        perform { try await library.save(content, to: entry) }
    }

    private func delete() {
        guard let entry else { return }
        perform { try await library.delete(entry) }
    }

    private func ask(about entry: JournalEntry) {
        perform { try await app.startChannel(about: entry) }
    }

    /// Runs a change and closes the editor. If it fails, the editor stays open with its content.
    private func perform(_ change: @escaping () async throws -> Void) {
        isWorking = true
        Task {
            do {
                try await change()
                dismiss()
            } catch {
                isWorking = false
                problem = Self.explanation(of: error)
            }
        }
    }

    private static func explanation(of error: any Error) -> String {
        switch error {
        case StorageError.titleTooLong: "Shorten the title and save again."
        case StorageError.staleRecord: "This note changed since you opened it. Copy your text, then open the note again."
        default: "Your changes are still here. Try again."
        }
    }
}
