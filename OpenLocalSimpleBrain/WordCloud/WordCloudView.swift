import SwiftUI

/// Frequent words across the notes. A word opens the words it appears with and its notes.
struct WordCloudView: View {
    @Environment(AppModel.self) private var app
    @State private var cloud: WordCloud?
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationTitle("Word Cloud")
                .navigationDestination(for: String.self) { word in
                    if let cloud { WordConnectionsView(word: word, cloud: cloud) }
                }
        }
        .task(id: app.library.changeCount) {
            guard app.library.state == .loaded else { return }
            if let latest = try? await WordCloud.make(from: app.library.entries) { cloud = latest }
        }
    }

    @ViewBuilder
    private var content: some View {
        if app.library.state == .failed {
            LoadFailureView(title: "Can’t Open Word Cloud") { await app.loadLibrary() }
        } else if let cloud {
            if cloud.terms.isEmpty {
                ContentUnavailableView(
                    "No Words Yet", systemImage: "cloud",
                    description: Text("Save a note with a few words to explore.")
                )
            } else {
                words(of: cloud)
            }
        } else {
            ProgressView("Reading notes")
        }
    }

    private func words(of cloud: WordCloud) -> some View {
        let largest = cloud.terms.first?.noteCount ?? 1
        return ScrollView {
            VStack(spacing: 28) {
                // Alphabetical order mixes the sizes and makes a word easy to find.
                CenteredFlow(spacing: 10) {
                    ForEach(cloud.terms.sorted { $0.word < $1.word }) { term in
                        let weight = Double(term.noteCount) / Double(largest)
                        Button(term.word) { path.append(term.word) }
                            .font(Self.font(for: weight))
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .tint(weight >= 0.4 ? .accentColor : .secondary)
                            .accessibilityValue(term.noteCount.noteCount)
                    }
                }
                Text(cloud.isLimited
                    ? "Larger words appear in more notes. The cloud uses your \(WordCloud.maximumNotes) most recent notes."
                    : "Larger words appear in more notes. Tap one to see its notes and the words around it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
            .padding()
        }
    }

    private static func font(for weight: Double) -> Font {
        switch weight {
        case 0.8...: .largeTitle.weight(.bold)
        case 0.6...: .title.weight(.semibold)
        case 0.4...: .title2.weight(.medium)
        case 0.25...: .title3
        default: .body
        }
    }
}

private struct WordConnectionsView: View {
    @Environment(AppModel.self) private var app
    let word: String
    let cloud: WordCloud

    /// The word's notes as they are now, leaving out any whose text has changed since the cloud was made.
    private var notes: [JournalEntry] {
        let revisions = Dictionary(uniqueKeysWithValues: cloud.sources(containing: word).map { ($0.id, $0.revision) })
        return app.library.entries.filter { revisions[$0.id] == $0.revision }
    }

    var body: some View {
        List {
            Section("Appears With") {
                let related = cloud.terms(relatedTo: word)
                if related.isEmpty {
                    Text("No related words").foregroundStyle(.secondary)
                }
                ForEach(related) { term in
                    NavigationLink(value: term.word) {
                        LabeledContent(term.word) { Text(term.noteCount, format: .number) }
                    }
                    .accessibilityValue("\(term.noteCount.noteCount) in common")
                }
            }
            Section("Notes") {
                ForEach(notes) { note in
                    Button { app.open(note) } label: { NoteSummary(note: note) }
                }
            }
        }
        .navigationTitle(word)
    }
}

/// Lays views out in centred rows, like words in a paragraph.
private struct CenteredFlow: Layout {
    let spacing: CGFloat

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(of: subviews, within: proposal.width ?? .infinity)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(of: subviews, within: bounds.width) {
            var x = bounds.midX - row.width / 2
            for index in row.indices {
                let size = size(of: subviews[index], within: bounds.width)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + row.height / 2), anchor: .leading, proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func size(of subview: LayoutSubview, within width: CGFloat) -> CGSize {
        let size = subview.sizeThatFits(.unspecified)
        return size.width <= width ? size : subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    private func rows(of subviews: Subviews, within width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = size(of: subviews[index], within: width)
            let extended = rows[rows.count - 1].width + spacing + size.width
            if rows[rows.count - 1].indices.isEmpty {
                rows[rows.count - 1].width = size.width
            } else if extended <= width {
                rows[rows.count - 1].width = extended
            } else {
                rows.append(Row(width: size.width))
            }
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}
