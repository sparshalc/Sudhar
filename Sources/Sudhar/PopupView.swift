import AppKit
import SudharCore
import SwiftUI

struct PopupView: View {
    static let width: CGFloat = 480

    let model: RephraseModel
    let close: () -> Void
    let openSettings: () -> Void

    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            switch model.phase {
            case .needsAPIKey: apiKeySetup
            case .needsAccessibility: accessibilitySetup
            case .ready: ready
            case .reading: progress("Reading selection…")
            case .writing, .finished, .failed: comparison
            }
        }
        .padding(16)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 4) {
            if model.original != nil, model.phase != .needsAPIKey {
                ForEach(Array(WritingStyle.allCases.enumerated()), id: \.element) { index, style in
                    StyleButton(style: style, number: index + 1, isSelected: style == model.style) {
                        model.rephrase(as: style)
                    }
                }
            } else {
                Text(title).font(.headline)
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark.circle.fill").symbolRenderingMode(.hierarchical).imageScale(.large)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .keyboardShortcut(.cancelAction)
            .help("Close (Esc)")
            .accessibilityLabel("Close")
        }
    }

    private var title: String {
        switch model.phase {
        case .needsAPIKey: model.hasAPIKey ? "API Key" : "Add Your API Key"
        case .needsAccessibility: "Allow Access to Selected Text"
        default: "Sudhar"
        }
    }

    // MARK: - Setup

    private var apiKeySetup: some View {
        VStack(alignment: .leading, spacing: 12) {
            ProviderPicker(model: model).fixedSize()
            APIKeyField(model: model, isFocusedInitially: true, didSave: model.continueSetup)
            if model.hasAPIKey {
                // For switching to a service whose key is already saved.
                HStack {
                    Spacer()
                    Button(model.original == nil ? "Done" : "Continue", action: model.continueSetup)
                }
            }
        }
    }

    private var accessibilitySetup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("To read the text you select in other apps, turn on Sudhar under Accessibility in System Settings.")
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Open System Settings", action: Accessibility.requestAccess)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .task {
            // macOS does not announce the change, so check while this is on screen.
            while !Accessibility.isGranted {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
            model.continueSetup()
        }
    }

    private var ready: some View {
        Text("Ready. Select text in any app and press **\(model.settings.shortcut.displayName)**.")
            .foregroundStyle(.secondary)
    }

    // MARK: - Result

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let original = model.original {
                section("Original") {
                    FittingScrollView(maxHeight: 96) {
                        Text(original).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                Divider()
            }

            switch model.phase {
            case .writing(let text) where text.isEmpty:
                progress("Rephrasing…")
            case .writing(let text):
                section("Rephrased", isWorking: true) { result(text) }
            case .finished(let text):
                section("Rephrased") { result(text) }
                Divider()
                footer
            case .failed(let failure):
                failureView(failure)
            default:
                EmptyView()
            }
        }
    }

    private func result(_ text: String) -> some View {
        FittingScrollView(maxHeight: 320) {
            Text(text).font(.title3).textSelection(.enabled)
        }
    }

    private var footer: some View {
        HStack {
            if let warning = model.historyWarning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Try Again") { model.rephrase() }
                .keyboardShortcut("r")
                .help("Rephrase again (⌘R)")
            Button(action: copy) {
                Label(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc")
            }
            .keyboardShortcut(.defaultAction)
            .help("Copy the rephrased text (Return)")
        }
    }

    private func copy() {
        guard !didCopy else { return }
        model.copyResult()
        didCopy = true
        Task {
            // Long enough to see the confirmation. Closing returns the focus to the user's app.
            try? await Task.sleep(for: .milliseconds(450))
            didCopy = false
            close()
        }
    }

    private func failureView(_ failure: RephraseModel.Failure) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(failure.message, systemImage: "exclamationmark.triangle")
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if failure.action != .none {
                HStack {
                    Spacer()
                    switch failure.action {
                    case .retry:
                        Button("Try Again") { model.rephrase() }.keyboardShortcut(.defaultAction)
                    case .changeAPIKey:
                        Button("Change API Key") { model.changeAPIKey() }.keyboardShortcut(.defaultAction)
                    case .openSettings:
                        Button("Open Settings", action: openSettings).keyboardShortcut(.defaultAction)
                    case .none:
                        EmptyView()
                    }
                }
            }
        }
    }

    // MARK: - Pieces

    private func progress(_ label: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(label).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func section(
        _ title: String,
        isWorking: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                if isWorking { ProgressView().controlSize(.mini) }
            }
            content()
        }
    }
}

private struct StyleButton: View {
    let style: WritingStyle
    let number: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(style.title)
                .font(.callout)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character("\(number)")))
        .help("\(style.title) (⌘\(number))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// As tall as its content, up to a limit, and scrolls after that.
private struct FittingScrollView<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(contentHeight, maxHeight))
    }
}
