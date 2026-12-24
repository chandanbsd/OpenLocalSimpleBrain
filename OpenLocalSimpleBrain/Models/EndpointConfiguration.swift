import Foundation

/// The address, model and optional key of an OpenAI-compatible endpoint the user has chosen.
struct EndpointConfiguration: Codable, Equatable, Sendable {
    let baseURL: URL
    let model: String
    let apiKey: String

    var completionURL: URL { baseURL.appending(path: "chat/completions") }

    init(address: String, model: String, apiKey: String) throws {
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, model.utf8.count <= 256 else {
            throw EndpointError.configuration("Enter a model ID up to 256 bytes.")
        }
        guard apiKey.utf8.count <= 8_192, apiKey.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw EndpointError.configuration("Enter a valid API key or leave it blank.")
        }
        guard var parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), let host = parts.host?.lowercased(),
              !host.isEmpty, parts.user == nil, parts.password == nil, parts.query == nil,
              parts.fragment == nil, parts.port.map({ (1...65_535).contains($0) }) ?? true else {
            throw EndpointError.configuration("Enter a base URL without credentials or query parameters.")
        }
        if scheme != "https" {
            guard scheme == "http", Self.isLocal(host), apiKey.isEmpty else {
                throw EndpointError.configuration("Use HTTPS for hosted endpoints and API keys. HTTP is available for local IP addresses without a key.")
            }
        }
        let path = parts.percentEncodedPath
        guard !path.lowercased().hasSuffix("/chat/completions") else {
            throw EndpointError.configuration("Enter the API base URL, such as https://example.com/v1.")
        }
        if path.isEmpty || path == "/" { parts.path = "/v1" }
        parts.scheme = scheme
        guard let url = parts.url else {
            throw EndpointError.configuration("Enter a valid API base URL.")
        }
        self.baseURL = url
        self.model = model
        self.apiKey = apiKey
    }

    /// Whether the host is loopback or a private IPv4 address.
    private static func isLocal(_ host: String) -> Bool {
        if ["localhost", "::1", "[::1]"].contains(host) { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let octets = parts.compactMap { part in Int(part).flatMap { String($0) == part ? $0 : nil } }
        guard parts.count == 4, octets.count == 4, octets.allSatisfy((0...255).contains) else { return false }
        return switch (octets[0], octets[1]) {
        case (127, _), (10, _), (192, 168), (172, 16...31): true
        default: false
        }
    }
}

enum EndpointError: LocalizedError {
    case configuration(String)
    case connection
    case redirected
    case responseTooLarge
    case status(Int)

    var errorDescription: String? {
        switch self {
        case .configuration(let message): message
        case .connection: "Couldn’t reach the configured model endpoint."
        case .redirected: "The model endpoint redirected the request. Enter its final API URL."
        case .responseTooLarge: "The model endpoint returned too much data."
        case .status(401), .status(403): "The model endpoint rejected access. Check your API key."
        case .status(404): "The endpoint couldn’t find the API route or model. Check the base URL and model ID."
        case .status(429): "The model endpoint is rate limited. Try again later."
        case .status(500...): "The model endpoint had a problem. Try again."
        case .status(let code): "The model endpoint returned HTTP \(code). Check that it supports structured chat completions."
        }
    }
}
