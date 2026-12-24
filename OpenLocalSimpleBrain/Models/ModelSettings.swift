import Foundation
import Observation

/// Which model answers questions, and the endpoint the user saved. Stored in this device's Keychain.
@MainActor @Observable
final class ModelSettings {
    enum Provider: String, CaseIterable, Identifiable {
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
        load()
    }

    var provider: Provider { saved.usesEndpoint && saved.endpoint != nil ? .endpoint : .apple }
    /// The saved endpoint, which is kept when the user switches back to Apple.
    var endpoint: EndpointConfiguration? { saved.endpoint }
    var activeEndpoint: EndpointConfiguration? { provider == .endpoint ? endpoint : nil }

    var model: any JournalModel {
        #if DEBUG && targetEnvironment(simulator)
        if DevelopmentOptions.usesSyntheticModel { return SyntheticJournalModel() }
        #endif
        if let activeEndpoint { return EndpointJournalModel(configuration: activeEndpoint) }
        return OnDeviceJournalModel()
    }

    /// Reads the settings again if they could not be read before, for example while the iPad was locked.
    func retryLoadIfNeeded() {
        if loadFailed { load() }
    }

    func useApple() throws {
        try save(SavedSettings(usesEndpoint: false, endpoint: saved.endpoint))
    }

    func use(_ endpoint: EndpointConfiguration) throws {
        try save(SavedSettings(usesEndpoint: true, endpoint: endpoint))
    }

    func forgetEndpoint() throws {
        try ModelKeychain.remove()
        saved = SavedSettings()
        loadFailed = false
    }

    private func load() {
        do {
            if let data = try ModelKeychain.read() {
                saved = try JSONDecoder().decode(SavedSettings.self, from: data)
            }
            loadFailed = false
        } catch {
            loadFailed = true
        }
    }

    private func save(_ settings: SavedSettings) throws {
        try ModelKeychain.write(JSONEncoder().encode(settings))
        saved = settings
        loadFailed = false
    }
}
