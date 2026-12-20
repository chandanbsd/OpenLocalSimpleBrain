import SwiftUI

/// One channel's conversation. Questions sit on the right and answers on the left.
/// An answer's sources expand to show the part of each note that was used.
struct AskConversationView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var session: AskSession
    let channelID: UUID
    let openNote: (UUID) -> Void
    @State private var expanded: Set<UUID> = []
    @State private var editingChannel = false
    @State private var confirmingDeletion = false
    @State private var showingError = false

    private var channel: AskChannel { session.channel(id: channelID) ?? .general }
    private var inputIsUnavailable: Bool { session.draft.allSatisfy(\.isWhitespace) || session.draftTooLong }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    header
                    conversation
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding()
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: session.history.count) { scrollToBottom(proxy) }
            .onChange(of: session.pendingQuestion) { scrollToBottom(proxy) }
            .onChange(of: session.matches?.count) { scrollToBottom(proxy) }
            .onChange(of: session.message) { scrollToBottom(proxy) }
        }
        .safeAreaInset(edge: .bottom) { composer }
        .navigationTitle(channel.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !channel.isGeneral {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Channel", systemImage: "ellipsis.circle") {
                        Button("Edit Channel", systemImage: "pencil") { editingChannel = true }
                        Button("Delete Channel", systemImage: "trash", role: .destructive) {
                            confirmingDeletion = true
                        }
                    }
                }
            }
        }
        .task(id: channelID) { await session.open(channelID) }
        .sheet(isPresented: $editingChannel) {
            ChannelEditor(session: session, channel: channel) { _ in }
        }
        .alert("Delete This Channel?", isPresented: $confirmingDeletion) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Channel", role: .destructive) {
                Task {
                    do {
                        try await session.delete(channel)
                        dismiss()
                    } catch {
                        showingError = true
                    }
                }
            }
        } message: {
            Text("“\(channel.name)” and its conversation will be deleted. Your notes are not affected.")
        }
        .alert("Couldn’t Delete Channel", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var header: some View {
        VStack(spacing: 4) {
            if JournalRuntime.usesSyntheticModel {
                Text("Synthetic model · development data")
            }
            if let address = session.endpointAddress {
                Text("Model endpoint: \(address)")
            }
            if let notes = channel.noteIDs {
                Button {
                    editingChannel = true
                } label: {
                    Label(
                        notes.isEmpty
                            ? "No notes left in this channel. Choose notes."
                            : "Limited to \(notes.count == 1 ? "1 note" : "\(notes.count) notes")",
                        systemImage: "scope"
                    )
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Text("Answers use all of your notes.")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var conversation: some View {
        if session.historyFailed {
            ContentUnavailableView {
                Label("Can’t Open Conversation", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("Retry") { Task { await session.refreshHistory() } }
            }
        } else if !session.loaded {
            ProgressView("Loading conversation")
        } else if session.history.isEmpty, session.pendingQuestion == nil, session.matches == nil {
            ContentUnavailableView(
                "Ask a Question", systemImage: "bubble.left.and.text.bubble.right",
                description: Text(channel.isScoped
                    ? "Answers come only from the notes chosen for this channel."
                    : "Ask anything about your notes.")
            )
        }

        ForEach(session.history) { turn in
            QuestionBubble(text: turn.question, date: turn.createdAt)
            AnswerBubble(turn: turn, session: session, expanded: $expanded, openNote: openNote)
        }
        if let pending = session.pendingQuestion {
            QuestionBubble(text: pending, date: nil)
            HStack {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Thinking")
                }
                .padding(14)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Spacer(minLength: 80)
            }
        }
        if let matches = session.matches {
            SearchResultsBubble(query: session.matchesQuery, matches: matches, openNote: openNote)
        }
        if let message = session.message {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            VStack(spacing: 4) {
                if session.draftTooLong {
                    Text("Shorten your question to continue.")
                }
                if let reason = session.unavailableReason {
                    Text(reason)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: 10) {
                TextField(
                    channel.isScoped ? "Ask about the chosen notes" : "Ask about your notes",
                    text: $session.draft, axis: .vertical
                )
                .lineLimit(1...5)
                .onKeyPress(.return, phases: .down) { press in
                    // A hardware Return sends. Shift-Return adds a line.
                    guard !press.modifiers.contains(.shift) else { return .ignored }
                    guard canSend else { return .handled }
                    send()
                    return .handled
                }
                .disabled(session.isWorking)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                Button("Search Notes", systemImage: "magnifyingglass") {
                    session.start(searchOnly: true)
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .frame(width: 44, height: 44)
                .disabled(inputIsUnavailable || session.isWorking)

                if session.isWorking {
                    Button("Stop", systemImage: "stop.circle.fill") { session.cancel() }
                        .labelStyle(.iconOnly)
                        .font(.largeTitle)
                        .frame(width: 44, height: 44)
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                        .labelStyle(.iconOnly)
                        .font(.largeTitle)
                        .frame(width: 44, height: 44)
                        .disabled(!canSend)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var canSend: Bool {
        !inputIsUnavailable && session.loaded && session.unavailableReason == nil
            && !session.isWorking
    }

    private func send() {
        guard canSend else { return }
        session.start(searchOnly: false)
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
    }
}

private struct QuestionBubble: View {
    let text: String
    let date: Date?

    var body: some View {
        HStack {
            Spacer(minLength: 80)
            VStack(alignment: .trailing, spacing: 4) {
                Text(text)
                    .textSelection(.enabled)
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                if let date {
                    Text(date, format: .dateTime.month().day().hour().minute())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You asked: \(text)")
    }
}

private struct AnswerBubble: View {
    let turn: AskTurn
    let session: AskSession
    @Binding var expanded: Set<UUID>
    let openNote: (UUID) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 10) {
                Text(turn.answer)
                    .textSelection(.enabled)
                if !turn.citations.isEmpty {
                    DisclosureGroup(isExpanded: Binding(
                        get: { expanded.contains(turn.id) },
                        set: { if $0 { expanded.insert(turn.id) } else { expanded.remove(turn.id) } }
                    )) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(turn.citations, id: \.self) { citation in
                                EvidenceCard(citation: citation, session: session, openNote: openNote)
                            }
                        }
                        .padding(.top, 8)
                    } label: {
                        Label(
                            turn.citations.count == 1 ? "1 source" : "\(turn.citations.count) sources",
                            systemImage: "doc.text.magnifyingglass"
                        )
                        .font(.subheadline.weight(.medium))
                    }
                }
            }
            .padding(14)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Spacer(minLength: 80)
        }
    }
}

/// The saved part of a note that supported an answer, with a way to open the note.
private struct EvidenceCard: View {
    let citation: AskCitation
    let session: AskSession
    let openNote: (UUID) -> Void
    @State private var current: JournalEntry?
    @State private var resolved = false
    @State private var failed = false

    private var excerpt: String {
        citation.excerpt ?? current?.text ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(current?.headline.isEmpty == false ? current!.headline : "Note")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(citation.createdAt, format: .dateTime.month().day().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .top, spacing: 8) {
                Capsule().fill(Color.accentColor).frame(width: 3)
                Text(excerpt.isEmpty ? "No excerpt was saved for this source." : excerpt)
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let current {
                if current.revision != citation.revision {
                    Label("This note was edited after the answer.", systemImage: "clock.arrow.circlepath")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Open Note", systemImage: "arrow.up.right.square") { openNote(current.id) }
                    .font(.subheadline)
            } else if resolved {
                Label(failed ? "Couldn’t load this note." : "This note was deleted.", systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .task(id: citation) {
            do {
                current = try await session.currentEntry(id: citation.entryID)
                failed = false
            } catch {
                failed = true
            }
            resolved = true
        }
    }
}

private struct SearchResultsBubble: View {
    let query: String
    let matches: [JournalEntry]
    let openNote: (UUID) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 10) {
                Label("Notes matching “\(query)”", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                if matches.isEmpty {
                    Text("No matching notes found.").foregroundStyle(.secondary)
                }
                ForEach(matches) { note in
                    Button {
                        openNote(note.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note.headline.isEmpty ? "Untitled" : note.headline)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(note.createdAt, format: .dateTime.month().day().year())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Spacer(minLength: 80)
        }
    }
}
