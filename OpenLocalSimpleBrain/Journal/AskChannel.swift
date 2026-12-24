import Foundation

/// A conversation in Ask. General has no stored row and covers every note.
/// A custom channel either covers every note or is limited to `noteIDs`.
struct AskChannel: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date
    /// The notes this channel is limited to, or nil when it covers every note.
    let noteIDs: [UUID]?

    static let maximumNameBytes = 80
    static let generalID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    static let general = AskChannel(id: generalID, name: "General", createdAt: .distantPast, noteIDs: nil)

    var isGeneral: Bool { id == Self.generalID }
    var isScoped: Bool { noteIDs != nil }
    /// The identifier stored with a turn. General uses nil.
    var storedID: UUID? { isGeneral ? nil : id }

    /// The trimmed name, or nil if it is blank or too long.
    static func normalized(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.utf8.count <= maximumNameBytes ? name : nil
    }

    func covers(_ entryID: UUID) -> Bool {
        noteIDs?.contains(entryID) ?? true
    }
}
