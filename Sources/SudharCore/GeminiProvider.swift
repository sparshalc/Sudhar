import Foundation

/// Rephrases text with Gemini through the Gemini API.
///
/// Uses `streamGenerateContent` rather than the newer Interactions API, because it
/// does not keep the conversation on the server.
public struct GeminiProvider: RephraseProvider {
    public let id = "gemini"
    public let name = "Gemini (Google)"
    public let apiKeyPlaceholder = "Gemini API key"
    public let apiKeyURL = URL(string: "https://aistudio.google.com/apikey")!
    public let dataNotice: String? = "With a free Gemini key, Google may use your text to improve its products, "
        + "and human reviewers may read it. Avoid private or confidential text."
    /// All of these can be used without paying. Each has its own free limits.
    public let models = [
        ProviderModel(id: "gemini-3.5-flash-lite", name: "Gemini 3.5 Flash-Lite", detail: "Fastest"),
        ProviderModel(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash", detail: "Balanced"),
        ProviderModel(id: "gemini-4-hydrogen", name: "Gemini 4 Hydrogen", detail: "Newest"),
    ]

    private let stream: EventStream

    public init() {
        self.init(stream: .standard)
    }

    init(stream: EventStream) {
        self.stream = stream
    }

    public func rephrase(_ request: RephraseRequest, apiKey: String) -> AsyncThrowingStream<String, Error> {
        stream.text(
            for: { try urlRequest(for: request, apiKey: apiKey) },
            reader: { Reader(modelID: request.modelID) }
        )
    }

    // MARK: - Request

    private struct Body: Encodable {
        struct Content: Encodable {
            struct Part: Encodable {
                let text: String
            }
            var role: String?
            let parts: [Part]
        }
        struct GenerationConfig: Encodable {
            struct ThinkingConfig: Encodable {
                let thinkingLevel: String
            }
            let thinkingConfig: ThinkingConfig
        }

        let systemInstruction: Content
        let contents: [Content]
        let generationConfig: GenerationConfig
    }

    func urlRequest(for request: RephraseRequest, apiKey: String) throws -> URLRequest {
        // Rewriting needs little reasoning, and the user is waiting, so use the lowest
        // level each model accepts. Only Flash-Lite supports "minimal".
        let thinkingLevel = request.modelID.hasSuffix("flash-lite") ? "MINIMAL" : "LOW"

        let body = Body(
            systemInstruction: .init(parts: [.init(text: Prompt.system(for: request.style))]),
            contents: [.init(role: "user", parts: [.init(text: Prompt.user(for: request.text))])],
            generationConfig: .init(thinkingConfig: .init(thinkingLevel: thinkingLevel))
        )

        let models = URL(string: "https://generativelanguage.googleapis.com/v1beta/models")!
        let url = models.appending(path: "\(request.modelID):streamGenerateContent")
            .appending(queryItems: [URLQueryItem(name: "alt", value: "sse")])
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // In a header rather than the URL, where it could end up in logs.
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        urlRequest.httpBody = try JSONEncoder().encode(body)
        return urlRequest
    }

    // MARK: - Response

    private struct Reader: EventReader {
        private struct Event: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable {
                        let text: String?
                        let thought: Bool?
                    }
                    let parts: [Part]?
                }
                let content: Content?
                let finishReason: String?
            }
            struct PromptFeedback: Decodable {
                let blockReason: String?
            }
            let candidates: [Candidate]?
            let promptFeedback: PromptFeedback?
            let error: APIError?
        }

        private struct APIError: Decodable {
            struct Detail: Decodable {
                struct Violation: Decodable {
                    let quotaId: String?
                }
                let reason: String?
                let violations: [Violation]?
            }
            let code: Int?
            let message: String?
            let details: [Detail]?
        }

        private struct ErrorResponse: Decodable {
            let error: APIError
        }

        let modelID: String
        private(set) var isFinished = false

        init(modelID: String) {
            self.modelID = modelID
        }

        mutating func read(_ data: Data) throws -> String? {
            let event = try JSONDecoder().decode(Event.self, from: data)
            if let error = event.error { throw explain(error, status: error.code ?? 200) }
            if event.promptFeedback?.blockReason != nil { throw RephraseError.declined }
            guard let candidate = event.candidates?.first else { return nil }

            switch candidate.finishReason {
            case nil: break
            case "STOP": isFinished = true
            case "MAX_TOKENS": throw RephraseError.truncated
            // Every other reason means that the text was blocked or is unusable.
            default: throw RephraseError.declined
            }
            return candidate.content?.parts?.filter { $0.thought != true }.compactMap(\.text).joined()
        }

        func error(status: Int, body: Data) -> RephraseError {
            explain(try? JSONDecoder().decode(ErrorResponse.self, from: body).error, status: status)
        }

        private func explain(_ error: APIError?, status: Int) -> RephraseError {
            let details = error?.details ?? []
            // Google reports an invalid key as a bad request.
            if details.contains(where: { $0.reason == "API_KEY_INVALID" }) { return .invalidAPIKey }

            switch status {
            case 401: return .invalidAPIKey
            case 402: return .billing
            case 403: return .accessDenied
            case 404: return .modelUnavailable(modelID)
            case 413: return .textTooLong
            case 429:
                let quotas = details.flatMap { $0.violations ?? [] }.compactMap(\.quotaId)
                return quotas.contains { $0.contains("PerDay") } ? .dailyLimitReached : .rateLimited
            case 500...: return .serviceUnavailable
            default: return .unexpected(status: status, message: error?.message)
            }
        }
    }
}
