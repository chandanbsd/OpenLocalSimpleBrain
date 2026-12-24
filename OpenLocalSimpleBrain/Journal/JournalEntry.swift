import Foundation

/// A saved note. Its text is authoritative: everything else the app shows is derived from it.
struct JournalEntry: Identifiable, Codable, Sendable {
    let id: UUID
    let text: String
    let createdAt: Date
    let captureTimeZone: String
    let updatedAt: Date
    /// Starts at 1 and rises only when the text changes.
    let revision: Int64
    let title: String?
    let tagID: UUID?

    static let maximumTitleBytes = 512

    /// What lists show for the note: its title, else the first line of its text.
    var headline: String {
        if let title { return title }
        let opening = text.drop(while: \.isWhitespace).prefix(120)
        return opening.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Untitled"
    }

    var hasText: Bool { !text.isBlank }

    var content: NoteContent {
        NoteContent(title: title ?? "", text: text, tagID: tagID)
    }
}

/// The parts of a note the user edits.
struct NoteContent: Sendable {
    var title = ""
    var text = ""
    var tagID: UUID?

    /// The title without surrounding whitespace, or nil if it is blank.
    var normalizedTitle: String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    /// A note needs a title or some text.
    var isEmpty: Bool { normalizedTitle == nil && text.isBlank }

    /// Compares bytes, because two strings can be equal in Swift and still be stored differently.
    func isSame(as other: NoteContent) -> Bool {
        tagID == other.tagID && text.utf8.elementsEqual(other.text.utf8)
            && (normalizedTitle ?? "").utf8.elementsEqual((other.normalizedTitle ?? "").utf8)
    }
}

/// Unsaved editor content, kept so that closing the app does not lose it.
struct NoteDraft: Sendable {
    /// The note being edited, or nil for a new note.
    let entryID: UUID?
    let content: NoteContent
}
