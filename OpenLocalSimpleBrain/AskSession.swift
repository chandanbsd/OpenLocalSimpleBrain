import Foundation
import Observation

struct AskPrompt: Encodable, Sendable {
    struct Evidence: Encodable, Sendable {
        let label: String
        let capturedAt: String
        let excerpt: String
    }

    struct PriorTurn: Encodable, Sendable {
        let question: String
        let answer: String
    }

    let question: String
    let evidence: [Evidence]
    let recentConversation: [PriorTurn]
}

struct ModelAnswer: Sendable {
    let text: String
    let labels: [String]
}

/// State for Ask: the channel list and the conversation of the channel that is open.
/// One request runs at a time. Leaving a channel cancels its request, and the draft stays.
@MainActor @Observable
final class AskSession {
    private static let maximumEvidence = 6
    private static let candidatePool = 10

    private let store: JournalStore
    private let settings: ModelSettings
    private let embedder: NoteEmbedder
    private var work: Task<Void, Never>?
    private var drafts: [UUID: String] = [:]
    private(set) var channels: [AskChannel] = []
    private(set) var channelsLoaded = false
    private(set) var channelsFailed = false
    private(set) var current = AskChannel.general
    private(set) var history: [AskTurn] = []
    private(set) var pendingQuestion: String?
    private(set) var matches: [JournalEntry]?
    private(set) var matchesQuery = ""
    private(set) var message: String?
    private(set) var loaded = false
    private(set) var historyFailed = false
    /// A channel the Ask section should open as soon as it is on screen.
    var openRequest: UUID?

    var draft: String {
        get { drafts[current.id] ?? "" }
        set { drafts[current.id] = newValue }
    }

    var isWorking: Bool { work != nil }
    var unavailableReason: String? { settings.model.unavailableReason }
    var endpointAddress: String? {
        JournalRuntime.usesSyntheticModel ? nil : settings.activeEndpoint?.baseURL.absoluteString
    }
    var draftTooLong: Bool { draft.utf8.count > 1_200 }

    init(store: JournalStore, settings: ModelSettings, embedder: NoteEmbedder) {
        self.store = store
        self.settings = settings
        self.embedder = embedder
    }

    func channel(id: UUID) -> AskChannel? {
        id == AskChannel.generalID ? .general : channels.first { $0.id == id }
    }

    func refreshChannels() async {
        do {
            let latest = try await store.channels()
            guard !Task.isCancelled else { return }
            channels = latest
            channelsLoaded = true
            channelsFailed = false
            if !current.isGeneral {
                current = channel(id: current.id) ?? .general
            }
        } catch {
            if !Task.isCancelled { channelsFailed = true }
        }
    }

    /// Opens a channel's conversation. Moving to a different channel stops a running request.
    func open(_ id: UUID) async {
        let target = channel(id: id) ?? .general
        if target.id != current.id {
            work?.cancel()
            current = target
            history = []
            loaded = false
            historyFailed = false
            matches = nil
            message = nil
        }
        await refreshHistory()
    }

    func refreshHistory() async {
        guard work == nil else { return }
        let channel = current
        do {
            let turns = try await store.askHistory(in: channel)
            guard !Task.isCancelled, work == nil, channel.id == current.id else { return }
            history = turns
            loaded = true
            historyFailed = false
        } catch {
            if channel.id == current.id { historyFailed = true }
        }
    }

    func createChannel(name: String, noteIDs: [UUID]?) async throws -> AskChannel {
        let generation = await store.datasetGeneration
        let channel = try await store.createChannel(name: name, noteIDs: noteIDs, generation: generation)
        await refreshChannels()
        return channel
    }

    /// Creates a channel limited to one note and asks the Ask section to open it.
    func askAbout(_ entry: JournalEntry) async throws {
        let name = entry.headline.trimmingCharacters(in: .whitespacesAndNewlines)
        let channel = try await createChannel(
            name: String(name.prefix(60)).isEmpty ? "Untitled note" : String(name.prefix(60)),
            noteIDs: [entry.id]
        )
        openRequest = channel.id
    }

    func update(_ channel: AskChannel, name: String, noteIDs: [UUID]?) async throws {
        let generation = await store.datasetGeneration
        _ = try await store.updateChannel(channel, name: name, noteIDs: noteIDs, generation: generation)
        await refreshChannels()
    }

    func delete(_ channel: AskChannel) async throws {
        if channel.id == current.id { work?.cancel() }
        let generation = await store.datasetGeneration
        try await store.deleteChannel(channel, generation: generation)
        drafts[channel.id] = nil
        if channel.id == current.id {
            current = .general
            history = []
            loaded = false
        }
        await refreshChannels()
    }

    func start(searchOnly: Bool) {
        guard work == nil, !draftTooLong, !draft.allSatisfy(\.isWhitespace) else { return }
        let submitted = draft
        let channel = current
        let model = settings.model
        matches = nil
        message = nil
        if !searchOnly { pendingQuestion = submitted }
        work = Task {
            defer {
                work = nil
                pendingQuestion = nil
            }
            do {
                if searchOnly {
                    let found = try await store.searchEntries(for: [submitted], in: channel)
                    guard channel.id == current.id else { return }
                    matches = found
                    matchesQuery = submitted
                } else {
                    let turn = try await respond(to: submitted, in: channel, using: model)
                    guard channel.id == current.id else { return }
                    history.append(turn)
                    if draft.utf8.elementsEqual(submitted.utf8) { draft = "" }
                }
            } catch {
                guard channel.id == current.id else { return }
                if Task.isCancelled {
                    message = "Request cancelled."
                } else if case StorageError.changedEntry = error {
                    message = "A source changed during the request. Ask again for current evidence."
                } else if case JournalModelError.invalidResponse = error {
                    message = "The model returned an answer with invalid sources. Try again."
                } else {
                    message = model.unavailableReason ?? (error as? EndpointError)?.errorDescription ?? (searchOnly
                        ? "Couldn’t search your notes. Try again."
                        : "Couldn’t answer on this iPad. Try asking again or search your notes.")
                }
            }
        }
    }

    func cancel() {
        work?.cancel()
    }

    func clearForRestoredArchive() {
        work?.cancel()
        channels = []
        channelsLoaded = false
        current = .general
        history = []
        matches = nil
        message = nil
        loaded = false
        historyFailed = false
        drafts = [:]
        openRequest = nil
    }

    func resolve(_ citation: AskCitation) async throws -> JournalEntry? {
        try await store.source(for: citation)
    }

    func currentEntry(id: UUID) async throws -> JournalEntry? {
        try await store.entry(id: id)
    }

    func allNotes() async throws -> [JournalEntry] {
        try await store.entries()
    }

    /// A note offered to the model, with the part of it that matched.
    private struct Candidate {
        let entry: JournalEntry
        /// A verbatim part of the note's text. Empty for a note that has only a title.
        let passage: String

        var modelText: String {
            let body = passage.isEmpty ? "" : passage
            guard let title = entry.title else { return body }
            return body.isEmpty ? title : title + ": " + body
        }
    }

    private func respond(
        to question: String, in channel: AskChannel, using model: any JournalModel
    ) async throws -> AskTurn {
        let generation = await store.datasetGeneration
        let previous = try await store.recentAskContext(in: channel)
        let turnChannelID = channel.isGeneral ? nil : channel.id

        // Evidence comes from this question alone. Earlier turns only help a follow-up that has no
        // searchable words of its own, such as “why?”, so one topic never leaks into the next.
        let followUp = JournalStore.searchTerms(in: [question]).isEmpty
        let phrases = followUp ? previous.map(\.question) + [question] : [question]
        var candidates = try await retrieve(phrases: phrases, in: channel)
        var ids = Set(candidates.map(\.entry.id))
        if followUp {
            for citation in previous.reversed().flatMap(\.citations) where candidates.count < Self.candidatePool {
                if let entry = try await store.source(for: citation), ids.insert(entry.id).inserted {
                    candidates.append(Candidate(entry: entry, passage: citation.excerpt ?? ""))
                }
            }
        }
        // Short lists are filled with recent notes, or the chosen notes of a limited channel,
        // so the model can judge them. The ranking step discards the ones that do not help.
        if candidates.count < Self.candidatePool {
            for entry in try await store.recentEntries(in: channel, limit: Self.candidatePool)
            where candidates.count < Self.candidatePool && ids.insert(entry.id).inserted {
                candidates.append(Candidate(entry: entry, passage: Self.bounded(entry.text[...], bytes: 700)))
            }
        }

        var selected = Array(candidates.prefix(Self.maximumEvidence))
        if !candidates.isEmpty {
            let ranking = RankPrompt(
                question: Self.bounded(question[...], bytes: 1_200),
                candidates: candidates.enumerated().map {
                    RankPrompt.Candidate(number: $0.offset + 1, text: Self.bounded($0.element.modelText[...], bytes: 500))
                }
            )
            // Ranking only sharpens the order. If it fails, the best retrieval results are used.
            if let picked = try? await model.rank(ranking) {
                selected = picked.prefix(Self.maximumEvidence).map { candidates[$0 - 1] }
            }
            try Task.checkCancellation()
        }

        let turn: AskTurn
        var references: [AskCitation] = []
        if candidates.isEmpty || selected.isEmpty {
            let answer = channel.isScoped && candidates.isEmpty
                ? "This channel has no notes left. Edit the channel to choose notes."
                : "I couldn’t find notes that answer this."
            turn = AskTurn(
                id: UUID(), question: question, answer: answer, createdAt: .now,
                citations: [], channelID: turnChannelID
            )
        } else {
            let budget = max(560, min(1_600, 4_800 / selected.count))
            let shown = selected.map { Self.bounded($0.passage[...], bytes: budget) }
            references = zip(selected, shown).map { AskCitation(entry: $0.entry, excerpt: $1.isEmpty ? nil : $1) }
            let prompt = AskPrompt(
                question: Self.bounded(question[...], bytes: 1_200),
                evidence: selected.indices.map { index in
                    let candidate = selected[index]
                    return AskPrompt.Evidence(
                        label: "S\(index + 1)", capturedAt: candidate.entry.createdAt.ISO8601Format(),
                        excerpt: Candidate(entry: candidate.entry, passage: shown[index]).modelText
                    )
                },
                recentConversation: previous.map {
                    AskPrompt.PriorTurn(
                        question: Self.bounded($0.question[...], bytes: 220),
                        answer: Self.bounded($0.answer[...], bytes: 340)
                    )
                }
            )
            let response = try await model.synthesize(prompt)
            let byLabel = Dictionary(uniqueKeysWithValues: zip(prompt.evidence.map(\.label), references))
            guard response.labels.count <= byLabel.count,
                  response.labels.allSatisfy({ byLabel[$0] != nil }) else {
                throw JournalModelError.invalidResponse
            }
            var seen: Set<UUID> = []
            let citations = response.labels.compactMap { byLabel[$0] }.filter { seen.insert($0.entryID).inserted }
            turn = AskTurn(
                id: UUID(), question: question,
                answer: citations.isEmpty ? "I couldn’t find enough evidence to answer." : response.text,
                createdAt: .now, citations: citations, channelID: turnChannelID
            )
        }
        let contextReferences = previous.flatMap(\.citations)
        try await store.saveAskTurn(turn, evidence: references + contextReferences, generation: generation)
        return turn
    }

    /// Finds candidate notes by combining keyword search with similarity search over the vector index.
    /// Each method ranks notes and the ranks are merged, so a note found by both rises to the top.
    private func retrieve(phrases: [String], in channel: AskChannel) async throws -> [Candidate] {
        let keyword = try await store.searchEntries(for: phrases, limit: 20, in: channel)

        var vector: [VectorMatch] = []
        let queryText = String(phrases.joined(separator: " ").prefix(1_000))
        let language = NoteEmbedder.dominantLanguage(of: queryText)
        var query = try? await embedder.embed(queryText, language: language)
        if query == nil { query = try? await embedder.embed(queryText, language: .english) }
        if let query {
            vector = try await store.vectorMatches(for: query.vector, modelID: query.modelID, in: channel, limit: 20)
        }

        var score: [UUID: Double] = [:]
        for (rank, entry) in keyword.enumerated() { score[entry.id, default: 0] += 1 / Double(61 + rank) }
        for (rank, match) in vector.enumerated() { score[match.entryID, default: 0] += 1 / Double(61 + rank) }
        let passages = Dictionary(vector.map { ($0.entryID, $0.passage) }) { first, _ in first }
        let known = Dictionary(keyword.map { ($0.id, $0) }) { first, _ in first }
        let terms = JournalStore.searchTerms(in: phrases)

        var result: [Candidate] = []
        for (id, _) in score.sorted(by: { ($0.value, $1.key.uuidString) > ($1.value, $0.key.uuidString) }).prefix(Self.candidatePool) {
            var found = known[id]
            if found == nil { found = try await store.entry(id: id) }
            guard let entry = found else { continue }
            let passage = passages[id] ?? Self.excerpt(from: entry.text, matching: terms, bytes: 700)
            result.append(Candidate(entry: entry, passage: passage))
        }
        return result
    }

    /// A window of the note around the first matching word, or its start. It is always a verbatim substring.
    private static func excerpt(from text: String, matching terms: [String], bytes: Int) -> String {
        for term in terms.sorted(by: { $0.count > $1.count }) {
            let escaped = NSRegularExpression.escapedPattern(for: term)
            let pattern = "(?<![\\p{L}\\p{N}])" + escaped
            if let hit = text.range(
                of: term.count < 3 ? pattern + "(?![\\p{L}\\p{N}])" : pattern,
                options: [.regularExpression, .caseInsensitive]
            ) {
                let start = text.index(hit.lowerBound, offsetBy: -80, limitedBy: text.startIndex) ?? text.startIndex
                return bounded(text[start...], bytes: bytes)
            }
        }
        return bounded(text[...], bytes: bytes)
    }

    private static func bounded(_ text: Substring, bytes: Int) -> String {
        let scalars = text.unicodeScalars
        var size = 0
        var end = scalars.startIndex
        while end != scalars.endIndex {
            let scalar = scalars[end]
            let encodedSize = switch scalar.value {
            case 0...31: 6
            case 34, 47, 92: 2
            default: scalar.utf8.count
            }
            if size + encodedSize > bytes { break }
            size += encodedSize
            scalars.formIndex(after: &end)
        }
        return String(scalars[..<end])
    }
}
