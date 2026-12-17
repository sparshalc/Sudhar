import Foundation
import Testing
@testable import SudharCore

extension ProviderTests {
    struct Anthropic {
        private let provider = AnthropicProvider(stream: .stubbed)
        private let request = RephraseRequest(text: "He go home", style: .concise, modelID: "claude-opus-5-5")

        private func run(_ responses: StubProtocol.Response...) async throws -> String {
            try await provider.run(request, responses)
        }

        private func events(_ text: [String], stop: String = "end_turn", finished: Bool = true) -> String {
            var lines = [
                #"{"type":"message_start","message":{"id":"msg_1"}}"#,
                #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#,
                #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"abc"}}"#,
                #"{"type":"ping"}"#,
            ]
            lines += text.map { #"{"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"\#($0)"}}"# }
            lines.append(#"{"type":"message_delta","delta":{"stop_reason":"\#(stop)"},"usage":{"output_tokens":3}}"#)
            if finished { lines.append(#"{"type":"message_stop"}"#) }
            return lines.map { "event: x\ndata: \($0)\n\n" }.joined()
        }

        @Test func joinsTextAndIgnoresOtherEvents() async throws {
            #expect(try await run(.init(body: events(["He went ", "home.\\nOK é"]))) == "He went home.\nOK é")
        }

        @Test func keepsUnusualLineSeparatorsInsideText() async throws {
            #expect(try await run(.init(body: events(["one\u{2028}two\u{85}three"]))) == "one\u{2028}two\u{85}three")
        }

        @Test(arguments: [
            ("refusal", RephraseError.declined),
            ("max_tokens", .truncated),
            ("model_context_window_exceeded", .textTooLong),
        ])
        func reportsUnusableStopReasons(stop: String, expected: RephraseError) async {
            await #expect(throws: expected) { try await run(.init(body: events(["He"], stop: stop))) }
        }

        @Test func reportsEmptyResult() async {
            await #expect(throws: RephraseError.emptyResponse) { try await run(.init(body: events([]))) }
        }

        @Test func treatsAnUnfinishedStreamAsLostConnection() async {
            await #expect(throws: RephraseError.connectionLost) {
                try await run(.init(body: events(["He went"], finished: false)))
            }
            // Text was already shown, so it must not start over.
            #expect(StubProtocol.requestCount == 1)
        }

        @Test(arguments: [
            (401, #"{"type":"authentication_error","message":"x"}"#, RephraseError.invalidAPIKey),
            (402, #"{"type":"billing_error","message":"x"}"#, .billing),
            (403, #"{"type":"permission_error","message":"x"}"#, .accessDenied),
            (404, #"{"type":"not_found_error","message":"x"}"#, .modelUnavailable("claude-opus-5-5")),
            (413, #"{"type":"request_too_large","message":"x"}"#, .textTooLong),
            (429, #"{"type":"rate_limit_error","details":{"error_code":"enforced_spend_limit_reached"}}"#, .spendLimitReached),
            (400, #"{"type":"invalid_request_error","message":"bad"}"#, .unexpected(status: 400, message: "bad")),
        ])
        func mapsErrorsWithoutRetrying(status: Int, error: String, expected: RephraseError) async {
            await #expect(throws: expected) {
                try await run(.init(status: status, body: #"{"type":"error","error":\#(error)}"#))
            }
            #expect(StubProtocol.requestCount == 1)
        }

        @Test func retriesTransientFailures() async throws {
            let result = try await run(
                .init(status: 529, body: "not json"),
                .init(failure: .networkConnectionLost),
                .init(body: events(["Done"]))
            )
            #expect(result == "Done")
            #expect(StubProtocol.requestCount == 3)
        }

        @Test func givesUpAfterThreeAttempts() async {
            await #expect(throws: RephraseError.rateLimited) {
                try await run(.init(status: 429), .init(status: 429), .init(status: 429), .init(body: events(["Late"])))
            }
            #expect(StubProtocol.requestCount == 3)
        }

        @Test func doesNotRetryWhenOffline() async {
            await #expect(throws: RephraseError.offline) { try await run(.init(failure: .notConnectedToInternet)) }
            #expect(StubProtocol.requestCount == 1)
        }

        @Test func mapsErrorsSentInsideTheStream() async {
            let body = "data: {\"type\":\"error\",\"error\":{\"type\":\"invalid_request_error\",\"message\":\"bad\"}}\n\n"
            await #expect(throws: RephraseError.unexpected(status: 200, message: "bad")) { try await run(.init(body: body)) }
        }

        @Test func buildsTheRequest() throws {
            let urlRequest = try provider.urlRequest(for: request, apiKey: "secret")
            #expect(urlRequest.value(forHTTPHeaderField: "x-api-key") == "secret")
            #expect(urlRequest.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
            #expect(urlRequest.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")

            let data = try #require(urlRequest.httpBody)
            let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(body["model"] as? String == "claude-opus-5-5")
            #expect(body["fallbacks"] as? String == "default")
            #expect((body["system"] as? String)?.contains("Style: Concise") == true)
            #expect(String(decoding: data, as: UTF8.self).contains("secret") == false)
        }

        @Test func omitsFallbackForHaiku() throws {
            var request = request
            request.modelID = "claude-haiku-5-5"
            let urlRequest = try provider.urlRequest(for: request, apiKey: "secret")
            #expect(urlRequest.value(forHTTPHeaderField: "anthropic-beta") == nil)
            #expect(String(decoding: urlRequest.httpBody ?? Data(), as: UTF8.self).contains("fallbacks") == false)
        }
    }
}
