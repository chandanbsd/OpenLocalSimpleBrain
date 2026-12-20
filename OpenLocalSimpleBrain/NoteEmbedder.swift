import Foundation
import NaturalLanguage

/// Turns note text into vectors with Apple's contextual embedding, entirely on device.
/// The model's assets are managed by the system and fetched only when the user asks.
actor NoteEmbedder {
    /// Bump when chunking or pooling changes so every note is indexed again.
    static let pipeline = "ctx1"

    struct Embedding: Sendable {
        let modelID: String
        let vector: [Float]
    }

    enum Failure: Error {
        /// The language has no embedding model.
        case unsupported
        /// The model's assets have not been downloaded.
        case assetsMissing
        /// The assets are present but the model would not load or run, as in the iOS Simulator.
        case loadFailed
    }

    /// Development builds in the simulator can swap in hashed word counts, which exercise storage,
    /// search and ranking without Apple's model. They are not semantic and never ship.
    static var usesSyntheticEmbeddings: Bool {
        #if DEBUG && targetEnvironment(simulator)
        ProcessInfo.processInfo.arguments.contains("-UseSyntheticEmbeddings")
        #else
        false
        #endif
    }

    private var loaded: [String: NLContextualEmbedding] = [:]

    /// The languages whose model assets the search index should have: English and the device language.
    static var preferredLanguages: [NLLanguage] {
        var languages: [NLLanguage] = [.english]
        if let code = Locale.current.language.languageCode?.identifier, code != "en" {
            languages.append(NLLanguage(rawValue: code))
        }
        return languages
    }

    static func dominantLanguage(of text: String) -> NLLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(1_000)))
        return recognizer.dominantLanguage ?? .english
    }

    func isSupported(_ language: NLLanguage) -> Bool {
        Self.usesSyntheticEmbeddings || NLContextualEmbedding(language: language) != nil
    }

    func hasAssets(for language: NLLanguage) -> Bool {
        Self.usesSyntheticEmbeddings || (NLContextualEmbedding(language: language)?.hasAvailableAssets ?? false)
    }

    /// Asks the system to download model assets. Returns true if every model is available afterwards.
    func requestAssets(for languages: [NLLanguage]) async -> Bool {
        for language in languages {
            guard let model = NLContextualEmbedding(language: language), !model.hasAvailableAssets else { continue }
            _ = try? await model.requestAssets()
        }
        // The request's own result is not reliable, so judge by whether the assets are now present.
        return languages.allSatisfy { hasAssets(for: $0) || !isSupported($0) }
    }

    /// The mean of the token vectors for `text`.
    func embed(_ text: String, language: NLLanguage) throws -> Embedding {
        if Self.usesSyntheticEmbeddings { return Self.syntheticEmbedding(of: text) }
        guard let model = NLContextualEmbedding(language: language) else { throw Failure.unsupported }
        guard model.hasAvailableAssets else { throw Failure.assetsMissing }
        let modelID = "\(model.modelIdentifier)@\(model.revision)"
        let engine: NLContextualEmbedding
        if let cached = loaded[modelID] {
            engine = cached
        } else {
            guard (try? model.load()) != nil else { throw Failure.loadFailed }
            loaded[modelID] = model
            engine = model
        }
        guard let result = try? engine.embeddingResult(for: text, language: language) else { throw Failure.loadFailed }
        var sum = [Float](repeating: 0, count: engine.dimension)
        var count = 0
        result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, _ in
            guard vector.count == sum.count else { return true }
            for index in vector.indices { sum[index] += Float(vector[index]) }
            count += 1
            return true
        }
        guard count > 0 else { throw Failure.loadFailed }
        return Embedding(modelID: modelID, vector: sum.map { $0 / Float(count) })
    }

    private static func syntheticEmbedding(of text: String) -> Embedding {
        var vector = [Float](repeating: 0, count: 512)
        for word in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            var hash: UInt64 = 14_695_981_039_346_656_037
            for byte in word.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
            vector[Int(hash % 512)] += (hash >> 32) % 2 == 0 ? 1 : -1
        }
        return Embedding(modelID: "synthetic@1", vector: vector)
    }
}

/// Splits note text into passages small enough for the embedding model. Every passage is a
/// verbatim part of the note, so it can be shown as a source.
enum NoteChunker {
    static let maximumCharacters = 700
    private static let overlapCharacters = 200

    static func passages(in text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var sentences: [Range<String.Index>] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            sentences.append(range)
            return true
        }

        var passages: [Range<String.Index>] = []
        var start: String.Index?
        var end: String.Index?
        var lastSentence: Range<String.Index>?

        func flush() {
            if let start, let end { passages.append(start..<end) }
            start = nil
            end = nil
        }

        for sentence in sentences {
            if text.distance(from: sentence.lowerBound, to: sentence.upperBound) > maximumCharacters {
                flush()
                lastSentence = nil
                passages.append(contentsOf: split(sentence, in: text))
                continue
            }
            if let currentStart = start, text.distance(from: currentStart, to: sentence.upperBound) > maximumCharacters {
                flush()
                // Carry the last short sentence over so a thought is not cut in two.
                if let previous = lastSentence,
                   text.distance(from: previous.lowerBound, to: previous.upperBound) <= overlapCharacters {
                    start = previous.lowerBound
                }
            }
            if start == nil { start = sentence.lowerBound }
            end = sentence.upperBound
            lastSentence = sentence
        }
        flush()

        return passages.compactMap { range in
            let trimmed = text[range].drop(while: \.isWhitespace)
            let passage = String(trimmed.reversed().drop(while: \.isWhitespace).reversed())
            return passage.isEmpty ? nil : passage
        }
    }

    /// Splits one very long sentence at word boundaries.
    private static func split(_ range: Range<String.Index>, in text: String) -> [Range<String.Index>] {
        var pieces: [Range<String.Index>] = []
        var pieceStart = range.lowerBound
        var lastBreak = range.lowerBound
        var index = range.lowerBound
        while index < range.upperBound {
            if text[index].isWhitespace { lastBreak = index }
            let next = text.index(after: index)
            if text.distance(from: pieceStart, to: next) > maximumCharacters {
                let cut = lastBreak > pieceStart ? lastBreak : index
                pieces.append(pieceStart..<cut)
                pieceStart = cut
                lastBreak = cut
            }
            index = next
        }
        if pieceStart < range.upperBound { pieces.append(pieceStart..<range.upperBound) }
        return pieces
    }
}
