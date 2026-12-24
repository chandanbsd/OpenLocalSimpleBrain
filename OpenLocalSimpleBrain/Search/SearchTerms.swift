import Foundation

/// Splits questions and notes into the words that search and the Word Cloud work with.
enum SearchTerms {
    /// The distinct lowercase words of the text, without common English words, in order of appearance.
    static func words(in text: String, excluding ignored: Set<String> = commonWords, limit: Int = 16) -> [String] {
        let text = text.lowercased()
        var seen: Set<String> = []
        var result: [String] = []
        for part in text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let word = String(part)
            guard word.count >= 2 || isLanguageName(part, in: text), word.utf8.count <= 80,
                  !ignored.contains(word), seen.insert(word).inserted else { continue }
            result.append(word)
            if result.count == limit { break }
        }
        return result
    }

    /// A full-text query for notes with any of the terms. Terms hold only letters and numbers, so they
    /// cannot carry query syntax. Longer terms also match words they begin.
    static func keywordQuery(for terms: [String]) -> String {
        terms.map { $0.count >= wholeWordLimit ? "\"\($0)\"*" : "\"\($0)\"" }.joined(separator: " OR ")
    }

    /// Where a term first appears in the text by the same rules as the keyword query.
    static func firstMatch(of term: String, in text: String) -> Range<String.Index>? {
        var remaining = text.startIndex..<text.endIndex
        while let match = text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive], range: remaining) {
            let startsWord = match.lowerBound == text.startIndex
                || !text[text.index(before: match.lowerBound)].isWordPart
            let endsWord = match.upperBound == text.endIndex || !text[match.upperBound].isWordPart
            if startsWord, endsWord || term.count >= wholeWordLimit { return match }
            remaining = match.upperBound..<text.endIndex
        }
        return nil
    }

    /// Terms shorter than this match only whole words.
    private static let wholeWordLimit = 3

    /// A lone letter is a term only in names such as C#, F# and C++.
    private static func isLanguageName(_ part: Substring, in text: String) -> Bool {
        let rest = text[part.endIndex...]
        return part.first?.isLetter == true && (rest.hasPrefix("#") || rest.hasPrefix("++"))
    }

    static let commonWords: Set<String> = [
        "about", "and", "are", "been", "can", "did", "does", "for", "from", "had", "has", "have", "how", "into",
        "its", "may", "might", "my", "not", "one", "our", "should", "that", "the", "their", "them", "then",
        "there", "these", "they", "this", "those", "was", "were", "what", "when", "where", "which", "who",
        "will", "with", "would", "you", "your"
    ]

    /// Words that say little about what a note is about. Search keeps them, and the Word Cloud drops them.
    static let fillerWords: Set<String> = commonWords.union([
        "after", "again", "ago", "all", "also", "always", "am", "an", "any", "as", "at", "back", "be",
        "because", "before", "being", "best", "better", "big", "both", "but", "by", "came", "case", "come",
        "could", "couldn", "day", "days", "didn", "do", "doesn", "doing", "don", "done", "down", "each",
        "eight", "else", "even", "ever", "every", "far", "felt", "few", "fine", "first", "five", "four",
        "get", "gets", "getting", "go", "goes", "going", "gone", "good", "got", "great", "he", "her",
        "here", "hers", "him", "his", "hour", "hours", "if", "in", "instead", "is", "isn", "it", "just",
        "keep", "last", "least", "less", "let", "like", "liked", "little", "ll", "long", "lot", "made",
        "make", "makes", "many", "me", "minute", "minutes", "more", "most", "much", "must", "need", "needs",
        "never", "next", "nice", "nine", "no", "nor", "now", "of", "off", "old", "older", "on", "once",
        "only", "or", "other", "out", "over", "own", "put", "quite", "re", "really", "right", "said",
        "same", "say", "seven", "she", "short", "since", "six", "slow", "so", "some", "something", "still",
        "such", "take", "ten", "than", "though", "three", "through", "to", "today", "tomorrow", "too",
        "took", "two", "under", "until", "up", "us", "use", "ve", "very", "want", "wants", "wasn", "way",
        "we", "week", "weeks", "well", "went", "while", "why", "without", "won", "wouldn", "yesterday",
        "yet"
    ])
}

private extension Character {
    var isWordPart: Bool { isLetter || isNumber }
}
