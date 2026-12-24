import SwiftUI

/// Creates a channel or edits an existing one: a name and, optionally, the notes it is limited to.
struct ChannelEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let session: AskSession
    /// The channel to edit, or nil to create one.
    let channel: AskChannel?
    @State private var name: String
    @State private var isLimited: Bool
    @State private var selection: Set<UUID>
    @State private var filter = NoteFilter()
    @State private var visibleNotes: [JournalEntry] = []
    @State private var isSaving = false
    @State private var isConfirmingDiscard = false
    @State private var problem: String?

    init(session: AskSession, channel: AskChannel?) {
        self.session = session
        self.channel = channel
        _name = State(initialValue: channel?.name ?? "")
        _isLimited = State(initialValue: channel?.isScoped ?? false)
        _selection = State(initialValue: Set(channel?.noteIDs ?? []))
    }

    private var hasChanges: Bool {
        guard let channel else { return !name.isBlank || isLimited }
        return name.trimmingCharacters(in: .whitespacesAndNewlines) != channel.name
            || isLimited != channel.isScoped || (isLimited && selection != Set(channel.noteIDs ?? []))
    }

    private var canSave: Bool {
        AskChannel.normalized(name) != nil && (!isLimited || !selection.isEmpty) && hasChanges && !isSaving
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    TextField("Channel name", text: $name)
                }
                Section {
                    Toggle("Limit to specific notes", isOn: $isLimited)
                } footer: {
                    Text(isLimited
                        ? "Every question in this channel uses only the notes you choose."
                        : "Without a limit, questions in this channel use all of your notes.")
                }
                if isLimited {
                    Section("Notes (\(selection.count) selected)") {
                        TextField("Search notes", text: $filter.query)
                        if app.library.entries.isEmpty {
                            Text("Write a note first.").foregroundStyle(.secondary)
                        }
                        ForEach(visibleNotes) { note in
                            SelectableNote(note: note, isSelected: selection.contains(note.id)) {
                                selection.formSymmetricDifference([note.id])
                            }
                        }
                    }
                }
            }
            .navigationTitle(channel == nil ? "New Channel" : "Edit Channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(channel == nil ? "Create" : "Save", action: save)
                        .disabled(!canSave)
                }
            }
            .alert("Discard Your Changes?", isPresented: $isConfirmingDiscard) {
                Button("Keep Editing", role: .cancel) {}
                Button("Discard Changes", role: .destructive) { dismiss() }
            }
            .problemAlert("Couldn’t Save Channel", message: $problem)
        }
        .interactiveDismissDisabled(hasChanges || isSaving)
        .task(id: filter) {
            let found = await filter.matches(in: app.library.entries)
            if !Task.isCancelled { visibleNotes = found }
        }
    }

    private func save() {
        // Newest notes first, as listed.
        let noteIDs = isLimited ? app.library.entries.map(\.id).filter(selection.contains) : nil
        isSaving = true
        Task {
            do {
                if let channel {
                    try await session.update(channel, name: name, noteIDs: noteIDs)
                } else {
                    try await session.createChannel(name: name, noteIDs: noteIDs)
                }
                dismiss()
            } catch {
                isSaving = false
                problem = "Your changes are still here. Try again."
            }
        }
    }
}

private struct SelectableNote: View {
    let note: JournalEntry
    let isSelected: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                NoteSummary(note: note)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
