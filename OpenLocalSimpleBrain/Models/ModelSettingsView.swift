import SwiftUI

/// Chooses and tests the model that answers questions, and manages the search index.
struct ModelSettingsView: View {
    let settings: ModelSettings
    let indexer: SearchIndexer
    /// A question is being answered, so the provider must not change.
    let isBusy: Bool
    @State private var provider = ModelSettings.Provider.apple
    @State private var address = ""
    @State private var modelID = ""
    @State private var apiKey = ""
    @State private var endpointToApprove: EndpointConfiguration?
    @State private var isConfirmingRemoval = false
    @State private var message: String?

    private var hasUnsavedChanges: Bool {
        guard provider == settings.provider else { return true }
        guard provider == .endpoint else { return false }
        let saved = settings.endpoint
        return address != saved?.baseURL.absoluteString || modelID != saved?.model || apiKey != saved?.apiKey
    }

    var body: some View {
        Form {
            providerSection
            if provider == .endpoint { endpointSections }
            saveSection
            ProviderTestSection(settings: settings, isBusy: isBusy, hasUnsavedChanges: hasUnsavedChanges)
            SearchIndexSection(indexer: indexer)
        }
        .navigationTitle("Model")
        .task { showSavedSettings() }
        .alert(
            "Send Your Notes to This Endpoint?", isPresented: .presence(of: $endpointToApprove),
            presenting: endpointToApprove
        ) { endpoint in
            Button("Cancel", role: .cancel) {}
            Button("Use Endpoint") { apply { try settings.use(endpoint) } }
        } message: { endpoint in
            Text("When you ask a question, the question, passages from your notes and recent answers in that channel are sent to \(endpoint.baseURL.absoluteString). Whoever runs it can read and keep what it receives. Apple’s model needs no server.")
        }
        .alert("Forget the Saved Endpoint?", isPresented: $isConfirmingRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Forget Endpoint", role: .destructive) { apply(settings.forgetEndpoint) }
        } message: {
            Text("This removes the address and key from this iPad and selects Apple Foundation Models.")
        }
    }

    private var providerSection: some View {
        Section {
            Picker("Provider", selection: $provider) {
                ForEach(ModelSettings.Provider.allCases) { Text($0.rawValue).tag($0) }
            }
            if DevelopmentOptions.usesSyntheticModel {
                Text("This simulator is using the isolated synthetic model.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Model Provider")
        } footer: {
            Text(provider == .apple
                ? "Apple’s model runs on this iPad. Your notes never leave it."
                : "Use an OpenAI-compatible endpoint that supports structured chat completions, such as Ollama on your own computer.")
        }
    }

    private var endpointSections: some View {
        Group {
            Section("Base URL") {
                TextField("Base URL", text: $address, prompt: Text("https://example.com/v1"))
                    .keyboardType(.URL)
                    .textContentType(.URL)
            }
            Section("Model ID") {
                TextField("Model ID", text: $modelID)
            }
            Section("API Key (optional)") {
                SecureField("API key", text: $apiKey)
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }

    private var saveSection: some View {
        Section {
            Button("Save Provider", action: saveProvider)
                .disabled(!hasUnsavedChanges)
            if settings.endpoint != nil {
                Button("Forget Saved Endpoint", role: .destructive) { isConfirmingRemoval = true }
            }
        } footer: {
            if isBusy {
                Text("Wait for Ask to finish before changing the provider.")
            } else if let message {
                Text(message)
            } else if settings.loadFailed {
                Text("Couldn’t read the saved model settings. Apple Foundation Models is selected.")
            }
        }
        .disabled(isBusy || DevelopmentOptions.usesSyntheticModel)
    }

    private func showSavedSettings() {
        provider = settings.provider
        address = settings.endpoint?.baseURL.absoluteString ?? ""
        modelID = settings.endpoint?.model ?? ""
        apiKey = settings.endpoint?.apiKey ?? ""
    }

    private func saveProvider() {
        switch provider {
        case .apple:
            apply(settings.useApple)
        case .endpoint:
            do {
                endpointToApprove = try EndpointConfiguration(address: address, model: modelID, apiKey: apiKey)
                message = nil
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func apply(_ change: () throws -> Void) {
        do {
            try change()
            showSavedSettings()
            message = "Model provider saved."
        } catch {
            message = "Couldn’t save model settings in Keychain. The active provider is unchanged."
        }
    }
}

/// Sends a fixed message to the saved provider and reports what happened.
private struct ProviderTestSection: View {
    let settings: ModelSettings
    let isBusy: Bool
    let hasUnsavedChanges: Bool
    @State private var result: Result<Void, any Error>?
    @State private var task: Task<Void, Never>?

    var body: some View {
        Section {
            if let task {
                HStack {
                    ProgressView("Testing \(settings.provider.rawValue)")
                    Spacer()
                    Button("Cancel") { task.cancel() }
                }
            } else {
                Button("Test Provider", systemImage: "checkmark.seal", action: run)
                    .disabled(isBusy || hasUnsavedChanges)
            }
            switch result {
            case .success:
                Label("The provider responded.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .failure(let error):
                Label(explanation(of: error), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            case nil:
                EmptyView()
            }
        } header: {
            Text("Test")
        } footer: {
            Text(hasUnsavedChanges
                ? "Save the provider to test it."
                : "Sends a short built-in message with no journal text to the saved provider.")
        }
        .onChange(of: hasUnsavedChanges) { result = nil }
        .onDisappear { task?.cancel() }
    }

    private func run() {
        let model = settings.model
        result = nil
        task = Task {
            defer { task = nil }
            do {
                try await model.verify()
                result = .success(())
            } catch {
                if !Task.isCancelled { result = .failure(error) }
            }
        }
    }

    private func explanation(of error: any Error) -> String {
        if let reason = settings.model.unavailableReason { return reason }
        return switch error {
        case let error as EndpointError: error.localizedDescription
        case JournalModelError.invalidResponse:
            "The provider replied, but not in the structured format this app needs."
        case let error as JournalModelError: error.localizedDescription
        default: "The provider couldn’t answer. Check that it is running and try again."
        }
    }
}

/// Settings for the on-device vector index that lets Ask find notes by meaning.
private struct SearchIndexSection: View {
    @Bindable var indexer: SearchIndexer

    private var modelDescription: LocalizedStringKey {
        if DevelopmentOptions.usesSyntheticEmbeddings { return "Synthetic (development)" }
        return switch indexer.modelState {
        case .checking: "Checking"
        case .ready: "Ready"
        case .needsDownload: "Not downloaded"
        case .unavailable: "Unavailable"
        case .failed: "Couldn’t load"
        }
    }

    var body: some View {
        Section {
            LabeledContent("Search model") { Text(modelDescription) }
            if indexer.isDownloading {
                ProgressView("Downloading")
            } else if indexer.modelState == .needsDownload {
                Button("Download Search Model", systemImage: "arrow.down.circle") {
                    Task { await indexer.downloadModel() }
                }
            }
            LabeledContent("Notes indexed", value: "\(indexer.counts.indexed) of \(indexer.counts.total)")
            if indexer.isRunning {
                ProgressView(
                    "Indexing", value: Double(indexer.counts.indexed), total: Double(max(indexer.counts.total, 1))
                )
                Button("Stop Indexing") { indexer.stop() }
            } else {
                Button("Index Notes Now", systemImage: "arrow.triangle.2.circlepath") { indexer.run() }
                    .disabled(![.ready, .failed].contains(indexer.modelState) || indexer.isComplete)
            }
            Toggle("Index notes after saving", isOn: $indexer.automaticIndexing)
            if let status = indexer.status {
                Text(status).foregroundStyle(.secondary)
            }
        } header: {
            Text("Search Index")
        } footer: {
            Text("Ask uses this index to find notes by meaning as well as by words. It is built on this iPad with Apple’s language model and never leaves it. Downloading the model sends no notes.")
        }
    }
}
