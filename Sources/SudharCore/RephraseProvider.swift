import Foundation

public struct RephraseRequest: Sendable {
    /// Longer selections are refused with an error rather than silently cut.
    public static let maximumLength = 20_000

    public var text: String
    public var style: WritingStyle
    public var modelID: String

    public init(text: String, style: WritingStyle, modelID: String) {
        self.text = text
        self.style = style
        self.modelID = modelID
    }
}

public struct ProviderModel: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let detail: String
}

/// An AI service that can rephrase text.
///
/// To support another service, implement this protocol and add it to
/// `Providers.all`. Settings, key storage and the popup pick it up from there.
public protocol RephraseProvider: Sendable {
    /// Stable identifier. It also names the provider's API key in the Keychain.
    var id: String { get }
    var name: String { get }
    var apiKeyPlaceholder: String { get }
    /// Where the user can create an API key.
    var apiKeyURL: URL { get }
    /// Something the user should know about how the service uses their text.
    var dataNotice: String? { get }
    /// The first model is the default.
    var models: [ProviderModel] { get }

    /// Streams the rewritten text in pieces. Failures are reported as `RephraseError`.
    /// When the stream throws, text received so far must be discarded.
    func rephrase(_ request: RephraseRequest, apiKey: String) -> AsyncThrowingStream<String, Error>
}

public enum Providers {
    /// The first provider is the default.
    public static let all: [any RephraseProvider] = [GeminiProvider(), AnthropicProvider()]

    public static func provider(id: String?) -> any RephraseProvider {
        all.first { $0.id == id } ?? all[0]
    }
}
