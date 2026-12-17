import SudharCore
import SwiftUI

struct ProviderPicker: View {
    @Bindable var model: RephraseModel

    var body: some View {
        Picker("Service", selection: $model.providerID) {
            ForEach(Providers.all, id: \.id) { Text($0.name).tag($0.id) }
        }
    }
}

/// Enters, replaces or removes the API key. Used in the popup and in Settings.
/// A saved key is never shown again.
struct APIKeyField: View {
    let model: RephraseModel
    var isFocusedInitially = false
    var didSave: () -> Void = {}

    @State private var draft = ""
    @State private var error: String?
    @FocusState private var isFocused: Bool

    private var provider: any RephraseProvider { model.settings.provider }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SecureField(
                    "API key",
                    text: $draft,
                    prompt: Text(model.hasAPIKey ? "Saved. Paste a new key to replace it" : provider.apiKeyPlaceholder)
                )
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.leading)
                .focused($isFocused)
                .onSubmit(save)

                Button("Save", action: save)
                    .disabled(draft.isBlank)
            }

            if let error {
                Text(error).font(.callout).foregroundStyle(.red)
            }

            HStack(spacing: 4) {
                Label("Encrypted in your Mac’s Keychain", systemImage: "lock.fill")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Spacer()
                if model.hasAPIKey {
                    Button("Remove Key", role: .destructive, action: remove).buttonStyle(.link)
                } else {
                    Link("Get a key", destination: provider.apiKeyURL)
                }
            }
            .font(.callout)

            if let notice = provider.dataNotice {
                Text(notice)
                    .font(.callout)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { isFocused = isFocusedInitially }
        .onChange(of: model.providerID) {
            // A key typed for one service must not be saved for another.
            draft = ""
            error = nil
        }
    }

    private func save() {
        guard !draft.isBlank else { return }
        perform {
            try model.saveAPIKey(draft)
            draft = ""
            didSave()
        }
    }

    private func remove() {
        perform { try model.deleteAPIKey() }
    }

    private func perform(_ action: () throws -> Void) {
        do {
            error = nil
            try action()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
