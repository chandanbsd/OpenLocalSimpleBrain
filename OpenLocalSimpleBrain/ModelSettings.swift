import Foundation
import Observation
import Security
import SwiftUI

@MainActor @Observable
final class ModelSettings {
    enum Choice: String, CaseIterable, Identifiable {
        case apple = "Apple Foundation Models"
        case endpoint = "Custom Endpoint"

        var id: Self { self }
    }

    private struct SavedSettings: Codable {
        var usesEndpoint = false
        var endpoint: EndpointConfiguration?
    }

    private var saved = SavedSettings()
    private(set) var loadFailed = false

    init() {
        do {
            if let data = try ModelKeychain.read() {
                saved = try JSONDecoder().decode(SavedSettings.self, from: data)
            }
        } catch {
            loadFailed = true
        }
    }

    var activeChoice: Choice { saved.usesEndpoint && saved.endpoint != nil ? .endpoint : .apple }
    var endpoint: EndpointConfiguration? { saved.endpoint }
    var activeEndpoint: EndpointConfiguration? { activeChoice == .endpoint ? endpoint : nil }
    var model: any JournalModel { JournalRuntime.model(endpoint: activeEndpoint) }

    func useApple() throws {
        try persist(SavedSettings(usesEndpoint: false, endpoint: saved.endpoint))
    }

    func useEndpoint(_ endpoint: EndpointConfiguration) throws {
        try persist(SavedSettings(usesEndpoint: true, endpoint: endpoint))
    }

    func removeEndpoint() throws {
        try ModelKeychain.remove()
        saved = SavedSettings()
        loadFailed = false
    }

    private func persist(_ settings: SavedSettings) throws {
        try ModelKeychain.write(JSONEncoder().encode(settings))
        saved = settings
        loadFailed = false
    }
}

private enum ModelKeychain {
    private static var identity: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.chandanbsd.open-local-simple-brain.model-settings",
            kSecAttrAccount as String: "current-model-provider",
            kSecAttrSynchronizable as String: false
        ]
    }

    static func read() throws -> Data? {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw KeychainError(status) }
        return data
    }

    static func write(_ data: Data) throws {
        let attributes = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ] as [String: Any]
        var status = SecItemUpdate(identity as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(identity.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status) }
    }

    static func remove() throws {
        let status = SecItemDelete(identity as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeychainError(status) }
    }

    private struct KeychainError: Error {
        let status: OSStatus
        init(_ status: OSStatus) { self.status = status }
    }
}

struct ModelSettingsView: View {
    let settings: ModelSettings
    let isBusy: Bool
    @Bindable var embeddings: EmbeddingProcessor
    @State private var choice: ModelSettings.Choice = .apple
    @State private var address = ""
    @State private var modelID = ""
    @State private var apiKey = ""
    @State private var pending: EndpointConfiguration?
    @State private var confirmingEndpoint = false
    @State private var confirmingRemoval = false
    @State private var message: String?
    @State private var test = ConnectionTest.idle
    @State private var testTask: Task<Void, Never>?

    private enum ConnectionTest: Equatable {
        case idle, running, passed
        case failed(String)
    }

    private var hasUnsavedChanges: Bool {
        guard choice == settings.activeChoice else { return true }
        guard choice == .endpoint else { return false }
        let saved = settings.endpoint
        return address != (saved?.baseURL.absoluteString ?? "") || modelID != (saved?.model ?? "")
            || apiKey != (saved?.apiKey ?? "")
    }

    var body: some View {
        Form {
            Section("Model Provider") {
                Picker("Provider", selection: $choice) {
                    ForEach(ModelSettings.Choice.allCases) { provider in
                        Text(provider.rawValue).tag(provider)
                    }
                }
                if JournalRuntime.usesSyntheticModel {
                    Text("This simulator is using the isolated synthetic model.")
                        .foregroundStyle(.secondary)
                } else if isBusy {
                    Text("Wait for Ask to finish before changing the provider.")
                        .foregroundStyle(.secondary)
                }
            }
            if choice == .endpoint {
                Section {
                    TextField("Base URL", text: $address, prompt: Text("https://example.com/v1"))
                        .keyboardType(.URL)
                        .textContentType(.URL)
                } header: {
                    Text("Base URL")
                } footer: {
                    Text("Use an OpenAI-compatible endpoint that supports structured chat completions.")
                }
                Section("Model ID") {
                    TextField("Model ID", text: $modelID)
                }
                Section("API key (optional)") {
                    SecureField("API key (optional)", text: $apiKey)
                }
            }
            Section {
                Button("Save Provider") { prepareSave() }
                if settings.endpoint != nil {
                    Button("Forget Saved Endpoint", role: .destructive) { confirmingRemoval = true }
                }
            }
            .disabled(isBusy || JournalRuntime.usesSyntheticModel)
            Section {
                if test == .running {
                    HStack {
                        ProgressView("Testing \(settings.activeChoice.rawValue)")
                        Spacer()
                        Button("Cancel") { testTask?.cancel() }
                    }
                } else {
                    Button("Test Provider", systemImage: "checkmark.seal") { runTest() }
                        .disabled(isBusy || hasUnsavedChanges)
                }
                switch test {
                case .passed:
                    Label("The provider responded.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                case .failed(let reason):
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                case .idle, .running:
                    EmptyView()
                }
            } header: {
                Text("Test")
            } footer: {
                Text(hasUnsavedChanges
                    ? "Save the provider to test it."
                    : "Sends a short built-in message with no journal text to the saved provider.")
            }
            SearchIndexSection(processor: embeddings)
            if let message {
                Text(message).foregroundStyle(.secondary)
            } else if settings.loadFailed {
                Text("Couldn’t open model settings. Apple Foundation Models is selected.")
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Active provider", value: settings.activeChoice.rawValue)
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle("Model")
        .task { loadFields() }
        .onChange(of: hasUnsavedChanges) { _, changed in
            if changed, test != .running { test = .idle }
        }
        .alert("Use This Endpoint?", isPresented: $confirmingEndpoint) {
            Button("Cancel", role: .cancel) { pending = nil }
            Button("Use Endpoint") {
                if let pending, !isBusy { apply { try settings.useEndpoint(pending) } }
                pending = nil
            }
        } message: {
            if let pending {
                Text("When you ask a question, journal excerpts and relevant Ask context can be sent to \(pending.baseURL.absoluteString). The endpoint may keep what it receives.")
            }
        }
        .alert("Forget the Saved Endpoint?", isPresented: $confirmingRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Forget Endpoint", role: .destructive) {
                guard !isBusy else { return }
                apply { try settings.removeEndpoint() }
            }
        } message: {
            Text("This removes the address and key from this device and selects Apple Foundation Models.")
        }
    }

    private func loadFields() {
        choice = settings.activeChoice
        address = settings.endpoint?.baseURL.absoluteString ?? ""
        modelID = settings.endpoint?.model ?? ""
        apiKey = settings.endpoint?.apiKey ?? ""
    }

    private func prepareSave() {
        guard !isBusy else { return }
        message = nil
        if choice == .apple {
            apply { try settings.useApple() }
        } else {
            do {
                pending = try EndpointConfiguration(address: address, model: modelID, apiKey: apiKey)
                confirmingEndpoint = true
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func runTest() {
        guard !isBusy, test != .running else { return }
        let model = settings.model
        test = .running
        testTask = Task {
            defer { testTask = nil }
            do {
                try await model.verify()
                test = .passed
            } catch {
                test = Task.isCancelled ? .idle : .failed(Self.reason(for: error, model: model))
            }
        }
    }

    private static func reason(for error: any Error, model: any JournalModel) -> String {
        if let reason = model.unavailableReason { return reason }
        if let error = error as? EndpointError { return error.errorDescription ?? "The test failed." }
        if error is JournalModelError {
            return "The provider replied, but not in the structured format this app needs."
        }
        return "The provider couldn’t answer. Check that it is running and try again."
    }

    private func apply(_ update: () throws -> Void) {
        do {
            try update()
            test = .idle
            loadFields()
            message = "Model provider saved."
        } catch {
            message = "Couldn’t save model settings in Keychain. The active provider is unchanged."
        }
    }
}

/// Settings for the on-device vector index that powers Ask's semantic search.
private struct SearchIndexSection: View {
    @Bindable var processor: EmbeddingProcessor

    private var modelDescription: String {
        switch processor.modelState {
        case .checking: "Checking"
        case .ready: "Ready"
        case .needsDownload: "Not downloaded"
        case .unavailable: "Unavailable"
        }
    }

    var body: some View {
        Section {
            LabeledContent("Search model", value: NoteEmbedder.usesSyntheticEmbeddings ? "Synthetic (development)" : modelDescription)
            if processor.modelState == .needsDownload {
                Button("Download Search Model", systemImage: "arrow.down.circle") {
                    Task { await processor.downloadModel() }
                }
                .disabled(processor.isDownloading)
                if processor.isDownloading { ProgressView("Downloading") }
            }
            LabeledContent("Notes indexed", value: "\(processor.counts.indexed) of \(processor.counts.total)")
            if processor.isRunning {
                ProgressView(
                    value: Double(processor.counts.indexed), total: Double(max(processor.counts.total, 1))
                ) { Text("Indexing") }
                Button("Stop Indexing") { processor.cancel() }
            } else {
                Button("Index Notes Now", systemImage: "arrow.triangle.2.circlepath") { processor.start() }
                    .disabled(processor.modelState == .unavailable || processor.counts.indexed == processor.counts.total)
            }
            Toggle("Index notes after saving", isOn: $processor.automaticIndexing)
            if let status = processor.status {
                Text(status).foregroundStyle(.secondary)
            }
        } header: {
            Text("Search Index")
        } footer: {
            Text("Ask uses an index of your notes to find them by meaning as well as by words. It is built on this iPad with Apple’s language model, never leaves the device, and is rebuilt after an import. Downloading the model asks Apple’s system for its model files and sends no notes.")
        }
    }
}
