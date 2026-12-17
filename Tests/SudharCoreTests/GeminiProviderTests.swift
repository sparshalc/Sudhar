import Foundation
import Testing
@testable import SudharCore

extension ProviderTests {
    struct Gemini {
        private let provider = GeminiProvider(stream: .stubbed)
        private let request = RephraseRequest(text: "He go home", style: .concise, modelID: "gemini-3.5-flash-lite")

        private func run(_ responses: StubProtocol.Response...) async throws -> String {
            try await provider.run(request, responses)
        }

        private func stream(_ events: String...) -> StubProtocol.Response {
            .init(body: events.map { "data: \($0)\r\n\r\n" }.joined())
        }

        @Test func joinsTextAndLeavesOutThoughts() async throws {
            let result = try await run(stream(
                #"{"candidates":[{"content":{"parts":[{"text":"Hmm","thought":true}],"role":"model"},"index":0}]}"#,
                #"{"candidates":[{"content":{"parts":[{"text":"He went"}],"role":"model"},"index":0}],"modelVersion":"x"}"#,
                #"{"candidates":[{"content":{"parts":[{"text":" home."}]},"finishReason":"STOP"}],"usageMetadata":{}}"#
            ))
            #expect(result == "He went home.")
        }

        @Test func acceptsAFinalEventWithoutText() async throws {
            let result = try await run(stream(
                #"{"candidates":[{"content":{"parts":[{"text":"Done"}]}}]}"#,
                #"{"candidates":[{"content":{"role":"model"},"finishReason":"STOP"}]}"#
            ))
            #expect(result == "Done")
        }

        @Test(arguments: [
            (#"{"candidates":[{"content":{"parts":[{"text":"He"}]},"finishReason":"MAX_TOKENS"}]}"#, RephraseError.truncated),
            (#"{"candidates":[{"finishReason":"SAFETY"}]}"#, .declined),
            (#"{"candidates":[{"finishReason":"SPII"}]}"#, .declined),
            (#"{"promptFeedback":{"blockReason":"PROHIBITED_CONTENT"}}"#, .declined),
            (#"{"candidates":[{"finishReason":"STOP"}]}"#, .emptyResponse),
            (#"{"candidates":[{"content":{"parts":[{"text":"He"}]}}]}"#, .connectionLost),
        ])
        func rejectsUnusableResults(event: String, expected: RephraseError) async {
            await #expect(throws: expected) { try await run(stream(event)) }
        }

        @Test(arguments: [
            (400, #"{"code":400,"message":"x","details":[{"@type":"t","reason":"API_KEY_INVALID"}]}"#, RephraseError.invalidAPIKey),
            (400, #"{"code":400,"message":"bad"}"#, .unexpected(status: 400, message: "bad")),
            (403, #"{"code":403}"#, .accessDenied),
            (404, #"{"code":404}"#, .modelUnavailable("gemini-3.5-flash-lite")),
            (429, #"{"code":429,"details":[{"violations":[{"quotaId":"GenerateRequestsPerDayPerProjectPerModel-FreeTier"}]}]}"#, .dailyLimitReached),
        ])
        func mapsErrorsWithoutRetrying(status: Int, error: String, expected: RephraseError) async {
            await #expect(throws: expected) { try await run(.init(status: status, body: #"{"error":\#(error)}"#)) }
            #expect(StubProtocol.requestCount == 1)
        }

        @Test func retriesShortLimitsAndOutages() async throws {
            let perMinute = #"{"error":{"code":429,"details":[{"violations":[{"quotaId":"GenerateRequestsPerMinutePerProjectPerModel"}]}]}}"#
            let result = try await run(
                .init(status: 429, body: perMinute),
                .init(status: 503),
                stream(#"{"candidates":[{"content":{"parts":[{"text":"Done"}]},"finishReason":"STOP"}]}"#)
            )
            #expect(result == "Done")
        }

        @Test(arguments: [("gemini-3.5-flash-lite", "MINIMAL"), ("gemini-3.8-flash", "LOW"), ("gemini-4-hydrogen", "LOW")])
        func buildsTheRequest(model: String, thinkingLevel: String) throws {
            let request = RephraseRequest(text: "He go home", style: .concise, modelID: model)
            let urlRequest = try provider.urlRequest(for: request, apiKey: "secret")
            #expect(
                urlRequest.url?.absoluteString
                    == "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?alt=sse"
            )
            #expect(urlRequest.value(forHTTPHeaderField: "x-goog-api-key") == "secret")
            let body = String(decoding: urlRequest.httpBody ?? Data(), as: UTF8.self)
            #expect(body.contains(#""thinkingLevel":"\#(thinkingLevel)""#))
            #expect(body.contains("Style: Concise") && body.contains("He go home") && !body.contains("secret"))
        }
    }
}
