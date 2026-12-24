import Foundation
import NaturalLanguage

/// Turns text into vectors with Apple's contextual embedding, entirely on device.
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

    private var loaded: [String: NLContextualEmbedding] = [:]

    /// The languages whose model assets the search index should have: English and the device language.
    static var preferredLanguages: [NLLanguage] {
        let device = Locale.current.language.languageCode.map { NLLanguage(rawValue: $0.identifier) }
        return device.map { $0 == .english ? [.english] : [.english, $0] } ?? [.english]
    }

    static func dominantLanguage(of text: String) -> NLLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(1_000)))
        return recognizer.dominantLanguage ?? .english
    }

    func isSupported(_ language: NLLanguage) -> Bool {
        DevelopmentOptions.usesSyntheticEmbeddings || NLContextualEmbedding(language: language) != nil
    }

    func hasAssets(for language: NLLanguage) -> Bool {
        DevelopmentOptions.usesSyntheticEmbeddings
            || NLContextualEmbedding(language: language)?.hasAvailableAssets == true
    }

    /// Asks the system to download model assets. Returns true if every model is available afterwards.
    func requestAssets(for languages: [NLLanguage]) async -> Bool {
        for language in languages where isSupported(language) && !hasAssets(for: language) {
            _ = try? await NLContextualEmbedding(language: language)?.requestAssets()
        }
        // The request's own result is not reliable, so judge by whether the assets are now present.
        return languages.allSatisfy { hasAssets(for: $0) || !isSupported($0) }
    }

    /// The mean of the token vectors for `text`.
    func embed(_ text: String, language: NLLanguage) throws -> Embedding {
        #if DEBUG && targetEnvironment(simulator)
        if DevelopmentOptions.usesSyntheticEmbeddings { return .synthetic(for: text) }
        #endif
        let (modelID, model) = try model(for: language)
        guard let result = try? model.embeddingResult(for: text, language: language) else { throw Failure.loadFailed }
        var sum = [Float](repeating: 0, count: model.dimension)
        var count: Float = 0
        result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, _ in
            guard vector.count == sum.count else { return true }
            for index in vector.indices { sum[index] += Float(vector[index]) }
            count += 1
            return true
        }
        guard count > 0 else { throw Failure.loadFailed }
        return Embedding(modelID: modelID, vector: sum.map { $0 / count })
    }

    private func model(for language: NLLanguage) throws -> (id: String, model: NLContextualEmbedding) {
        guard let model = NLContextualEmbedding(language: language) else { throw Failure.unsupported }
        guard model.hasAvailableAssets else { throw Failure.assetsMissing }
        let id = "\(model.modelIdentifier)@\(model.revision)"
        if let ready = loaded[id] { return (id, ready) }
        guard (try? model.load()) != nil else { throw Failure.loadFailed }
        loaded[id] = model
        return (id, model)
    }
}

#if DEBUG && targetEnvironment(simulator)
private extension NoteEmbedder.Embedding {
    /// Hashed word counts. They exercise storage, search and ranking without Apple's model, and are not semantic.
    static func synthetic(for text: String) -> Self {
        var vector = [Float](repeating: 0, count: 512)
        for word in text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            var hash: UInt64 = 14_695_981_039_346_656_037
            for byte in word.utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
            vector[Int(hash % 512)] += (hash >> 32) % 2 == 0 ? 1 : -1
        }
        return Self(modelID: "synthetic@1", vector: vector)
    }
}
#endif
