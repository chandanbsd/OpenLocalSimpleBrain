import Observation
import SwiftUI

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

@MainActor @Observable
final class AskSession {
    private let store: JournalStore
    private let settings: ModelSettings
    private var work: Task<Void, Never>?
    private(set) var history: [AskTurn] = []
    private(set) var matches: [JournalEntry]?
    private(set) var message: String?
    private(set) var loaded = false
    private(set) var historyFailed = false
    var draft = ""

    var isWorking: Bool { work != nil }
    var unavailableReason: String? { settings.model.unavailableReason }
    var endpointAddress: String? {
        JournalRuntime.usesSyntheticModel ? nil : settings.activeEndpoint?.baseURL.absoluteString
    }
    var draftTooLong: Bool { draft.utf8.count > 1_200 }

    init(store: JournalStore, settings: ModelSettings) {
        self.store = store
        self.settings = settings
    }

    func refresh() async {
        guard work == nil else { return }
        matches = nil
        do {
            let turns = try await store.askHistory()
            guard !Task.isCancelled, work == nil else { return }
            history = turns
            loaded = true
            historyFailed = false
        } catch {
            historyFailed = true
        }
    }

    func start(searchOnly: Bool) {
        guard work == nil, !draftTooLong, !draft.allSatisfy(\.isWhitespace) else { return }
        let submitted = draft
        let model = settings.model
        matches = nil
        message = nil
        work = Task {
            defer { work = nil }
            do {
                if searchOnly {
                    matches = try await store.searchEntries(for: [submitted])
                } else {
                    let turn = try await respond(to: submitted, using: model)
                    history.insert(turn, at: 0)
                    if draft.utf8.elementsEqual(submitted.utf8) { draft = "" }
                }
            } catch {
                if Task.isCancelled {
                    message = "Request cancelled."
                } else if case StorageError.changedEntry = error {
                    message = "A source changed during the request. Ask again for current evidence."
                } else if case JournalModelError.invalidResponse = error {
                    message = "The model returned an answer with invalid sources. Try again."
                } else {
                    message = model.unavailableReason ?? (error as? EndpointError)?.errorDescription ?? (searchOnly
                        ? "Couldn’t search your entries. Try again."
                        : "Couldn’t answer on this iPad. Try asking again or search your entries.")
                }
            }
        }
    }

    func cancel() {
        work?.cancel()
    }

    func clearForRestoredArchive() {
        history = []
        matches = nil
        message = nil
        loaded = false
        historyFailed = false
        draft = ""
    }

    func resolve(_ citation: AskCitation) async throws -> JournalEntry? {
        try await store.source(for: citation)
    }

    private func respond(to question: String, using model: any JournalModel) async throws -> AskTurn {
        let generation = await store.datasetGeneration
        let previous = try await store.recentAskContext()
        let phrases = [question] + previous.reversed().map(\.question)
        var candidates = try await store.searchEntries(for: phrases, limit: 4)
        var ids = Set(candidates.map(\.id))

        for entry in try await store.neighboringEntries(for: candidates) where ids.insert(entry.id).inserted {
            candidates.append(entry)
        }
        for citation in previous.reversed().flatMap(\.citations) where candidates.count < 6 {
            if let entry = try await store.source(for: citation), ids.insert(entry.id).inserted {
                candidates.append(entry)
            }
        }

        let references = candidates.map(AskCitation.init(entry:))
        let turn: AskTurn
        if candidates.isEmpty {
            turn = AskTurn(
                id: UUID(), question: question, answer: "No matching entries found.",
                createdAt: .now, citations: []
            )
        } else {
            let terms = JournalStore.searchTerms(in: phrases)
            let prompt = AskPrompt(
                question: Self.bounded(question[...], bytes: 1_200),
                evidence: candidates.enumerated().map { offset, entry in
                    AskPrompt.Evidence(
                        label: "S\(offset + 1)",
                        capturedAt: entry.createdAt.ISO8601Format(),
                        excerpt: Self.excerpt(from: entry.text, matching: terms)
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
            var seen: Set<AskCitation> = []
            let citations = response.labels.compactMap { byLabel[$0] }.filter { seen.insert($0).inserted }
            turn = AskTurn(
                id: UUID(), question: question,
                answer: citations.isEmpty ? "I couldn’t find enough evidence to answer." : response.text,
                createdAt: .now, citations: citations
            )
        }
        let contextReferences = previous.flatMap(\.citations)
        try await store.saveAskTurn(turn, evidence: references + contextReferences, generation: generation)
        return turn
    }

    private static func excerpt(from text: String, matching terms: [String]) -> String {
        for term in terms {
            if let hit = text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) {
                let start = text.index(hit.lowerBound, offsetBy: -80, limitedBy: text.startIndex) ?? text.startIndex
                return bounded(text[start...], bytes: 560)
            }
        }
        return bounded(text[...], bytes: 560)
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

struct AskView: View {
    @Bindable var session: AskSession
    let isProcessingMemories: Bool
    @State private var selectedSource: JournalEntry?
    @State private var sourceMessage: String?

    var body: some View {
        List {
            Section("Question") {
                if JournalRuntime.usesSyntheticModel {
                    Text("Synthetic model · development data").foregroundStyle(.secondary)
                }
                if let address = session.endpointAddress {
                    LabeledContent("Model endpoint", value: address)
                }
                TextField("Ask about your entries", text: $session.draft, axis: .vertical)
                    .lineLimit(2...5)
                    .disabled(session.isWorking)
                if session.draftTooLong {
                    Text("Shorten your question to continue.").foregroundStyle(.secondary)
                }
                if let reason = session.unavailableReason {
                    Text(reason).foregroundStyle(.secondary)
                }
                if isProcessingMemories {
                    Text("Wait for Memory to finish before asking. You can still search your entries.")
                        .foregroundStyle(.secondary)
                }
                if session.isWorking {
                    ProgressView("Working")
                    Button("Cancel Request") { session.cancel() }
                } else {
                    Button("Ask", systemImage: "sparkles") { session.start(searchOnly: false) }
                        .disabled(inputIsUnavailable || !session.loaded
                            || isProcessingMemories || session.unavailableReason != nil)
                    Button("Search Entries", systemImage: "magnifyingglass") { session.start(searchOnly: true) }
                        .disabled(inputIsUnavailable)
                }
                if let message = session.message {
                    Text(message).foregroundStyle(.secondary)
                }
            }

            if let matches = session.matches {
                Section("Search Results") {
                    if matches.isEmpty {
                        Text("No matching entries found.").foregroundStyle(.secondary)
                    }
                    ForEach(matches) { entry in
                        Button {
                            open(AskCitation(entry: entry))
                        } label: {
                            Text(entry.text).lineLimit(3).foregroundStyle(.primary)
                        }
                    }
                }
            }

            if session.historyFailed {
                Section("History") {
                    Text("Can’t open Ask history.")
                    Button("Retry") { Task { await session.refresh() } }
                }
            } else if !session.loaded {
                ProgressView("Loading history")
            } else if session.history.isEmpty {
                Section("History") {
                    Text("No questions yet").foregroundStyle(.secondary)
                }
            } else {
                ForEach(session.history) { turn in
                    Section {
                        Text(turn.question).font(.headline)
                        Text(turn.answer).textSelection(.enabled)
                        if !turn.citations.isEmpty {
                            Text("Original Evidence").font(.subheadline).bold()
                            ForEach(turn.citations, id: \.self) { citation in
                                AskEvidenceRow(citation: citation, session: session) {
                                    open(citation)
                                }
                            }
                        }
                    } header: {
                        Text(turn.createdAt, format: .dateTime.month().day().year().hour().minute())
                    }
                }
            }
        }
        .navigationTitle("Ask")
        .task { await session.refresh() }
        .sheet(item: $selectedSource) { OriginalEntryView(entry: $0) }
        .alert("Source Entry", isPresented: Binding(
            get: { sourceMessage != nil },
            set: { if !$0 { sourceMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(sourceMessage ?? "")
        }
    }

    private var inputIsUnavailable: Bool {
        session.draft.allSatisfy(\.isWhitespace) || session.draftTooLong
    }

    private func open(_ citation: AskCitation) {
        Task {
            do {
                if let entry = try await session.resolve(citation) {
                    selectedSource = entry
                } else {
                    sourceMessage = "The cited revision was edited or deleted."
                }
            } catch {
                sourceMessage = "Couldn’t open this entry. Try again."
            }
        }
    }
}

private struct AskEvidenceRow: View {
    let citation: AskCitation
    let session: AskSession
    let open: () -> Void
    @State private var source: JournalEntry?
    @State private var resolved = false
    @State private var failed = false

    var body: some View {
        Group {
            if let source {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(citation.createdAt, format: .dateTime.month().day().year().hour().minute())
                            .font(.caption)
                        Text(source.text)
                            .lineLimit(3)
                            .foregroundStyle(.primary)
                    }
                }
            } else if resolved {
                VStack(alignment: .leading, spacing: 5) {
                    Text(citation.createdAt, format: .dateTime.month().day().year().hour().minute())
                    Text(failed ? "Couldn’t load source." : "Cited revision unavailable.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                ProgressView("Loading source")
            }
        }
        .task(id: citation) {
            do {
                source = try await session.resolve(citation)
                failed = false
            } catch {
                failed = true
            }
            resolved = true
        }
    }
}

struct OriginalEntryView: View {
    @Environment(\.dismiss) private var dismiss
    let entry: JournalEntry

    var body: some View {
        NavigationStack {
            List {
                Text(entry.createdAt, format: .dateTime.month().day().year().hour().minute())
                    .foregroundStyle(.secondary)
                Text(entry.text).textSelection(.enabled)
            }
            .navigationTitle("Original Entry")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
