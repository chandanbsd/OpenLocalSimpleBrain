import Foundation

/// Which words appear in the notes, and which appear together. It counts notes, not occurrences.
struct WordCloud: Sendable {
    struct Term: Identifiable, Sendable {
        let word: String
        let noteCount: Int

        var id: String { word }
    }

    /// A note as the cloud read it.
    struct Source: Sendable {
        let id: UUID
        let revision: Int64
        let words: Set<String>
    }

    static let maximumNotes = 500
    private static let maximumCharacters = 12_000
    private static let maximumWordsPerNote = 256

    /// The most frequent words, most frequent first.
    let terms: [Term]
    let sources: [Source]
    /// Older notes were left out.
    let isLimited: Bool

    /// Reads the most recent notes, which must be sorted newest first.
    @concurrent
    static func make(from entries: [JournalEntry]) async throws -> WordCloud {
        let sources = try entries.prefix(maximumNotes).map { entry in
            try Task.checkCancellation()
            let text = (entry.title ?? "") + "\n" + entry.text.prefix(maximumCharacters)
            let words = SearchTerms.words(in: text, excluding: SearchTerms.fillerWords, limit: maximumWordsPerNote)
            return Source(
                id: entry.id, revision: entry.revision,
                words: Set(words.filter { $0.contains(where: \.isLetter) })
            )
        }
        return WordCloud(
            terms: rank(sources, limit: 48, enough: 12), sources: sources, isLimited: entries.count > maximumNotes
        )
    }

    func sources(containing word: String) -> [Source] {
        sources.filter { $0.words.contains(word) }
    }

    /// The words that share the most notes with `word`.
    func terms(relatedTo word: String) -> [Term] {
        Self.rank(sources(containing: word), excluding: word, limit: 12, enough: 4)
    }

    /// The words in the most notes. Words from a single note are all tied, so once `enough` words recur the
    /// rest would only add an arbitrary few and are left out.
    private static func rank(
        _ sources: [Source], excluding excluded: String? = nil, limit: Int, enough: Int
    ) -> [Term] {
        var counts: [String: Int] = [:]
        for word in sources.lazy.flatMap(\.words) where word != excluded { counts[word, default: 0] += 1 }
        let terms = counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(limit)
            .map { Term(word: $0.key, noteCount: $0.value) }
        let recurring = terms.filter { $0.noteCount > 1 }
        return recurring.count >= enough ? recurring : terms
    }
}
