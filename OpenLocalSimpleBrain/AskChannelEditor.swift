import SwiftUI

/// Creates a channel or edits an existing one: a name and, optionally, the notes it is limited to.
struct ChannelEditor: View {
    @Environment(\.dismiss) private var dismiss
    let session: AskSession
    let channel: AskChannel?
    let didSave: (AskChannel?) -> Void
    @State private var name: String
    @State private var limitsNotes: Bool
    @State private var selection: Set<UUID>
    @State private var notes: [JournalEntry] = []
    @State private var notesLoaded = false
    @State private var notesFailed = false
    @State private var query = ""
    @State private var isSaving = false
    @State private var confirmingDiscard = false
    @State private var showingError = false

    init(session: AskSession, channel: AskChannel?, didSave: @escaping (AskChannel?) -> Void) {
        self.session = session
        self.channel = channel
        self.didSave = didSave
        _name = State(initialValue: channel?.name ?? "")
        _limitsNotes = State(initialValue: channel?.isScoped ?? false)
        _selection = State(initialValue: Set(channel?.noteIDs ?? []))
    }

    private var hasChanges: Bool {
        guard let channel else { return !name.allSatisfy(\.isWhitespace) || limitsNotes }
        return name.trimmingCharacters(in: .whitespacesAndNewlines) != channel.name
            || limitsNotes != channel.isScoped || (limitsNotes && selection != Set(channel.noteIDs ?? []))
    }

    private var canSave: Bool {
        AskChannel.normalized(name) != nil && (!limitsNotes || !selection.isEmpty) && hasChanges && !isSaving
    }

    private var visibleNotes: [JournalEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return notes }
        return notes.filter {
            $0.headline.localizedStandardContains(trimmed) || $0.text.localizedStandardContains(trimmed)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Name") {
                    TextField("Channel name", text: $name)
                }
                Section {
                    Toggle("Limit to specific notes", isOn: $limitsNotes)
                } footer: {
                    Text(limitsNotes
                        ? "Every question in this channel uses only the notes you choose."
                        : "Without a limit, questions in this channel use all of your notes.")
                }
                if limitsNotes {
                    Section("Notes (\(selection.count) selected)") {
                        TextField("Search notes", text: $query)
                        if notesFailed {
                            Text("Can’t open notes.")
                            Button("Retry") { Task { await loadNotes() } }
                        } else if !notesLoaded {
                            ProgressView("Loading notes")
                        } else if notes.isEmpty {
                            Text("Write a note first.").foregroundStyle(.secondary)
                        }
                        ForEach(visibleNotes) { note in
                            Button {
                                if selection.remove(note.id) == nil { selection.insert(note.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selection.contains(note.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selection.contains(note.id) ? Color.accentColor : .secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(note.headline.isEmpty ? "Untitled" : note.headline)
                                            .lineLimit(2)
                                            .foregroundStyle(.primary)
                                        Text(note.createdAt, format: .dateTime.month().day().year())
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selection.contains(note.id) ? .isSelected : [])
                        }
                    }
                }
            }
            .navigationTitle(channel == nil ? "New Channel" : "Edit Channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { confirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(channel == nil ? "Create" : "Save", action: save)
                        .disabled(!canSave)
                }
            }
            .alert("Discard your changes?", isPresented: $confirmingDiscard) {
                Button("Keep Editing", role: .cancel) {}
                Button("Discard Changes", role: .destructive) { dismiss() }
            }
            .alert("Couldn’t Save Channel", isPresented: $showingError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your changes are still here. Try again.")
            }
            .task(id: limitsNotes) {
                if limitsNotes, !notesLoaded { await loadNotes() }
            }
        }
        .interactiveDismissDisabled(hasChanges || isSaving)
    }

    private func loadNotes() async {
        do {
            notes = try await session.allNotes()
            notesLoaded = true
            notesFailed = false
        } catch {
            if !Task.isCancelled { notesFailed = true }
        }
    }

    private func save() {
        let submittedName = name
        // Keep the user's chosen order stable: newest notes first, as listed.
        let chosen = limitsNotes ? notes.map(\.id).filter(selection.contains) + selection.subtracting(notes.map(\.id)) : nil
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                if let channel {
                    try await session.update(channel, name: submittedName, noteIDs: chosen)
                    didSave(nil)
                } else {
                    let created = try await session.createChannel(name: submittedName, noteIDs: chosen)
                    didSave(created)
                }
                dismiss()
            } catch {
                showingError = true
            }
        }
    }
}
