import SwiftUI
import UniformTypeIdentifiers

/// The Data section: export the journal to a file, or replace it with one.
struct ArchiveView: View {
    @Environment(AppModel.self) private var app
    @Bindable var session: ArchiveSession
    /// A question is being answered, so the journal must not be replaced.
    let isBusy: Bool
    @State private var isConfirmingExport = false
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var document: ArchiveDocument?

    var body: some View {
        List {
            Section {
                Button("Export Archive", systemImage: "square.and.arrow.up") { isConfirmingExport = true }
                    .disabled(session.isBusy)
            } header: {
                Text("Export")
            } footer: {
                Text("Saves your notes, tags, channels and Ask history to one file. The file is not encrypted.")
            }
            Section {
                Button("Restore from Archive", systemImage: "square.and.arrow.down") { isImporting = true }
                    .disabled(session.isBusy || isBusy)
            } header: {
                Text("Import")
            } footer: {
                Text(isBusy
                    ? "Wait for Ask to finish before restoring an archive."
                    : "Replaces everything in the app with the archive. You can review it before anything changes.")
            }
            if let activity = session.activity {
                ProgressView(activity.rawValue)
            } else if let message = session.message {
                Text(message).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Data")
        .alert("Export an Unencrypted Archive?", isPresented: $isConfirmingExport) {
            Button("Cancel", role: .cancel) {}
            Button("Choose Destination", action: export)
        } message: {
            Text("Anyone with the archive can read its contents. Choose where you want to save it.")
        }
        .alert(
            "Replace All Journal Data?", isPresented: .presence(of: $session.stagedArchive),
            presenting: session.stagedArchive
        ) { archive in
            Button("Cancel", role: .cancel) {}
            Button("Replace All Data", role: .destructive) { Task { await app.restore(archive) } }
        } message: { archive in
            let answers = archive.history.count == 1 ? "1 answer" : "\(archive.history.count.formatted()) answers"
            Text("Your current journal will be replaced with \(archive.entries.count.noteCount) and \(answers) from the archive. This can’t be undone.")
        }
        .fileExporter(
            isPresented: $isExporting, document: document, contentType: .json,
            defaultFilename: "\(AppModel.name) \(Self.today)"
        ) { result in
            document = nil
            session.message = switch result {
            case .success: "Archive exported."
            case .failure: "Couldn’t export the archive. Try again."
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): Task { await session.read(url) }
            case .failure: session.message = "Couldn’t open the selected file. Your journal is unchanged."
            }
        }
    }

    /// The local date as 2026-01-31, so that archives sort by age.
    private static var today: String {
        Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    private func export() {
        Task {
            guard let data = await session.export() else { return }
            document = ArchiveDocument(data: data)
            isExporting = true
        }
    }
}

private struct ArchiveDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ArchiveError.unsupportedFormat }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
