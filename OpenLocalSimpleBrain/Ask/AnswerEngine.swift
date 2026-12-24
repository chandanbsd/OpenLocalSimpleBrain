import Foundation

/// Answers a question from the notes: find candidates, let the model pick the ones that help, then
/// answer from those alone and check every source before saving.
struct AnswerEngine: Sendable {
    private static let candidateLimit = 10
    private static let passageBytes = 700

    let store: JournalStore
    let embedder: NoteEmbedder

    /// A note offered to the model, with the part of it that matched.
    private struct Candidate {
        let entry: JournalEntry
        /// A verbatim part of the note's text. Empty for a note that has only a title.
        let passage: String

        func text(limitedTo bytes: Int) -> String {
            let passage = passage.prefix(jsonBytes: bytes)
            guard let title = entry.title?.prefix(jsonBytes: 200) else { return passage }
            return passage.isEmpty ? title : title + ": " + passage
        }
    }

    @concurrent
    func answer(_ question: String, in channel: AskChannel, using model: any JournalModel) async throws -> AskTurn {
        let generation = await store.generation
        let previous = try await store.recentContext(in: channel)
        let candidates = try await candidates(for: question, after: previous, in: channel)
        let selected = try await select(from: candidates, for: question, using: model)

        let reply: (text: String, citations: [AskCitation])
        var evidence = previous.flatMap(\.citations)
        if selected.isEmpty {
            reply = channel.isScoped && candidates.isEmpty
                ? ("This channel has no notes left. Edit the channel to choose notes.", [])
                : ("I couldn’t find notes that answer this.", [])
        } else {
            let sources = Self.sources(from: selected)
            let prompt = AnswerPrompt(
                question: question.prefix(jsonBytes: AskTurn.maximumQuestionBytes),
                evidence: sources.map { source in
                    AnswerPrompt.Evidence(
                        label: source.label, capturedAt: source.candidate.entry.createdAt.ISO8601Format(),
                        excerpt: source.candidate.text(limitedTo: .max)
                    )
                },
                recentConversation: previous.map {
                    AnswerPrompt.PriorTurn(
                        question: $0.question.prefix(jsonBytes: 220), answer: $0.answer.prefix(jsonBytes: 340)
                    )
                }
            )
            let answer = try await model.synthesize(prompt)
            let citations = Dictionary(uniqueKeysWithValues: sources.map { ($0.label, $0.citation) })
            let cited = answer.labels.compactMap { citations[$0] }
            reply = cited.isEmpty ? ("I couldn’t find enough in your notes to answer this.", []) : (answer.text, cited)
            evidence += sources.map(\.citation)
        }

        let turn = AskTurn(
            id: UUID(), question: question, answer: reply.text, createdAt: .now, citations: reply.citations,
            channelID: channel.storedID
        )
        try await store.save(turn, evidence: evidence, generation: generation)
        return turn
    }

    // MARK: Retrieval

    /// Up to ten notes that may answer the question, best first.
    private func candidates(
        for question: String, after previous: [AskTurn], in channel: AskChannel
    ) async throws -> [Candidate] {
        // Evidence comes from this question alone. Earlier turns only help a follow-up that has no
        // searchable words of its own, such as “why?”, so one topic never leaks into the next.
        let isFollowUp = SearchTerms.words(in: question).isEmpty
        let query = isFollowUp ? (previous.map(\.question) + [question]).joined(separator: " ") : question
        var candidates = try await search(for: query, in: channel)
        var included = Set(candidates.map(\.entry.id))

        if isFollowUp {
            for citation in previous.reversed().flatMap(\.citations) {
                if let entry = try await store.source(for: citation), included.insert(entry.id).inserted {
                    candidates.append(Candidate(entry: entry, passage: citation.excerpt ?? ""))
                }
            }
        }
        // Short lists are filled with recent notes, or the chosen notes of a limited channel, so the
        // model can judge them. It discards the ones that do not help.
        for entry in try await store.recentEntries(in: channel, limit: Self.candidateLimit)
        where candidates.count < Self.candidateLimit && included.insert(entry.id).inserted {
            candidates.append(Candidate(entry: entry, passage: entry.text.prefix(jsonBytes: Self.passageBytes)))
        }
        return Array(candidates.prefix(Self.candidateLimit))
    }

    /// Merges keyword search with similarity search over the vector index. Each ranks the notes, and the
    /// ranks are added up, so a note found by both rises to the top.
    private func search(for query: String, in channel: AskChannel) async throws -> [Candidate] {
        let terms = SearchTerms.words(in: query)
        let keyword = try await store.keywordMatches(for: terms, in: channel, limit: 20)
        var vector: [VectorMatch] = []
        if let embedding = await embedding(for: query) {
            vector = try await store.vectorMatches(for: embedding, in: channel, limit: 20)
        }

        var scores: [UUID: Double] = [:]
        for (rank, id) in keyword.map(\.id).enumerated() { scores[id, default: 0] += 1 / Double(61 + rank) }
        for (rank, id) in vector.map(\.entryID).enumerated() { scores[id, default: 0] += 1 / Double(61 + rank) }
        let ranked = scores.sorted { ($0.value, $1.key.uuidString) > ($1.value, $0.key.uuidString) }

        var entries = Dictionary(uniqueKeysWithValues: keyword.map { ($0.id, $0) })
        let passages = Dictionary(uniqueKeysWithValues: vector.map { ($0.entryID, $0.passage) })
        var candidates: [Candidate] = []
        for (id, _) in ranked.prefix(Self.candidateLimit) {
            if entries[id] == nil { entries[id] = try await store.entry(id: id) }
            guard let entry = entries[id] else { continue }
            let passage = passages[id] ?? Self.excerpt(of: entry.text, around: terms)
            candidates.append(Candidate(entry: entry, passage: passage))
        }
        return candidates
    }

    /// The question's vector, or nil if no search model is on this device.
    private func embedding(for query: String) async -> NoteEmbedder.Embedding? {
        let text = String(query.prefix(1_000))
        if let embedding = try? await embedder.embed(text, language: NoteEmbedder.dominantLanguage(of: text)) {
            return embedding
        }
        return try? await embedder.embed(text, language: .english)
    }

    /// The part of the note around its first matching word, or its start. It is always verbatim.
    private static func excerpt(of text: String, around terms: [String]) -> String {
        let longestFirst = terms.sorted { $0.count > $1.count }
        guard let match = longestFirst.lazy.compactMap({ SearchTerms.firstMatch(of: $0, in: text) }).first,
              let lead = text.index(match.lowerBound, offsetBy: -80, limitedBy: text.startIndex) else {
            return text.prefix(jsonBytes: passageBytes)
        }
        // Begin at a whole word.
        let start = text[lead..<match.lowerBound].firstIndex(where: \.isWhitespace).map(text.index(after:)) ?? lead
        return text[start...].prefix(jsonBytes: passageBytes)
    }

    // MARK: Selection

    /// The notes to answer from. Ranking only sharpens the order, so if the model ranks badly the best search
    /// results are used. If the provider cannot be reached, a second request would only add to the wait.
    private func select(
        from candidates: [Candidate], for question: String, using model: any JournalModel
    ) async throws -> [Candidate] {
        guard !candidates.isEmpty else { return [] }
        let prompt = RankPrompt(
            question: question.prefix(jsonBytes: AskTurn.maximumQuestionBytes),
            candidates: candidates.enumerated().map { offset, candidate in
                RankPrompt.Candidate(number: offset + 1, text: candidate.text(limitedTo: 500))
            }
        )
        var selected = candidates
        do {
            selected = try await model.rank(prompt).map { candidates[$0 - 1] }
        } catch EndpointError.connection {
            throw EndpointError.connection
        } catch {
            try Task.checkCancellation()
        }
        return Array(selected.prefix(AskTurn.maximumCitations))
    }

    /// Labels the selected notes and trims their passages so that together they fit the model.
    private static func sources(
        from selected: [Candidate]
    ) -> [(label: String, candidate: Candidate, citation: AskCitation)] {
        let budget = max(560, min(1_600, 4_800 / selected.count))
        return selected.enumerated().map { offset, candidate in
            let passage = candidate.passage.prefix(jsonBytes: budget)
            return (
                label: "S\(offset + 1)", candidate: Candidate(entry: candidate.entry, passage: passage),
                citation: AskCitation(entry: candidate.entry, excerpt: passage.isBlank ? nil : passage)
            )
        }
    }
}
