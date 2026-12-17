import Foundation
import Testing
@testable import SudharCore

/// Provider tests share `StubProtocol`, so they must not run at the same time.
@Suite(.serialized)
enum ProviderTests {}

/// Answers requests from a queue of prepared responses instead of the network.
final class StubProtocol: URLProtocol, @unchecked Sendable {
    struct Response {
        var status = 200
        var body = ""
        var failure: URLError.Code?
    }

    nonisolated(unsafe) private static var queue: [Response] = []
    nonisolated(unsafe) private static var count = 0
    private static let lock = NSLock()

    static func prepare(_ responses: [Response]) {
        lock.withLock { queue = responses; count = 0 }
    }
    static var requestCount: Int { lock.withLock { count } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let response = Self.lock.withLock {
            Self.count += 1
            return Self.queue.isEmpty ? Response(status: 500) : Self.queue.removeFirst()
        }
        if let failure = response.failure {
            client?.urlProtocol(self, didFailWithError: URLError(failure))
            return
        }
        let http = HTTPURLResponse(url: request.url!, statusCode: response.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(response.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

extension EventStream {
    static var stubbed: EventStream {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return EventStream(session: URLSession(configuration: configuration), retryDelay: .milliseconds(1))
    }
}

extension RephraseProvider {
    /// Runs a request against prepared responses and returns the complete text.
    func run(_ request: RephraseRequest, _ responses: [StubProtocol.Response]) async throws -> String {
        StubProtocol.prepare(responses)
        var result = ""
        for try await piece in rephrase(request, apiKey: "key") { result += piece }
        return result
    }
}
