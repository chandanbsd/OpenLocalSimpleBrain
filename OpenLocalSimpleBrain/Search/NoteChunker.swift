import Foundation
import NaturalLanguage

/// Splits note text into passages small enough for the embedding model. Every passage is a
/// verbatim part of the note, so it can be shown as a source.
enum NoteChunker {
    static let maximumCharacters = 700
    private static let overlapCharacters = 200

    static func passages(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text

        var passages: [Range<String.Index>] = []
        var current: Range<String.Index>?
        var previousSentence: Range<String.Index>?

        for sentence in tokenizer.tokens(for: text.startIndex..<text.endIndex) {
            if text[sentence].count > maximumCharacters {
                if let finished = current { passages.append(finished) }
                passages.append(contentsOf: split(sentence, in: text))
                current = nil
                previousSentence = nil
                continue
            }
            if let open = current {
                if text[open.lowerBound..<sentence.upperBound].count <= maximumCharacters {
                    current = open.lowerBound..<sentence.upperBound
                } else {
                    passages.append(open)
                    // Carry the last short sentence over so a thought is not cut in two.
                    let overlap = previousSentence.flatMap { text[$0].count <= overlapCharacters ? $0.lowerBound : nil }
                    current = (overlap ?? sentence.lowerBound)..<sentence.upperBound
                }
            } else {
                current = sentence
            }
            previousSentence = sentence
        }
        if let current { passages.append(current) }

        return passages.compactMap { range in
            let passage = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            return passage.isEmpty ? nil : passage
        }
    }

    /// Splits one very long sentence at word boundaries.
    private static func split(_ sentence: Range<String.Index>, in text: String) -> [Range<String.Index>] {
        var pieces: [Range<String.Index>] = []
        var remaining = text[sentence]
        while let limit = remaining.index(
            remaining.startIndex, offsetBy: maximumCharacters, limitedBy: remaining.endIndex
        ), limit < remaining.endIndex {
            let lastSpace = remaining[..<limit].lastIndex(where: \.isWhitespace)
            let cut = lastSpace.flatMap { $0 > remaining.startIndex ? $0 : nil } ?? limit
            pieces.append(remaining.startIndex..<cut)
            remaining = remaining[cut...]
        }
        pieces.append(remaining.startIndex..<remaining.endIndex)
        return pieces
    }
}
