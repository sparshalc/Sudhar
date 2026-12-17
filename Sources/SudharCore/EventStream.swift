import Foundation

/// Understands the streamed responses of one AI service. A new reader is made for every attempt.
protocol EventReader {
    /// True once the service has said that the text is complete.
    var isFinished: Bool { get }
    /// Returns the text in one event, if it has any. Throws a `RephraseError` if the result cannot be used.
    mutating func read(_ event: Data) throws -> String?
    /// Explains a response whose HTTP status is not 200.
    func error(status: Int, body: Data) -> RephraseError
}

/// Sends a request and streams the text from the server-sent events in the response.
/// Temporary failures are retried, as long as no text has arrived yet.
struct EventStream: Sendable {
    private static let maximumAttempts = 3

    static let standard: EventStream = {
        // Ephemeral: no cache, cookies or credentials are written to disk.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 300
        return EventStream(session: URLSession(configuration: configuration), retryDelay: .milliseconds(600))
    }()

    let session: URLSession
    let retryDelay: Duration

    func text(
        for request: @escaping @Sendable () throws -> URLRequest,
        reader: @escaping @Sendable () -> any EventReader
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await send(request(), reader: reader) { continuation.yield($0) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func send(
        _ request: URLRequest,
        reader: () -> any EventReader,
        onText: (String) -> Void
    ) async throws {
        var attempt = 1
        while true {
            var receivedText = false
            do {
                try await receive(request, reader: reader()) {
                    receivedText = true
                    onText($0)
                }
                return
            } catch let error as RephraseError
                where error.isTransient && !receivedText && attempt < Self.maximumAttempts {
                try await Task.sleep(for: retryDelay * attempt)
                attempt += 1
            }
        }
    }

    private func receive(
        _ request: URLRequest,
        reader: any EventReader,
        onText: (String) -> Void
    ) async throws {
        var reader = reader
        var hasText = false
        do {
            let (bytes, response) = try await session.bytes(for: request, delegate: RedirectBlocker())
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                var body = Data()
                for try await byte in bytes.prefix(64 * 1024) { body.append(byte) }
                throw reader.error(status: status, body: body)
            }

            // Split on line feeds only. `bytes.lines` also splits on characters such as U+2028,
            // which may appear unescaped inside the JSON.
            let prefix = Data("data:".utf8)
            var line = Data()
            for try await byte in bytes {
                guard byte == UInt8(ascii: "\n") else {
                    line.append(byte)
                    continue
                }
                defer { line.removeAll(keepingCapacity: true) }
                guard line.starts(with: prefix) else { continue }
                if let text = try reader.read(Data(line.dropFirst(prefix.count))), !text.isEmpty {
                    hasText = true
                    onText(text)
                }
            }
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw RephraseError(error)
        } catch is DecodingError {
            // Skipping an unreadable event could silently lose part of the text.
            throw RephraseError.connectionLost
        }
        // Without the service's end signal, the text is incomplete.
        guard reader.isFinished else { throw RephraseError.connectionLost }
        guard hasText else { throw RephraseError.emptyResponse }
    }
}

/// URLSession copies custom headers when it follows a redirect. The services do not
/// redirect, so refuse to, and never send the API key to another host.
private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
