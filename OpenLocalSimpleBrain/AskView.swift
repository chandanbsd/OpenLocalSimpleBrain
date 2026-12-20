import SwiftUI

/// The Ask section: a list of channels that opens a conversation.
struct AskView: View {
    @Bindable var session: AskSession
    let openNote: (UUID) -> Void
    @State private var path: [UUID] = []
    @State private var showingNewChannel = false
    @State private var channelToDelete: AskChannel?
    @State private var showingError = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    NavigationLink(value: AskChannel.generalID) {
                        ChannelRow(channel: .general, subtitle: "Ask across all of your notes")
                    }
                }
                Section("Channels") {
                    if session.channelsFailed {
                        Text("Can’t open channels.")
                        Button("Retry") { Task { await session.refreshChannels() } }
                    } else if !session.channelsLoaded {
                        ProgressView("Loading channels")
                    } else if session.channels.isEmpty {
                        Text("Create a channel to ask about chosen notes, or ask about a note from its Ask button.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(session.channels) { channel in
                        NavigationLink(value: channel.id) {
                            ChannelRow(channel: channel, subtitle: Self.subtitle(for: channel))
                        }
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                channelToDelete = channel
                            }
                        }
                    }
                }
            }
            .safeAreaPadding(.bottom, 88)
            .overlay(alignment: .bottomTrailing) {
                Button {
                    showingNewChannel = true
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.semibold))
                        .frame(width: 56, height: 56)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .shadow(radius: 6, y: 3)
                .padding(24)
                .accessibilityLabel("New Channel")
            }
            .navigationTitle("Ask")
            .navigationDestination(for: UUID.self) { id in
                AskConversationView(
                    session: session, channelID: id, openNote: openNote
                )
            }
        }
        .task {
            await session.refreshChannels()
            consumeOpenRequest()
        }
        .onChange(of: session.openRequest) { consumeOpenRequest() }
        .sheet(isPresented: $showingNewChannel) {
            ChannelEditor(session: session, channel: nil) { created in
                if let created { path = [created.id] }
            }
        }
        .alert("Delete This Channel?", isPresented: Binding(
            get: { channelToDelete != nil }, set: { if !$0 { channelToDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Channel", role: .destructive) {
                guard let channel = channelToDelete else { return }
                Task {
                    do { try await session.delete(channel) } catch { showingError = true }
                }
            }
        } message: {
            Text("“\(channelToDelete?.name ?? "")” and its conversation will be deleted. Your notes are not affected.")
        }
        .alert("Couldn’t Update Channels", isPresented: $showingError) {
            Button("OK", role: .cancel) {}
        }
    }

    private func consumeOpenRequest() {
        guard let id = session.openRequest, session.channel(id: id) != nil else { return }
        session.openRequest = nil
        path = [id]
    }

    private static func subtitle(for channel: AskChannel) -> String {
        guard let notes = channel.noteIDs else { return "All notes" }
        return notes.count == 1 ? "1 note" : "\(notes.count) notes"
    }
}

private struct ChannelRow: View {
    let channel: AskChannel
    let subtitle: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(channel.name)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: channel.isGeneral ? "bubble.left.and.bubble.right" : "number")
        }
        .frame(minHeight: 44)
    }
}

/// A saved note's full text, read-only. Shared by Ask, Tags and Word Cloud.
struct OriginalEntryView: View {
    @Environment(\.dismiss) private var dismiss
    let entry: JournalEntry

    var body: some View {
        NavigationStack {
            List {
                Text(entry.createdAt, format: .dateTime.month().day().year().hour().minute())
                    .foregroundStyle(.secondary)
                if let title = entry.title {
                    Text(title).font(.headline).textSelection(.enabled)
                }
                Text(entry.text).textSelection(.enabled)
            }
            .navigationTitle("Original Note")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
