import AppKit
import SudharCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let model: RephraseModel
    @Bindable var settings: AppSettings
    let onRecordingShortcut: (Bool) -> Void
    let onChangeShortcut: (Shortcut) -> String?

    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("AI Service") {
                ProviderPicker(model: model)
                LabeledContent("API key") { APIKeyField(model: model) }
                Picker("Model", selection: $settings.modelID) {
                    ForEach(settings.provider.models) { model in
                        Text("\(model.name) (\(model.detail))").tag(model.id)
                    }
                }
            }

            Section("Rephrasing") {
                Picker("Preferred style", selection: $settings.preferredStyle) {
                    ForEach(WritingStyle.allCases) { Text($0.title).tag($0) }
                }
                LabeledContent("Keyboard shortcut") {
                    ShortcutRecorder(
                        shortcut: settings.shortcut,
                        onRecording: onRecordingShortcut,
                        onChange: onChangeShortcut
                    )
                }
            }

            Section {
                Toggle("Save history to a file", isOn: $settings.savesHistory)
                LabeledContent("File") {
                    VStack(alignment: .trailing, spacing: 8) {
                        Text((settings.historyURL.path as NSString).abbreviatingWithTildeInPath)
                            .textSelection(.enabled)
                            .multilineTextAlignment(.trailing)
                        HStack {
                            Button("Show in Finder") { HistoryFile.reveal(settings.historyURL) }
                                .disabled(!HistoryFile.exists(settings.historyURL))
                            Button("Choose…") { HistoryFile.choose(for: settings) }
                        }
                    }
                }
                .disabled(!settings.savesHistory)
            } header: {
                Text("History")
            } footer: {
                Text("The file contains the original and rephrased text, and is not encrypted.")
                    .foregroundStyle(.secondary)
            }

            Section("General") {
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, isOn in setOpensAtLogin(isOn) }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        let service = SMAppService.mainApp
        guard isOn != (service.status == .enabled) else { return }
        do {
            loginError = nil
            if isOn { try service.register() } else { try service.unregister() }
        } catch {
            loginError = error.localizedDescription
            opensAtLogin = service.status == .enabled
        }
    }
}
