import Foundation

struct JournalTag: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date

    static let maximumNameBytes = 64

    /// The comparison form that makes tag names unique regardless of case and diacritics.
    static func key(for name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The trimmed name, or nil if it is blank or too long.
    static func normalized(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.utf8.count <= maximumNameBytes ? name : nil
    }
}
