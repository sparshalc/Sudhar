public enum WritingStyle: String, CaseIterable, Identifiable, Sendable {
    case clearAndSimple
    case professional
    case casual
    case friendly
    case concise

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .clearAndSimple: "Clear & Simple"
        case .professional: "Professional"
        case .casual: "Casual"
        case .friendly: "Friendly"
        case .concise: "Concise"
        }
    }

    /// Added to the system prompt to set the tone of the rewrite.
    var instruction: String {
        switch self {
        case .clearAndSimple:
            "Clear and simple. Use short sentences and common words that any reader understands on the first read."
        case .professional:
            "Professional. Polite, confident and suitable for work, without sounding stiff, formal or full of business jargon."
        case .casual:
            "Casual. Relaxed and conversational, the way a fluent speaker writes to a colleague they know well. Contractions are fine."
        case .friendly:
            "Friendly. Warm and positive, without adding compliments, emoji or enthusiasm that the writer did not express."
        case .concise:
            "Concise. As short as possible while keeping every fact, request and condition. Remove filler and repetition."
        }
    }
}
