import FoundationModels

/// Apple's on-device model, the default provider.
struct OnDeviceJournalModel: JournalModel {
    var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            "This iPad doesn’t support Apple Intelligence. You can still search your notes."
        case .unavailable(.appleIntelligenceNotEnabled):
            "Turn on Apple Intelligence in Settings to use the on-device model."
        case .unavailable(.modelNotReady):
            "The on-device model is still getting ready. Try again later."
        case .unavailable:
            "The on-device model is unavailable."
        }
    }

    func rank(_ prompt: RankPrompt) async throws -> [Int] {
        let ranking = try await respond(
            to: JournalModelContract.encode(prompt), instructions: JournalModelContract.ranking, as: Ranking.self
        )
        return try JournalModelContract.validate(ranking: ranking.helpfulNotes, for: prompt)
    }

    func synthesize(_ prompt: AnswerPrompt) async throws -> ModelAnswer {
        let synthesis = try await respond(
            to: JournalModelContract.encode(prompt), instructions: JournalModelContract.synthesis, as: Synthesis.self
        )
        return try JournalModelContract.validate(answer: synthesis.answer, labels: synthesis.sourceLabels, for: prompt)
    }

    func verify() async throws {
        let reply = try await respond(
            to: "Reply with the single word OK.", instructions: JournalModelContract.connectionTest, as: String.self
        )
        guard !reply.isBlank else { throw JournalModelError.invalidResponse }
    }

    private func respond<Content: Generable & Sendable>(
        to prompt: String, instructions: String, as type: Content.Type
    ) async throws -> Content {
        guard unavailableReason == nil else { throw JournalModelError.unavailable }
        do {
            return try await LanguageModelSession(instructions: instructions)
                .respond(to: prompt, generating: type).content
        } catch {
            throw JournalModelError(error) ?? error
        }
    }

    @Generable
    fileprivate struct Ranking {
        @Guide(description: "Numbers of the candidate notes that help answer the question, most helpful first. Empty if none help.")
        var helpfulNotes: [Int]
    }

    @Generable
    fileprivate struct Synthesis {
        @Guide(description: "A concise answer based strictly on relevant supplied evidence.")
        var answer: String
        @Guide(description: "Exact supplied source labels, such as S1. Empty if evidence is insufficient.")
        var sourceLabels: [String]
    }
}

private extension JournalModelError {
    /// Translates the framework's errors, which iPadOS 27 replaced with new types.
    init?(_ error: any Error) {
        if #available(iOS 27.0, *), let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation, .refusal: self = .declined
            case .contextSizeExceeded: self = .tooLong
            case .unsupportedLanguageOrLocale: self = .unsupportedLanguage
            case .rateLimited, .timeout: self = .busy
            default: return nil
            }
        } else if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation, .refusal: self = .declined
            case .exceededContextWindowSize: self = .tooLong
            case .unsupportedLanguageOrLocale: self = .unsupportedLanguage
            case .rateLimited, .concurrentRequests: self = .busy
            case .assetsUnavailable: self = .unavailable
            case .decodingFailure: self = .invalidResponse
            default: return nil
            }
        } else {
            return nil
        }
    }
}
