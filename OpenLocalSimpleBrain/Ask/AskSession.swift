import Foundation
import Observation

/// State for Ask: the channel list and the conversation of the channel that is open.
/// One question runs at a time. Opening a different channel stops it, and the question stays as a draft.
@MainActor @Observable
final class AskSession {
    struct SearchResult {
        let query: String
        let notes: [JournalEntry]
    }

    private let store: JournalStore
    private let engine: AnswerEngine
    private let settings: ModelSettings
    /// The running question or search. A request that was replaced no longer matches and is ignored.
    private var request: (id: UUID, task: Task<Void, Never>)?
    private var drafts: [AskChannel.ID: String] = [:]

    private(set) var channels: [AskChannel] = []
    private(set) var channelsState = LoadState.loading
    private(set) var current = AskChannel.general
    private(set) var history: [AskTurn] = []
    private(set) var historyState = LoadState.loading
    private(set) var pendingQuestion: String?
    private(set) var searchResult: SearchResult?
    /// Why the last request ended without an answer.
    private(set) var notice: String?
    /// The conversations on screen above the channel list.
    var path: [AskChannel.ID] = []

    init(store: JournalStore, engine: AnswerEngine, settings: ModelSettings) {
        self.store = store
        self.engine = engine
        self.settings = settings
    }

    var draft: String {
        get { drafts[current.id, default: ""] }
        set { drafts[current.id] = newValue }
    }

    var isWorking: Bool { request != nil }
    var isAnswering: Bool { pendingQuestion != nil }
    var isDraftTooLong: Bool { draft.utf8.count > AskTurn.maximumQuestionBytes }
    var canSearch: Bool { !isWorking && !draft.isBlank && !isDraftTooLong }
    var canAsk: Bool { canSearch && historyState == .loaded && unavailableReason == nil }
    var unavailableReason: String? { settings.model.unavailableReason }
    /// Where questions are sent, if not to Apple's on-device model.
    var endpointAddress: String? {
        DevelopmentOptions.usesSyntheticModel ? nil : settings.activeEndpoint?.baseURL.absoluteString
    }

    // MARK: Channels

    func channel(id: AskChannel.ID) -> AskChannel? {
        id == AskChannel.generalID ? .general : channels.first { $0.id == id }
    }

    func loadChannels() async {
        do {
            channels = try await store.channels()
            channelsState = .loaded
            if let latest = channel(id: current.id) { current = latest } else { show(.general) }
        } catch {
            channelsState = .failed
        }
    }

    func createChannel(name: String, noteIDs: [UUID]?) async throws {
        let channel = try await store.createChannel(name: name, noteIDs: noteIDs)
        await loadChannels()
        path = [channel.id]
    }

    /// Creates a channel limited to one note, named after it, and opens it.
    func createChannel(about entry: JournalEntry) async throws {
        try await createChannel(name: entry.headline.prefix(jsonBytes: 60), noteIDs: [entry.id])
    }

    func update(_ channel: AskChannel, name: String, noteIDs: [UUID]?) async throws {
        try await store.update(channel, name: name, noteIDs: noteIDs)
        await loadChannels()
    }

    func delete(_ channel: AskChannel) async throws {
        if channel.id == current.id { abandonRequest() }
        try await store.delete(channel)
        drafts[channel.id] = nil
        path.removeAll { $0 == channel.id }
        if channel.id == current.id { show(.general) }
        await loadChannels()
    }

    // MARK: Conversation

    /// Shows a channel's conversation.
    func open(_ id: AskChannel.ID) async {
        if channelsState != .loaded { await loadChannels() }
        guard !Task.isCancelled else { return }
        guard let channel = channel(id: id) else {
            path.removeAll { $0 == id }
            return
        }
        if channel.id != current.id { show(channel) }
        await loadHistory()
    }

    func loadHistory() async {
        // While a question runs, the history on screen is already current.
        guard !isWorking || historyState != .loaded else { return }
        let channel = current
        do {
            let turns = try await store.turns(in: channel)
            guard channel.id == current.id else { return }
            history = turns
            historyState = .loaded
        } catch {
            if channel.id == current.id { historyState = .failed }
        }
    }

    func clearConversation() async throws {
        abandonRequest()
        try await store.clearConversation(in: current)
        clearResults()
        history = []
        await loadHistory()
    }

    /// Asks the draft. The answer is saved before it is shown.
    func ask() {
        guard canAsk else { return }
        let question = draft
        let channel = current
        let model = settings.model
        draft = ""
        clearResults()
        pendingQuestion = question
        begin { [engine] in
            let turn = try await engine.answer(question, in: channel, using: model)
            return { $0.history.append(turn) }
        } onFailure: { session, error in
            // Return the question to the composer unless the user has started another.
            if session.drafts[channel.id, default: ""].isEmpty { session.drafts[channel.id] = question }
            return Self.explanation(of: error) ?? "Couldn’t answer this time. Try again, or search your notes."
        }
    }

    /// Finds notes that contain the draft's words, without a model and without saving anything.
    func search() {
        guard canSearch else { return }
        let query = draft
        let channel = current
        clearResults()
        begin { [store] in
            let notes = try await store.keywordMatches(for: SearchTerms.words(in: query), in: channel, limit: 12)
            return { $0.searchResult = SearchResult(query: query, notes: notes) }
        } onFailure: { _, _ in
            "Couldn’t search your notes. Try again."
        }
    }

    func stop() {
        request?.task.cancel()
    }

    /// Forgets everything after the journal was replaced.
    func reset() {
        path = []
        drafts = [:]
        channels = []
        channelsState = .loading
        show(.general)
    }

    // MARK: Requests

    /// Runs one request. `work` returns how to show its result.
    private func begin(
        _ work: @escaping () async throws -> @MainActor (AskSession) -> Void,
        onFailure: @escaping @MainActor (AskSession, any Error) -> String
    ) {
        let id = UUID()
        let task = Task {
            do {
                let showResult = try await work()
                if end(id) { showResult(self) }
            } catch {
                let explanation = onFailure(self, error)
                let wasStopped = Task.isCancelled
                if end(id) { notice = wasStopped ? "Stopped. Your question is still here." : explanation }
            }
        }
        request = (id, task)
    }

    /// Ends the request if it is still the current one.
    private func end(_ id: UUID) -> Bool {
        guard request?.id == id else { return false }
        request = nil
        pendingQuestion = nil
        return true
    }

    /// Cancels the running request and stops listening to it.
    private func abandonRequest() {
        request?.task.cancel()
        request = nil
        pendingQuestion = nil
    }

    private func show(_ channel: AskChannel) {
        abandonRequest()
        clearResults()
        current = channel
        history = []
        historyState = .loading
    }

    private func clearResults() {
        searchResult = nil
        notice = nil
    }

    private static func explanation(of error: any Error) -> String? {
        switch error {
        case StorageError.staleRecord: "A source changed while this was being answered. Ask again."
        case let error as JournalModelError: error.errorDescription
        case let error as EndpointError: error.errorDescription
        default: nil
        }
    }
}
