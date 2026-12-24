import Foundation

/// Narrows a list of notes by words and tag. It matches parts of words in any language, ignoring case
/// and accents, and needs neither the search index nor a model.
struct NoteFilter: Equatable, Sendable {
    enum TagChoice: Hashable, Sendable {
        case any, untagged, tag(UUID)
    }

    var query = ""
    var tag = TagChoice.any

    var isActive: Bool { !query.isBlank || tag != .any }

    /// The notes that carry the tag and contain every word of the query in their title or text.
    @concurrent
    func matches(in entries: [JournalEntry]) async -> [JournalEntry] {
        let words = query.split(whereSeparator: \.isWhitespace)
        return entries.filter { entry in
            guard !Task.isCancelled else { return false }
            let hasTag = switch tag {
            case .any: true
            case .untagged: entry.tagID == nil
            case .tag(let id): entry.tagID == id
            }
            return hasTag && words.allSatisfy {
                entry.title?.localizedStandardContains($0) == true || entry.text.localizedStandardContains($0)
            }
        }
    }
}
