import SwiftUI

/// A destination in the sidebar.
enum AppSection: String, CaseIterable, Identifiable {
    case notes, tags, wordCloud, ask
    case model, data, about

    static let journal: [Self] = [.notes, .tags, .wordCloud, .ask]
    static let settings: [Self] = [.model, .data, .about]

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .notes: "Notes"
        case .tags: "Tags"
        case .wordCloud: "Word Cloud"
        case .ask: "Ask"
        case .model: "Model"
        case .data: "Data"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .notes: "note.text"
        case .tags: "tag"
        case .wordCloud: "cloud"
        case .ask: "bubble.left.and.text.bubble.right"
        case .model: "cpu"
        case .data: "externaldrive"
        case .about: "info.circle"
        }
    }
}
