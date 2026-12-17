import AppKit
import Observation
import SudharCore

/// The state behind the popup: what was selected, what came back, and what the user can do next.
@MainActor
@Observable
final class RephraseModel {
    enum Phase: Equatable {
        // Setup
        case needsAPIKey
        case needsAccessibility
        case ready
        // Rephrasing
        case reading
        case writing(String)
        case finished(String)
        case failed(Failure)
    }

    struct Failure: Equatable {
        enum Action { case retry, changeAPIKey, openSettings, none }
        var message: String
        var action: Action
    }

    private(set) var phase = Phase.ready
    private(set) var original: String?
    private(set) var style = WritingStyle.clearAndSimple
    /// Set when the result is fine but could not be added to the history file.
    private(set) var historyWarning: String?
    private(set) var hasAPIKey = false

    let settings: AppSettings
    @ObservationIgnored private let keyStore: any APIKeyStore
    @ObservationIgnored private let history = HistoryStore()
    @ObservationIgnored private let selectionReader = SelectionReader()
    @ObservationIgnored private var task: Task<Void, Never>?

    init(settings: AppSettings, keyStore: any APIKeyStore) {
        self.settings = settings
        self.keyStore = keyStore
        hasAPIKey = keyStore.hasKey(for: settings.providerID)
    }

    /// Each provider has its own API key.
    var providerID: String {
        get { settings.providerID }
        set {
            settings.providerID = newValue
            hasAPIKey = keyStore.hasKey(for: newValue)
        }
    }

    var needsSetup: Bool { !hasAPIKey || !Accessibility.isGranted }

    // MARK: - Setup

    func showSetup() {
        reset()
        phase = nextSetupPhase
    }

    func showAPIKeyEntry() {
        reset()
        phase = .needsAPIKey
    }

    /// Asks for a new key but keeps the selected text, so that saving the key continues with it.
    func changeAPIKey() {
        task?.cancel()
        phase = .needsAPIKey
    }

    func continueSetup() {
        if original != nil, hasAPIKey {
            rephrase()
        } else {
            phase = nextSetupPhase
        }
    }

    private var nextSetupPhase: Phase {
        if !hasAPIKey { return .needsAPIKey }
        return Accessibility.isGranted ? .ready : .needsAccessibility
    }

    func saveAPIKey(_ key: String) throws {
        try keyStore.save(key, for: settings.providerID)
        hasAPIKey = true
    }

    func deleteAPIKey() throws {
        try keyStore.deleteKey(for: settings.providerID)
        hasAPIKey = false
    }

    // MARK: - Rephrasing

    /// Reads the selection and rephrases it. `didRead` runs once the other app no longer
    /// needs the keyboard focus, which it must keep until its text has been read.
    func rephraseSelection(didRead: @escaping () -> Void) {
        reset()
        guard Accessibility.isGranted else {
            phase = .needsAccessibility
            didRead()
            return
        }
        style = settings.preferredStyle
        phase = .reading
        task = Task {
            do {
                let text = try await selectionReader.read()
                try Task.checkCancellation()
                guard text.count <= RephraseRequest.maximumLength else { throw RephraseError.textTooLong }
                original = text
                rephrase()
            } catch is CancellationError {
                return
            } catch {
                phase = .failed(Failure(message: error.localizedDescription, action: .none))
            }
            didRead()
        }
    }

    func rephrase(as newStyle: WritingStyle? = nil) {
        guard let original else { return }
        if let newStyle { style = newStyle }
        task?.cancel()
        historyWarning = nil
        guard hasAPIKey else {
            phase = .needsAPIKey
            return
        }
        phase = .writing("")
        task = Task { await run(text: original) }
    }

    private func run(text: String) async {
        let provider = settings.provider
        let keyStore = keyStore
        let request = RephraseRequest(text: text, style: style, modelID: settings.modelID)
        do {
            // Off the main thread, because macOS may ask the user to allow Keychain access.
            let key = try await Task.detached { try keyStore.key(for: provider.id) }.value
            try Task.checkCancellation()
            guard let key else {
                hasAPIKey = false
                phase = .needsAPIKey
                return
            }

            var output = ""
            for try await piece in provider.rephrase(request, apiKey: key) {
                output += piece
                phase = .writing(output)
            }
            // A cancelled stream ends without an error, so check before using the result.
            try Task.checkCancellation()

            let result = Prompt.clean(output)
            guard !result.isEmpty else { throw RephraseError.emptyResponse }
            phase = .finished(result)
            await addToHistory(HistoryEntry(style: request.style, original: text, rephrased: result))
        } catch {
            // After a cancellation, a newer request or a closed popup owns the state.
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            phase = .failed(Failure(message: error.localizedDescription, action: Self.action(for: error)))
        }
    }

    private func addToHistory(_ entry: HistoryEntry) async {
        guard settings.savesHistory else { return }
        do {
            try await history.append(entry, to: settings.historyURL)
        } catch {
            guard !Task.isCancelled else { return }
            historyWarning = "Not saved to history. \(error.localizedDescription)"
        }
    }

    private static func action(for error: any Error) -> Failure.Action {
        switch error as? RephraseError {
        case .invalidAPIKey, .accessDenied: .changeAPIKey
        case .modelUnavailable, .dailyLimitReached: .openSettings
        case .textTooLong: .none
        default: .retry
        }
    }

    func copyResult() {
        guard case .finished(let result) = phase else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result, forType: .string)
    }

    /// Stops any work and forgets the text.
    func reset() {
        task?.cancel()
        task = nil
        original = nil
        historyWarning = nil
        phase = .ready
    }
}
