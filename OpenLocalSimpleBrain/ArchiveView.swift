import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class ArchiveSession {
    private let store: JournalStore
    private let files = ArchiveFiles()
    private(set) var stagedImport: JournalArchive?
    private(set) var isBusy = false
    private(set) var isReplacing = false
    private(set) var generation = 0
    var message: String?

    init(store: JournalStore) {
        self.store = store
    }

    func export() async -> Data? {
        guard !isBusy else { return nil }
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            let archive = try await store.archiveSnapshot()
            return try await files.export(archive)
        } catch ArchiveError.tooLarge {
            message = "This journal is larger than the 64 MiB archive limit."
        } catch {
            message = "Couldn’t prepare the archive. Try again."
        }
        return nil
    }

    func read(_ url: URL) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        message = nil
        stagedImport = nil
        defer { isBusy = false }
        do {
            stagedImport = try await files.read(url)
            return true
        } catch ArchiveError.tooLarge {
            message = "Choose an archive smaller than 64 MiB. Your journal is unchanged."
        } catch {
            message = "Couldn’t read or validate this archive. Your journal is unchanged."
        }
        return false
    }

    func cancelImport() {
        stagedImport = nil
    }

    func restore() async {
        guard !isBusy, let stagedImport else { return }
        isBusy = true
        isReplacing = true
        message = nil
        defer {
            isBusy = false
            isReplacing = false
        }
        do {
            generation = try await store.replaceWithArchive(stagedImport)
            self.stagedImport = nil
            message = "Journal restored."
        } catch {
            message = "Couldn’t restore this archive. Your journal is unchanged."
        }
    }
}

struct ArchiveView: View {
    let session: ArchiveSession
    let isModelBusy: Bool
    @State private var exportWarning = false
    @State private var importConfirmation = false
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var exportDocument: JournalExportDocument?

    var body: some View {
        List {
            Section("Export") {
                Button("Export Archive", systemImage: "square.and.arrow.up") {
                    exportWarning = true
                }
                .disabled(session.isBusy)
            }
            Section("Import") {
                Button("Choose Archive to Restore", systemImage: "square.and.arrow.down") {
                    showingImporter = true
                }
                .disabled(session.isBusy || isModelBusy)
                if session.stagedImport != nil {
                    Button("Review Replacement", role: .destructive) { importConfirmation = true }
                        .disabled(session.isBusy || isModelBusy)
                }
                if isModelBusy {
                    Text("Wait for Memory or Ask to finish before restoring an archive.")
                        .foregroundStyle(.secondary)
                }
            }
            if session.isBusy {
                ProgressView(session.isReplacing ? "Restoring journal" : "Preparing archive")
            }
            if let message = session.message {
                Text(message).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Data")
        .alert("Export an Unencrypted Archive?", isPresented: $exportWarning) {
            Button("Cancel", role: .cancel) {}
            Button("Choose Destination") {
                Task {
                    if let archive = await session.export() {
                        exportDocument = JournalExportDocument(data: archive)
                        showingExporter = true
                    }
                }
            }
        } message: {
            Text("Anyone with the archive can read its contents. Choose where you want to save it.")
        }
        .alert("Replace All Journal Data?", isPresented: $importConfirmation) {
            Button("Cancel", role: .cancel) { session.cancelImport() }
            Button("Replace All Data", role: .destructive) {
                guard !isModelBusy else { return }
                Task { await session.restore() }
            }
        } message: {
            if let archive = session.stagedImport {
                let entries = archive.entries.count == 1 ? "entry" : "entries"
                let memories = archive.memories.count == 1 ? "memory" : "memories"
                let turns = archive.history.count == 1 ? "Ask turn" : "Ask turns"
                Text("Replace this journal with \(archive.entries.count) \(entries), \(archive.memories.count) \(memories), and \(archive.history.count) \(turns) from the selected archive.")
            }
        }
        .fileExporter(
            isPresented: $showingExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "OpenLocalSimpleBrain-backup"
        ) { result in
            exportDocument = nil
            switch result {
            case .success:
                session.message = "Archive exported."
            case .failure:
                session.message = "Couldn’t export the archive. Try again."
            }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                Task { importConfirmation = await session.read(url) }
            case .failure:
                session.message = "Couldn’t open the selected file. Your journal is unchanged."
            }
        }
    }
}

private struct JournalExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw ArchiveError.unsupportedFormat }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
