import SwiftUI

/// The Ask section: a list of channels that opens a conversation.
struct AskView: View {
    @Environment(AppModel.self) private var app
    @Bindable var session: AskSession
    @State private var isCreatingChannel = false
    @State private var channelToDelete: AskChannel?

    var body: some View {
        NavigationStack(path: $session.path) {
            List {
                if app.indexer.modelState == .needsDownload { searchModelHint }
                Section {
                    NavigationLink(value: AskChannel.generalID) { ChannelRow(channel: .general) }
                }
                Section("Channels") {
                    switch session.channelsState {
                    case .failed:
                        LoadFailureView(title: "Can’t Open Channels") { await session.loadChannels() }
                    case .loading:
                        ProgressView("Loading channels")
                    case .loaded where session.channels.isEmpty:
                        Text("Create a channel to ask about chosen notes only, or tap Ask in a note.")
                            .foregroundStyle(.secondary)
                    case .loaded:
                        ForEach(session.channels) { channel in
                            NavigationLink(value: channel.id) { ChannelRow(channel: channel) }
                                .swipeActions { deleteButton(for: channel) }
                                .contextMenu { deleteButton(for: channel) }
                        }
                    }
                }
            }
            .floatingButton("New Channel", systemImage: "plus") { isCreatingChannel = true }
            .navigationTitle("Ask")
            .navigationDestination(for: AskChannel.ID.self) { id in
                ConversationView(session: session, channelID: id)
            }
        }
        .task(id: app.library.changeCount) { await session.loadChannels() }
        .sheet(isPresented: $isCreatingChannel) { ChannelEditor(session: session, channel: nil) }
        .channelDeletionAlert($channelToDelete, session: session)
    }

    private var searchModelHint: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Find notes by meaning")
                        .font(.headline)
                    Text("Ask matches words until Apple’s search model is on this iPad. You can download it in Model.")
                        .foregroundStyle(.secondary)
                    Button("Open Model") { app.section = .model }
                        .buttonStyle(.bordered)
                }
                .padding(.vertical, 4)
            } icon: {
                Image(systemName: "sparkle.magnifyingglass")
            }
        }
    }

    private func deleteButton(for channel: AskChannel) -> some View {
        Button("Delete", systemImage: "trash", role: .destructive) { channelToDelete = channel }
    }
}

private struct ChannelRow: View {
    let channel: AskChannel

    private var subtitle: String {
        if channel.isGeneral { return "Ask across all of your notes" }
        return channel.noteIDs?.count.noteCount ?? "All notes"
    }

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: channel.isGeneral ? "bubble.left.and.bubble.right" : "number")
        }
        .frame(minHeight: 44)
    }
}

extension View {
    /// Confirms and deletes a channel with its conversation.
    func channelDeletionAlert(_ channel: Binding<AskChannel?>, session: AskSession) -> some View {
        modifier(ChannelDeletionAlert(channel: channel, session: session))
    }
}

private struct ChannelDeletionAlert: ViewModifier {
    @Binding var channel: AskChannel?
    let session: AskSession
    @State private var problem: String?

    func body(content: Content) -> some View {
        content
            .alert("Delete This Channel?", isPresented: .presence(of: $channel), presenting: channel) { channel in
                Button("Cancel", role: .cancel) {}
                Button("Delete Channel", role: .destructive) {
                    Task {
                        do { try await session.delete(channel) } catch { problem = "Try again." }
                    }
                }
            } message: { channel in
                Text("“\(channel.name)” and its conversation will be deleted. Your notes are not affected.")
            }
            .problemAlert("Couldn’t Delete Channel", message: $problem)
    }
}
