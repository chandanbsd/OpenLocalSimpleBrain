#if DEBUG && targetEnvironment(simulator)
/// A deterministic stand-in for simulator walkthroughs. The interface labels it wherever it is used.
struct SyntheticJournalModel: JournalModel {
    let unavailableReason: String? = nil

    func rank(_ prompt: RankPrompt) async throws -> [Int] {
        prompt.candidates.prefix(3).map(\.number)
    }

    func synthesize(_ prompt: AnswerPrompt) async throws -> ModelAnswer {
        try await Task.sleep(for: .seconds(2))
        return ModelAnswer(
            text: "Synthetic answer from \(prompt.evidence.count) source(s). Prior turns used: \(prompt.recentConversation.count).",
            labels: prompt.evidence.map(\.label)
        )
    }

    func verify() async throws {
        try await Task.sleep(for: .seconds(1))
    }
}
#endif
