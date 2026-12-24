import SwiftUI

/// One channel's conversation. Questions sit on the right and answers on the left.
struct ConversationView: View {
    @Bindable var session: AskSession
    let channelID: AskChannel.ID
    @State private var isEditingChannel = false
    @State private var channelToDelete: AskChannel?
    @State private var isConfirmingClear = false
    @State private var problem: String?

    private var channel: AskChannel { session.channel(id: channelID) ?? .general }
    private var isEmpty: Bool { session.history.isEmpty && !session.isWorking && session.searchResult == nil }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
                    header
                    conversation { turn in
                        if turn.id == session.history.last?.id {
                            scrollToBottom(proxy)
                        } else {
                            // Without an anchor this scrolls only as far as needed to show the whole answer.
                            withAnimation { proxy.scrollTo(turn.id) }
                        }
                    }
                    Color.clear.frame(height: 1).id(Self.bottom)
                }
                .padding()
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.bottom)
            .defaultScrollAnchor(isEmpty ? .center : .top, for: .alignment)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.history.count) { scrollToBottom(proxy) }
            .onChange(of: session.pendingQuestion) { scrollToBottom(proxy) }
            .onChange(of: session.searchResult?.query) { scrollToBottom(proxy) }
            .onChange(of: session.notice) { scrollToBottom(proxy) }
        }
        .safeAreaInset(edge: .bottom) {
            QuestionComposer(session: session, prompt: channel.isScoped ? "Ask about the chosen notes" : "Ask about your notes")
        }
        .navigationTitle(channel.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { menu }
        .task(id: channelID) { await session.open(channelID) }
        .sheet(isPresented: $isEditingChannel) { ChannelEditor(session: session, channel: channel) }
        .channelDeletionAlert($channelToDelete, session: session)
        .alert("Clear This Conversation?", isPresented: $isConfirmingClear) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Conversation", role: .destructive, action: clear)
        } message: {
            Text("Every question and answer in “\(channel.name)” will be deleted. Your notes are not affected.")
        }
        .problemAlert("Couldn’t Clear Conversation", message: $problem)
    }

    private var menu: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu("Channel", systemImage: "ellipsis") {
                if !channel.isGeneral {
                    Button("Edit Channel", systemImage: "pencil") { isEditingChannel = true }
                }
                Button("Clear Conversation", systemImage: "eraser", role: .destructive) { isConfirmingClear = true }
                    .disabled(session.history.isEmpty)
                if !channel.isGeneral {
                    Button("Delete Channel", systemImage: "trash", role: .destructive) { channelToDelete = channel }
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            if DevelopmentOptions.usesSyntheticModel {
                Text("Synthetic model · development data")
            }
            if let address = session.endpointAddress {
                Label("Questions are sent to \(address)", systemImage: "network")
            }
            if let notes = channel.noteIDs {
                Button(
                    notes.isEmpty ? "No notes left in this channel. Choose notes." : "Limited to \(notes.count.noteCount)",
                    systemImage: "scope"
                ) { isEditingChannel = true }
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
    private func conversation(onShowSources: @escaping (AskTurn) -> Void) -> some View {
        switch session.historyState {
        case .failed:
            LoadFailureView(title: "Can’t Open Conversation") { await session.loadHistory() }
        case .loading:
            ProgressView("Loading conversation")
        case .loaded where isEmpty:
            ContentUnavailableView(
                "Ask a Question", systemImage: "bubble.left.and.text.bubble.right",
                description: Text(channel.isScoped
                    ? "Answers come only from the notes chosen for this channel."
                    : "Ask anything about your notes. Every answer shows the notes it came from.")
            )
        case .loaded:
            ForEach(session.history) { turn in
                QuestionBubble(text: turn.question, date: turn.createdAt)
                AnswerBubble(turn: turn) { onShowSources(turn) }
                    .id(turn.id)
            }
        }
        if let question = session.pendingQuestion {
            QuestionBubble(text: question, date: nil)
            MessageBubble {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading your notes")
                }
            }
        }
        if let result = session.searchResult {
            SearchResultBubble(result: result)
        }
        if let notice = session.notice {
            Text(notice)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private static let bottom = "bottom"

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo(Self.bottom, anchor: .bottom) }
    }

    private func clear() {
        Task {
            do { try await session.clearConversation() } catch { problem = "Try again." }
        }
    }
}
