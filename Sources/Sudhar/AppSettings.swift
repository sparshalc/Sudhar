import Foundation
import Observation
import SudharCore

/// User preferences, saved in UserDefaults. The API key is not here: it lives in the Keychain.
@MainActor
@Observable
final class AppSettings {
    var preferredStyle: WritingStyle {
        didSet { defaults.set(preferredStyle.rawValue, forKey: Key.style) }
    }
    var providerID: String {
        didSet { defaults.set(providerID, forKey: Key.provider) }
    }
    /// The chosen model of each provider, so that switching between providers keeps both choices.
    private var modelIDs: [String: String] {
        didSet { defaults.set(modelIDs, forKey: Key.models) }
    }
    var shortcut: Shortcut {
        didSet { defaults.set(try? JSONEncoder().encode(shortcut), forKey: Key.shortcut) }
    }
    var savesHistory: Bool {
        didSet { defaults.set(savesHistory, forKey: Key.savesHistory) }
    }
    var historyURL: URL {
        didSet { defaults.set(historyURL.path, forKey: Key.historyPath) }
    }

    var provider: any RephraseProvider { Providers.provider(id: providerID) }

    var modelID: String {
        get {
            // Fall back to the default if the saved model is no longer offered.
            let models = provider.models
            return models.first { $0.id == modelIDs[providerID] }?.id ?? models[0].id
        }
        set { modelIDs[providerID] = newValue }
    }

    private enum Key {
        static let style = "preferredStyle"
        static let provider = "provider"
        static let models = "models"
        static let shortcut = "shortcut"
        static let savesHistory = "savesHistory"
        static let historyPath = "historyPath"
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        providerID = Providers.provider(id: defaults.string(forKey: Key.provider)).id
        modelIDs = defaults.dictionary(forKey: Key.models) as? [String: String] ?? [:]
        preferredStyle = defaults.string(forKey: Key.style).flatMap(WritingStyle.init) ?? .clearAndSimple
        shortcut = defaults.data(forKey: Key.shortcut)
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
        savesHistory = defaults.object(forKey: Key.savesHistory) as? Bool ?? true
        historyURL = defaults.string(forKey: Key.historyPath).map { URL(filePath: $0) } ?? HistoryStore.defaultURL
    }
}
