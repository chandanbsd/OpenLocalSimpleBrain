import Foundation

/// A model behind the OpenAI-compatible Chat Completions endpoint the user configured and approved.
struct EndpointJournalModel: JournalModel {
    let configuration: EndpointConfiguration
    let unavailableReason: String? = nil

    private static let maximumResponseBytes = 512 * 1_024
    private static let maximumResponseTokens = 4_096

    func rank(_ prompt: RankPrompt) async throws -> [Int] {
        let ranking: Ranking = try await complete(
            JournalModelContract.encode(prompt), instructions: JournalModelContract.ranking,
            schema: Schema(name: "journal_ranking", properties: ["helpfulNotes": .array(of: "integer")])
        )
        return try JournalModelContract.validate(ranking: ranking.helpfulNotes, for: prompt)
    }

    func synthesize(_ prompt: AnswerPrompt) async throws -> ModelAnswer {
        let synthesis: Synthesis = try await complete(
            JournalModelContract.encode(prompt), instructions: JournalModelContract.synthesis,
            schema: Schema(
                name: "journal_synthesis",
                properties: ["answer": .value("string"), "sourceLabels": .array(of: "string")]
            )
        )
        return try JournalModelContract.validate(answer: synthesis.answer, labels: synthesis.sourceLabels, for: prompt)
    }

    func verify() async throws {
        let check: Check = try await complete(
            "Set status to ok.", instructions: JournalModelContract.connectionTest,
            schema: Schema(name: "connection_test", properties: ["status": .value("string")])
        )
        guard !check.status.isBlank else { throw JournalModelError.invalidResponse }
    }

    private struct Ranking: Decodable { let helpfulNotes: [Int] }
    private struct Synthesis: Decodable {
        let answer: String
        let sourceLabels: [String]
    }
    private struct Check: Decodable { let status: String }

    // MARK: Request

    private func complete<Response: Decodable>(
        _ input: String, instructions: String, schema: Schema
    ) async throws -> Response {
        // Local models held to a schema can emit endless whitespace unless they are also told to write JSON.
        let format = "Reply with one compact JSON object with the keys \(schema.keys.joined(separator: ", "))."
        var chat = ChatRequest(
            model: configuration.model,
            messages: [
                .init(role: "system", content: instructions + "\n" + format),
                .init(role: "user", content: input)
            ],
            responseFormat: .init(jsonSchema: schema), maxTokens: Self.maximumResponseTokens
        )
        var (status, body) = try await send(chat)
        // Newer hosted models accept only the limit's newer name and say so in the error.
        if status == 400, String(decoding: body, as: UTF8.self).contains("max_completion_tokens") {
            chat.maxCompletionTokens = chat.maxTokens
            chat.maxTokens = nil
            (status, body) = try await send(chat)
        }
        guard (200..<300).contains(status) else { throw EndpointError.status(status) }

        let decoder = JSONDecoder()
        guard let choice = try? decoder.decode(ChatResponse.self, from: body).choices.first,
              choice.finishReason == nil || choice.finishReason == "stop",
              let content = choice.message.content,
              let response = try? decoder.decode(Response.self, from: Data(content.utf8)) else {
            throw JournalModelError.invalidResponse
        }
        return response
    }

    /// Sends one request without cookies, caches or redirects, and reads a response of bounded size.
    private func send(_ chat: ChatRequest) async throws -> (status: Int, body: Data) {
        var request = URLRequest(url: configuration.completionURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !configuration.apiKey.isEmpty {
            request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        }
        // Models write properties in schema order, so keep that the same for every request.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        request.httpBody = try encoder.encode(chat)

        let options = URLSessionConfiguration.ephemeral
        options.httpShouldSetCookies = false
        options.urlCredentialStorage = nil
        options.urlCache = nil
        options.timeoutIntervalForRequest = 90
        options.timeoutIntervalForResource = 120
        let session = URLSession(configuration: options, delegate: RedirectRefuser(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let response = response as? HTTPURLResponse else { throw EndpointError.connection }
            guard !(300..<400).contains(response.statusCode) else { throw EndpointError.redirected }
            guard response.expectedContentLength <= Self.maximumResponseBytes else { throw EndpointError.responseTooLarge }
            var body = Data()
            for try await byte in bytes {
                guard body.count < Self.maximumResponseBytes else { throw EndpointError.responseTooLarge }
                body.append(byte)
            }
            return (response.statusCode, body)
        } catch is URLError {
            try Task.checkCancellation()
            throw EndpointError.connection
        }
    }

    private final class RedirectRefuser: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? {
            nil
        }
    }
}

// MARK: Wire format

private struct ChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    struct ResponseFormat: Encodable {
        let type = "json_schema"
        let jsonSchema: Schema

        enum CodingKeys: String, CodingKey {
            case type
            case jsonSchema = "json_schema"
        }
    }

    let model: String
    let stream = false
    let messages: [Message]
    let responseFormat: ResponseFormat
    var maxTokens: Int?
    var maxCompletionTokens: Int?

    enum CodingKeys: String, CodingKey {
        case model, stream, messages
        case responseFormat = "response_format"
        case maxTokens = "max_tokens"
        case maxCompletionTokens = "max_completion_tokens"
    }
}

/// A strict JSON Schema for a flat object whose properties are all required.
private struct Schema: Encodable {
    indirect enum Property: Encodable {
        case value(String)
        case list(Property)

        static func array(of type: String) -> Self { .list(.value(type)) }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .value(let type):
                try container.encode(type, forKey: .type)
            case .list(let items):
                try container.encode("array", forKey: .type)
                try container.encode(items, forKey: .items)
            }
        }

        private enum CodingKeys: CodingKey { case type, items }
    }

    private struct Object: Encodable {
        let type = "object"
        let properties: [String: Property]
        let required: [String]
        let additionalProperties = false
    }

    private let name: String
    private let strict = true
    private let schema: Object

    var keys: [String] { schema.required }

    init(name: String, properties: [String: Property]) {
        self.name = name
        schema = Object(properties: properties, required: properties.keys.sorted())
    }
}

private struct ChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable { let content: String? }
        let message: Message
        let finishReason: String?

        enum CodingKeys: String, CodingKey {
            case message
            case finishReason = "finish_reason"
        }
    }

    let choices: [Choice]
}
