import Foundation

/// Rephrases text with Claude through the Messages API.
///
/// There is no official Anthropic SDK for Swift, so this talks to the HTTP API directly.
public struct AnthropicProvider: RephraseProvider {
    public let id = "anthropic"
    public let name = "Claude (Anthropic)"
    public let apiKeyPlaceholder = "sk-ant-…"
    public let apiKeyURL = URL(string: "https://platform.claude.com/settings/keys")!
    public let dataNotice: String? = nil
    public let models = [
        ProviderModel(id: "claude-opus-5-5", name: "Claude Opus 5.5", detail: "Best quality"),
        ProviderModel(id: "claude-sonnet-5-5", name: "Claude Sonnet 5.5", detail: "Balanced"),
        ProviderModel(id: "claude-haiku-5-5", name: "Claude Haiku 5.5", detail: "Lowest cost"),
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
        struct Message: Encodable {
            let role: String
            let content: String
        }
        struct OutputConfig: Encodable {
            let effort: String
        }

        let model: String
        let max_tokens: Int
        let stream: Bool
        let system: String
        let messages: [Message]
        let output_config: OutputConfig
        let fallbacks: String?
    }

    func urlRequest(for request: RephraseRequest, apiKey: String) throws -> URLRequest {
        // If a safety classifier wrongly flags harmless text, let the API retry it on
        // another model. Claude Haiku has no server-side fallback.
        let supportsFallback = !request.modelID.hasPrefix("claude-haiku")

        let body = Body(
            model: request.modelID,
            max_tokens: 64_000,
            stream: true,
            system: Prompt.system(for: request.style),
            messages: [.init(role: "user", content: Prompt.user(for: request.text))],
            // Rewriting needs little reasoning, and the user is waiting.
            output_config: .init(effort: "low"),
            fallbacks: supportsFallback ? "default" : nil
        )

        var urlRequest = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        if supportsFallback {
            urlRequest.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        urlRequest.httpBody = try JSONEncoder().encode(body)
        return urlRequest
    }

    // MARK: - Response

    private struct Reader: EventReader {
        /// Covers every stream event. Fields that an event does not use stay nil, and
        /// event types added to the API later are ignored.
        private struct Event: Decodable {
            struct Delta: Decodable {
                let type: String?
                let text: String?
                let stop_reason: String?
            }
            let type: String
            let delta: Delta?
            let error: APIError?
        }

        private struct APIError: Decodable {
            struct Details: Decodable {
                let error_code: String?
            }
            let type: String?
            let message: String?
            let details: Details?
        }

        private struct ErrorResponse: Decodable {
            let error: APIError
        }

        let modelID: String
        private(set) var isFinished = false
        private var stopReason: String?

        init(modelID: String) {
            self.modelID = modelID
        }

        mutating func read(_ data: Data) throws -> String? {
            let event = try JSONDecoder().decode(Event.self, from: data)
            switch event.type {
            case "content_block_delta":
                // Thinking arrives as other delta types, which are not part of the result.
                return event.delta?.type == "text_delta" ? event.delta?.text : nil
            case "message_delta":
                stopReason = event.delta?.stop_reason ?? stopReason
            case "message_stop":
                switch stopReason {
                case "refusal": throw RephraseError.declined
                case "max_tokens": throw RephraseError.truncated
                case "model_context_window_exceeded": throw RephraseError.textTooLong
                default: isFinished = true
                }
            case "error":
                // The HTTP status was already sent as 200, so explain the error by its type.
                throw explain(event.error, status: 200)
            default:
                break
            }
            return nil
        }

        func error(status: Int, body: Data) -> RephraseError {
            explain(try? JSONDecoder().decode(ErrorResponse.self, from: body).error, status: status)
        }

        private func explain(_ error: APIError?, status: Int) -> RephraseError {
            switch (status, error?.type) {
            case (401, _), (_, "authentication_error"): .invalidAPIKey
            case (402, _), (_, "billing_error"): .billing
            case (403, _), (_, "permission_error"): .accessDenied
            case (404, _), (_, "not_found_error"): .modelUnavailable(modelID)
            case (413, _), (_, "request_too_large"): .textTooLong
            case (429, _), (_, "rate_limit_error"):
                error?.details?.error_code == "enforced_spend_limit_reached" ? .spendLimitReached : .rateLimited
            case (500..., _), (_, "api_error"), (_, "overloaded_error"), (_, "timeout_error"): .serviceUnavailable
            default: .unexpected(status: status, message: error?.message)
            }
        }
    }
}
