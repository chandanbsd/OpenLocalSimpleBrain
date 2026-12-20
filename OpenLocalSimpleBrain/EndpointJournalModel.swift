import Foundation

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

    private static func isLocal(_ host: String) -> Bool {
        if ["localhost", "::1", "[::1]"].contains(host) { return true }
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return false }
        let numbers = octets.compactMap { part -> Int? in
            guard let number = Int(part), (0...255).contains(number), String(number) == part else { return nil }
            return number
        }
        guard numbers.count == 4 else { return false }
        return numbers[0] == 127 || numbers[0] == 10
            || (numbers[0] == 192 && numbers[1] == 168)
            || (numbers[0] == 172 && (16...31).contains(numbers[1]))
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
        case .status(let code): "The model endpoint returned HTTP \(code). Check that it supports structured chat completions."
        }
    }
}

struct EndpointJournalModel: JournalModel {
    let configuration: EndpointConfiguration
    let unavailableReason: String? = nil

    func verify() async throws {
        let check: Check = try await complete(
            instructions: JournalModelInstructions.connectionTest,
            input: "Set status to ok.",
            schemaName: "connection_test",
            properties: ["status": ["type": "string"]]
        )
        guard !check.status.allSatisfy(\.isWhitespace) else { throw JournalModelError.invalidResponse }
    }

    func rank(_ prompt: RankPrompt) async throws -> [Int] {
        let payload = String(decoding: try JSONEncoder().encode(prompt), as: UTF8.self)
        let ranking: Ranking = try await complete(
            instructions: JournalModelInstructions.ranking,
            input: payload,
            schemaName: "journal_ranking",
            properties: ["helpfulNotes": ["type": "array", "items": ["type": "integer"]]]
        )
        return try JournalModelInstructions.validateRanking(ranking.helpfulNotes, count: prompt.candidates.count)
    }

    func synthesize(_ prompt: AskPrompt) async throws -> ModelAnswer {
        let payload = String(decoding: try JSONEncoder().encode(prompt), as: UTF8.self)
        let synthesis: Synthesis = try await complete(
            instructions: JournalModelInstructions.synthesis,
            input: payload,
            schemaName: "journal_synthesis",
            properties: ["answer": ["type": "string"], "sourceLabels": Self.stringArray]
        )
        return try JournalModelInstructions.validateAnswer(
            synthesis.answer, labels: synthesis.sourceLabels, evidenceCount: prompt.evidence.count
        )
    }

    private static var stringArray: [String: Any] {
        ["type": "array", "items": ["type": "string"]]
    }

    private func complete<Response: Decodable>(
        instructions: String, input: String, schemaName: String, properties: [String: Any]
    ) async throws -> Response {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.httpShouldSetCookies = false
        sessionConfiguration.urlCredentialStorage = nil
        sessionConfiguration.urlCache = nil
        sessionConfiguration.timeoutIntervalForRequest = 90
        sessionConfiguration.timeoutIntervalForResource = 120
        let session = URLSession(configuration: sessionConfiguration, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: configuration.completionURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !configuration.apiKey.isEmpty {
            request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": configuration.model,
            "stream": false,
            "max_tokens": 1_024,
            "messages": [
                ["role": "system", "content": instructions],
                ["role": "user", "content": input]
            ],
            "response_format": [
                "type": "json_schema",
                "json_schema": [
                    "name": schemaName, "strict": true,
                    "schema": [
                        "type": "object", "properties": properties,
                        "required": properties.keys.sorted(), "additionalProperties": false
                    ]
                ]
            ]
        ])

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let response = response as? HTTPURLResponse else { throw EndpointError.connection }
            guard !(300..<400).contains(response.statusCode) else { throw EndpointError.redirected }
            guard (200..<300).contains(response.statusCode) else { throw EndpointError.status(response.statusCode) }
            let limit = 512 * 1_024
            guard response.expectedContentLength <= limit else { throw EndpointError.responseTooLarge }
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw EndpointError.responseTooLarge }
                data.append(byte)
            }
            let decoder = JSONDecoder()
            guard let result = try? decoder.decode(ChatResponse.self, from: data),
                  let choice = result.choices.first,
                  choice.finish_reason == "stop" || choice.finish_reason == nil,
                  let content = choice.message.content,
                  let value = try? decoder.decode(Response.self, from: Data(content.utf8)) else {
                throw JournalModelError.invalidResponse
            }
            return value
        } catch is URLError {
            try Task.checkCancellation()
            throw EndpointError.connection
        }
    }

    private struct Check: Decodable { let status: String }
    private struct Ranking: Decodable { let helpfulNotes: [Int] }
    private struct Synthesis: Decodable {
        let answer: String
        let sourceLabels: [String]
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
            let finish_reason: String?
        }
        let choices: [Choice]
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? {
            nil
        }
    }
}
