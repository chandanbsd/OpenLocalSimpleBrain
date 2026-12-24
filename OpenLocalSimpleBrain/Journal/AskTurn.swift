import Foundation

/// One question and its answer.
struct AskTurn: Identifiable, Codable, Sendable {
    let id: UUID
    let question: String
    let answer: String
    let createdAt: Date
    let citations: [AskCitation]
    /// The channel this turn belongs to. Nil means General.
    let channelID: UUID?

    static let maximumQuestionBytes = 1_200
    static let maximumAnswerBytes = 8_000
    static let maximumCitations = 6
}

/// A reference from an answer to the revision of a note that supported it.
struct AskCitation: Codable, Hashable, Sendable {
    let entryID: UUID
    let revision: Int64
    let createdAt: Date
    /// The part of the note, at this revision, that was shown to the model.
    let excerpt: String?

    init(entry: JournalEntry, excerpt: String?) {
        entryID = entry.id
        revision = entry.revision
        createdAt = entry.createdAt
        self.excerpt = excerpt
    }
}
