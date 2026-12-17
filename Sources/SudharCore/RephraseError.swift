import Foundation

public enum RephraseError: LocalizedError, Equatable, Sendable {
    case invalidAPIKey
    case billing
    case accessDenied
    case modelUnavailable(String)
    case textTooLong
    case rateLimited
    case dailyLimitReached
    case spendLimitReached
    case serviceUnavailable
    case declined
    case truncated
    case emptyResponse
    case offline
    case timedOut
    case connectionLost
    case unexpected(status: Int, message: String?)

    public var errorDescription: String? {
        switch self {
        case .invalidAPIKey:
            "The AI service did not accept your API key. Check that it is complete and still active."
        case .billing:
            "There is a billing problem with your AI account. Check your credit balance and payment details."
        case .accessDenied:
            "Your API key is not allowed to make this request. Check its permissions."
        case .modelUnavailable(let model):
            "The model “\(model)” is not available to your account. Choose another one in Settings."
        case .textTooLong:
            "The selected text is too long. Select up to \(RephraseRequest.maximumLength.formatted()) characters."
        case .rateLimited:
            "Too many requests in a short time. Wait a moment and try again."
        case .dailyLimitReached:
            "You have reached today’s limit for this model. Choose another model in Settings, or try again tomorrow."
        case .spendLimitReached:
            "Your AI account has reached its spending limit."
        case .serviceUnavailable:
            "The AI service is busy right now. Try again in a moment."
        case .declined:
            "The AI service declined to rephrase this text."
        case .truncated:
            "The result was cut off before it was complete. Try a shorter selection."
        case .emptyResponse:
            "The AI service sent back an empty result."
        case .offline:
            "You appear to be offline. Check your internet connection."
        case .timedOut:
            "The AI service took too long to respond."
        case .connectionLost:
            "The connection to the AI service was lost."
        case .unexpected(let status, let message):
            if let message, !message.isEmpty {
                "The AI service returned an error (\(status)): \(message)"
            } else {
                "The AI service returned an unexpected error (\(status))."
            }
        }
    }

    /// Whether sending the same request again has a fair chance of working.
    public var isTransient: Bool {
        switch self {
        case .rateLimited, .serviceUnavailable, .timedOut, .connectionLost: true
        default: false
        }
    }

    init(_ error: URLError) {
        switch error.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff: self = .offline
        case .timedOut: self = .timedOut
        default: self = .connectionLost
        }
    }
}
