import Observation
import SwiftUI

@MainActor @Observable
final class MemoryProcessor {
    private let store: JournalStore
    private let settings: ModelSettings
    var model: any JournalModel { settings.model }
    var endpointAddress: String? {
        JournalRuntime.usesSyntheticModel ? nil : settings.activeEndpoint?.baseURL.absoluteString
    }
    private var task: Task<Void, Never>?
    private(set) var snapshot = MemorySnapshot()
    private(set) var loaded = false
    private(set) var status: String?
    private(set) var loadFailed = false
    private(set) var committed = 0
    private(set) var selected = 0

    var isRunning: Bool { task != nil }

    init(store: JournalStore, settings: ModelSettings) {
        self.store = store
        self.settings = settings
    }

    func refresh() async {
        do {
            snapshot = try await store.memorySnapshot()
            loaded = true
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    func start() {
        guard task == nil else { return }
        let model = model
        if let reason = model.unavailableReason {
            status = reason
            return
        }
        guard !Self.shouldPauseForHeat else {
            status = "Let your iPad cool down before processing."
            return
        }

        status = nil
        committed = 0
        selected = 0
        task = Task {
            defer { task = nil }
            do {
                let generation = await store.datasetGeneration
                let pending = try await store.pendingEntries(limit: 20)
                selected = pending.count
                for entry in pending {
                    try Task.checkCancellation()
                    guard !Self.shouldPauseForHeat else {
                        status = "Processing paused while your iPad cools down."
                        break
                    }
                    let texts = try await extract(entry.text, using: model)
                    if try await store.commitMemories(texts, for: entry, pipeline: "1", generation: generation) {
                        committed += 1
                    }
                    await refresh()
                }
                if status == nil {
                    status = committed == 0
                        ? "No entries were processed."
                        : "Entries processed: \(committed)."
                }
            } catch {
                if Task.isCancelled {
                    status = status ?? "Processing stopped. Saved memories are kept."
                } else {
                    status = model.unavailableReason ?? (error as? EndpointError)?.errorDescription
                        ?? "Couldn’t finish processing. Try again to continue."
                }
            }
            await refresh()
        }
    }

    func cancel(message: String = "Processing stopped. Saved memories are kept.") {
        guard let task else { return }
        status = message
        task.cancel()
    }

    func clearForRestoredArchive() {
        status = nil
        snapshot = MemorySnapshot()
        loaded = false
        loadFailed = false
    }

    func thermalStateChanged() {
        if Self.shouldPauseForHeat {
            cancel(message: "Processing paused while your iPad cools down.")
        }
    }

    private static var shouldPauseForHeat: Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    private func extract(_ text: String, using model: any JournalModel) async throws -> [String] {
        var facts: [String] = []
        var seen: Set<String> = []
        let scalars = text.unicodeScalars
        var start = scalars.startIndex

        while start != scalars.endIndex {
            try Task.checkCancellation()
            var size = 0
            var end = start
            while end != scalars.endIndex {
                let scalar = scalars[end]
                let bytes = switch scalar.value {
                case 0...31: 6
                case 34, 47, 92: 2
                default: scalar.utf8.count
                }
                if size + bytes > 2_400 { break }
                size += bytes
                scalars.formIndex(after: &end)
            }

            let excerpt = String(scalars[start..<end])
            if !excerpt.allSatisfy(\.isWhitespace) {
                let extracted = try await model.extract(from: excerpt)
                for fact in extracted where seen.insert(fact).inserted {
                    facts.append(fact)
                }
            }
            start = end
        }
        return facts
    }
}

struct MemoryView: View {
    let store: JournalStore
    let processor: MemoryProcessor
    let isAsking: Bool
    @State private var selected: MemoryRecord?
    @State private var showingWordCloud = false

    var body: some View {
        List {
            if JournalRuntime.usesSyntheticModel {
                Text("Synthetic model · development data")
                    .foregroundStyle(.secondary)
            }
            Section("Consolidation") {
                if let address = processor.endpointAddress {
                    LabeledContent("Model endpoint", value: address)
                }
                if processor.loaded {
                    LabeledContent("Pending entries", value: processor.snapshot.pendingCount.formatted())
                }
                if let reason = processor.model.unavailableReason {
                    Text(reason).foregroundStyle(.secondary)
                }
                if isAsking {
                    Text("Wait for Ask to finish before processing memories.").foregroundStyle(.secondary)
                }
                if processor.isRunning {
                    if processor.selected == 0 {
                        ProgressView("Preparing entries")
                    } else {
                        ProgressView(
                            value: Double(processor.committed),
                            total: Double(processor.selected)
                        ) {
                            Text("Entries saved: \(processor.committed) of \(processor.selected)")
                        }
                    }
                    Button("Cancel Processing") { processor.cancel() }
                } else {
                    Button("Process Memories", systemImage: "sparkles") { processor.start() }
                        .disabled(
                            isAsking || processor.snapshot.pendingCount == 0 || processor.loadFailed
                            || processor.model.unavailableReason != nil
                        )
                }
                if let status = processor.status {
                    Text(status).foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Word Cloud", systemImage: "textformat") { showingWordCloud = true }
            }

            Section("Extracted memories") {
                if processor.loadFailed {
                    Text("Can’t open memories.")
                    Button("Retry") { Task { await processor.refresh() } }
                } else if !processor.loaded {
                    ProgressView("Loading memories")
                } else if processor.snapshot.records.isEmpty {
                    Text("No extracted memories").foregroundStyle(.secondary)
                } else {
                    ForEach(processor.snapshot.records) { record in
                        Button {
                            selected = record
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(record.memory.text)
                                if record.isStale {
                                    Label("Stale · source changed", systemImage: "clock.arrow.circlepath")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Memory")
        .task { await processor.refresh() }
        .sheet(isPresented: $showingWordCloud) { WordCloudView(store: store) }
        .sheet(item: $selected) { record in
            MemorySourceView(record: record)
        }
    }
}

private struct MemorySourceView: View {
    @Environment(\.dismiss) private var dismiss
    let record: MemoryRecord

    var body: some View {
        NavigationStack {
            List {
                Section("Extracted memory") {
                    Text(record.memory.text)
                        .textSelection(.enabled)
                    if record.isStale {
                        Text("Stale · awaiting reprocessing")
                            .foregroundStyle(.secondary)
                    }
                }
                Section(record.isStale ? "Current source entry" : "Source entry") {
                    Text(record.source.createdAt, format: .dateTime.month().day().year().hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(record.source.text)
                        .textSelection(.enabled)
                }
            }
            .navigationTitle("Memory Source")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
