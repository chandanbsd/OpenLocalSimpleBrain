import SwiftUI

/// The shape shared by everything the app says in a conversation.
struct MessageBubble<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 10) { content }
                .padding(14)
                .background(.fill.tertiary, in: .rect(cornerRadius: 20, style: .continuous))
            Spacer(minLength: 80)
        }
    }
}

struct QuestionBubble: View {
    let text: String
    let date: Date?

    var body: some View {
        HStack {
            Spacer(minLength: 80)
            VStack(alignment: .trailing, spacing: 4) {
                Text(text)
                    .textSelection(.enabled)
                    .foregroundStyle(.white)
                    .padding(14)
                    .background(.questionBubble, in: .rect(cornerRadius: 20, style: .continuous))
                if let date {
                    Text(date, format: .dateTime.month().day().hour().minute())
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You asked: \(text)")
    }
}

/// An answer with its sources, which expand to show the part of each note that was used.
struct AnswerBubble: View {
    let turn: AskTurn
    /// Called once the sources have finished opening, when the bubble has its full height.
    let onShowSources: () -> Void
    @State private var isShowingSources = false

    var body: some View {
        MessageBubble {
            Text(turn.answer)
                .textSelection(.enabled)
            if !turn.citations.isEmpty {
                DisclosureGroup(isExpanded: sourcesBinding) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(turn.citations, id: \.self) { SourceCard(citation: $0) }
                    }
                    .padding(.top, 8)
                } label: {
                    Label(
                        turn.citations.count == 1 ? "1 source" : "\(turn.citations.count) sources",
                        systemImage: "doc.text.magnifyingglass"
                    )
                    .font(.subheadline.weight(.medium))
                }
            }
        }
    }
}

private extension AnswerBubble {
    var sourcesBinding: Binding<Bool> {
        Binding { isShowingSources } set: { isOpening in
            withAnimation {
                isShowingSources = isOpening
            } completion: {
                if isOpening { onShowSources() }
            }
        }
    }
}

/// The saved part of a note that supported an answer, with a way to open the note.
private struct SourceCard: View {
    @Environment(AppModel.self) private var app
    let citation: AskCitation

    var body: some View {
        let note = app.library.entry(id: citation.entryID)
        let excerpt = citation.excerpt ?? note?.text ?? ""
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(note?.headline ?? "Note")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(citation.createdAt, format: .dateTime.month().day().year())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !excerpt.isBlank {
                Text(excerpt)
                    .font(.callout)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 11)
                    .overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 3) }
            }
            if let note {
                if note.revision != citation.revision {
                    status("This note was edited after the answer.", systemImage: "clock.arrow.circlepath")
                }
                Button("Open Note", systemImage: "arrow.up.right.square") { app.open(note) }
                    .font(.subheadline)
            } else if app.library.state == .loaded {
                status("This note was deleted.", systemImage: "trash")
            }
        }
        .padding(12)
        .background(.background, in: .rect(cornerRadius: 14, style: .continuous))
    }

    private func status(_ text: LocalizedStringKey, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct SearchResultBubble: View {
    @Environment(AppModel.self) private var app
    let result: AskSession.SearchResult

    var body: some View {
        MessageBubble {
            Label("Notes matching “\(result.query)”", systemImage: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
            if result.notes.isEmpty {
                Text("No matching notes found.").foregroundStyle(.secondary)
            }
            ForEach(result.notes) { note in
                Button { app.open(app.library.entry(id: note.id) ?? note) } label: { NoteSummary(note: note) }
                    .buttonStyle(.plain)
            }
        }
    }
}
