import Foundation
import SwiftUI

struct WordCloudTerm: Identifiable, Sendable {
    let word: String
    let entryCount: Int

    var id: String { word }

    static func ranked(_ counts: [String: Int], limit: Int) -> [Self] {
        counts.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }
        .prefix(limit)
        .map { Self(word: $0.key, entryCount: $0.value) }
    }
}

struct WordCloudEntry: Identifiable, Sendable {
    let id: UUID
    let revision: Int64
    let createdAt: Date
    let preview: String
    let words: Set<String>
}

struct WordCloudSnapshot: Sendable {
    let terms: [WordCloudTerm]
    let entries: [WordCloudEntry]
    let limitedToRecentEntries: Bool
}

struct WordCloudConnections: Sendable {
    let terms: [WordCloudTerm]
    let entries: [WordCloudEntry]
}

extension JournalStore {
    private static let wordCloudFiller: Set<String> = [
        "also", "am", "an", "as", "at", "be", "but", "by", "he", "if", "in", "is", "it",
        "just", "ll", "me", "no", "of", "on", "or", "re", "she", "so", "to", "up", "us", "ve", "very", "we"
    ]

    func wordCloudSnapshot() throws -> WordCloudSnapshot {
        let statement = try database().prepare("""
            SELECT id, substr(body, 1, 12000), created_at, capture_time_zone, updated_at, revision
            FROM entries ORDER BY created_at DESC, id ASC LIMIT 501
            """)
        var entries: [WordCloudEntry] = []
        var counts: [String: Int] = [:]
        while entries.count < 500, try statement.next() {
            try Task.checkCancellation()
            let entry = try Self.readEntry(statement)
            let words = Set(Self.searchTerms(in: [entry.text], limit: 256)
                .filter { $0.contains(where: \.isLetter) && !Self.wordCloudFiller.contains($0) })
            for word in words {
                counts[word, default: 0] += 1
            }
            entries.append(WordCloudEntry(
                id: entry.id, revision: entry.revision, createdAt: entry.createdAt,
                preview: String(entry.text.prefix(160)), words: words
            ))
        }
        let hasMoreEntries = entries.count == 500 ? try statement.next() : false
        return WordCloudSnapshot(
            terms: WordCloudTerm.ranked(counts, limit: 36),
            entries: entries, limitedToRecentEntries: hasMoreEntries
        )
    }

    func wordCloudConnections(to word: String, in snapshot: WordCloudSnapshot) throws -> WordCloudConnections {
        var counts: [String: Int] = [:]
        var matches: [WordCloudEntry] = []
        for entry in snapshot.entries where entry.words.contains(word) {
            try Task.checkCancellation()
            matches.append(entry)
            for related in entry.words where related != word {
                counts[related, default: 0] += 1
            }
        }
        return WordCloudConnections(terms: WordCloudTerm.ranked(counts, limit: 20), entries: matches)
    }
}

struct WordCloudView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let store: JournalStore
    @State private var snapshot: WordCloudSnapshot?
    @State private var failed = false
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let snapshot {
                    if snapshot.terms.isEmpty {
                        ContentUnavailableView(
                            "No Words Yet", systemImage: "textformat",
                            description: Text("Save an entry with a few words to explore.")
                        )
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                LazyVGrid(columns: [
                                    GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 220 : 115))
                                ], spacing: 10) {
                                    ForEach(snapshot.terms) { term in
                                        Button {
                                            path.append(term.word)
                                        } label: {
                                            Text(term.word)
                                                .font(font(for: term, maximum: snapshot.terms.first?.entryCount ?? 1))
                                                .lineLimit(2)
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                        }
                                        .buttonStyle(.bordered)
                                        .accessibilityValue(term.entryCount == 1 ? "1 entry" : "\(term.entryCount) entries")
                                    }
                                }
                                Text("Tap a word to see words that appear with it and open the original entries.")
                                    .foregroundStyle(.secondary)
                                if snapshot.limitedToRecentEntries {
                                    Text("The cloud uses your 500 most recent entries.")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding()
                        }
                        .navigationDestination(for: String.self) { word in
                            WordConnectionsView(store: store, word: word, snapshot: snapshot)
                        }
                    }
                } else if failed {
                    ContentUnavailableView {
                        Label("Can’t Open Word Cloud", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("Retry") { Task { await load() } }
                    }
                } else {
                    ProgressView("Reading entries")
                }
            }
            .navigationTitle("Word Cloud")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            snapshot = try await store.wordCloudSnapshot()
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func font(for term: WordCloudTerm, maximum: Int) -> Font {
        let weight = Double(term.entryCount) / Double(maximum)
        if weight >= 0.75 { return .title2.weight(.semibold) }
        if weight >= 0.4 { return .headline }
        return .body
    }
}

private struct WordConnectionsView: View {
    let store: JournalStore
    let word: String
    let snapshot: WordCloudSnapshot
    @State private var connections: WordCloudConnections?
    @State private var selectedEntry: JournalEntry?
    @State private var sourceUnavailable = false

    var body: some View {
        List {
            if let connections {
                Section("Related Words") {
                    if connections.terms.isEmpty {
                        Text("No related words").foregroundStyle(.secondary)
                    }
                    ForEach(connections.terms) { term in
                        NavigationLink(value: term.word) {
                            LabeledContent(term.word, value: term.entryCount.formatted())
                        }
                        .accessibilityValue(term.entryCount == 1 ? "1 shared entry" : "\(term.entryCount) shared entries")
                    }
                }
                Section("Original Entries") {
                    ForEach(connections.entries) { entry in
                        Button {
                            Task { await open(entry) }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.preview).lineLimit(3)
                                Text(entry.createdAt, format: .dateTime.month().day().year())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            } else {
                ProgressView("Finding connections")
            }
        }
        .navigationTitle(word)
        .task { connections = try? await store.wordCloudConnections(to: word, in: snapshot) }
        .sheet(item: $selectedEntry) { OriginalEntryView(entry: $0) }
        .alert("Entry Unavailable", isPresented: $sourceUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The entry may have changed. Reopen Word Cloud to refresh it.")
        }
    }

    private func open(_ entry: WordCloudEntry) async {
        do {
            selectedEntry = try await store.source(id: entry.id, revision: entry.revision)
            sourceUnavailable = selectedEntry == nil
        } catch {
            sourceUnavailable = true
        }
    }
}
