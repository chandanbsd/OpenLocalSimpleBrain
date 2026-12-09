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
    @State private var choice: ModelSettings.Choice = .apple
    @State private var address = ""
    @State private var modelID = ""
    @State private var apiKey = ""
    @State private var pending: EndpointConfiguration?
    @State private var confirmingEndpoint = false
    @State private var confirmingRemoval = false
    @State private var message: String?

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
                    Text("Wait for Memory or Ask to finish before changing the provider.")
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
        .alert("Use This Endpoint?", isPresented: $confirmingEndpoint) {
            Button("Cancel", role: .cancel) { pending = nil }
            Button("Use Endpoint") {
                if let pending, !isBusy { apply { try settings.useEndpoint(pending) } }
                pending = nil
            }
        } message: {
            if let pending {
                Text("When you process memories or ask a question, journal excerpts and relevant Ask context can be sent to \(pending.baseURL.absoluteString). The endpoint may keep what it receives.")
            }
        }
        .alert("Forget the Saved Endpoint?", isPresented: $confirmingRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Forget Endpoint", role: .destructive) {
                guard !isBusy else { return }
                apply { try settings.removeEndpoint() }
                loadFields()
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

    private func apply(_ update: () throws -> Void) {
        do {
            try update()
            message = "Model provider saved."
        } catch {
            message = "Couldn’t save model settings in Keychain. The active provider is unchanged."
        }
    }
}
