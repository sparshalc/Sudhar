import AppKit
import ApplicationServices
import Carbon.HIToolbox

enum SelectionError: LocalizedError {
    case nothingSelected
    case passwordField
    case clipboardDenied

    var errorDescription: String? {
        switch self {
        case .nothingSelected:
            "No text is selected. Select some text in any app, then try again."
        case .passwordField:
            "Text in password fields is private and cannot be rephrased."
        case .clipboardDenied:
            "This app only shares its selection through the clipboard. Allow Sudhar under "
                + "System Settings › Privacy & Security › Paste from Other Apps."
        }
    }
}

/// Reads the selected text of the frontmost app without changing it.
///
/// Native text fields answer through the Accessibility API. Many other apps (browsers,
/// Electron apps, terminals) do not, so for those the app sends ⌘C, reads the clipboard
/// and puts the previous clipboard content back.
@MainActor
struct SelectionReader {
    func read() async throws -> String {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { throw SelectionError.nothingSelected }

        let pid = app.processIdentifier
        // These calls wait for the other app, so keep them off the main thread.
        let answer = await Task.detached { Self.askAccessibility(pid: pid) }.value

        var uncertainText: String?
        switch answer {
        case .text(let text, isReliable: true): return text
        case .text(let text, isReliable: false): uncertainText = text
        case .passwordField: throw SelectionError.passwordField
        case .unavailable: break
        }

        do {
            // In its own task, so that cancelling never leaves the user's clipboard changed.
            let copying = Task { try await copySelection() }
            if let text = try await copying.value, !text.isBlank { return text }
        } catch {
            guard uncertainText != nil else { throw error }
        }
        guard let uncertainText else { throw SelectionError.nothingSelected }
        return uncertainText
    }

    // MARK: - Accessibility

    private enum Answer: Sendable {
        case text(String, isReliable: Bool)
        case passwordField
        case unavailable
    }

    private nonisolated static func askAccessibility(pid: pid_t) -> Answer {
        // Setting it on the system-wide element applies to every element.
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, 0.5)

        let app = AXUIElementCreateApplication(pid)
        guard let focused = value(kAXFocusedUIElementAttribute, of: app)
                ?? value(kAXFocusedUIElementAttribute, of: systemWide),
              CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return .unavailable }
        let element = focused as! AXUIElement

        if value(kAXSubroleAttribute, of: element) as? String == kAXSecureTextFieldSubrole {
            return .passwordField
        }
        guard let text = value(kAXSelectedTextAttribute, of: element) as? String, !text.isBlank else {
            return .unavailable
        }
        // Web pages and custom views often lose line breaks here, and copying does not.
        let role = value(kAXRoleAttribute, of: element) as? String ?? ""
        let textRoles = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]
        return .text(text, isReliable: textRoles.contains(role))
    }

    private nonisolated static func value(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return result == .success ? value : nil
    }

    // MARK: - Copy command

    private func copySelection() async throws -> String? {
        let pasteboard = NSPasteboard.general
        if #available(macOS 15.4, *), pasteboard.accessBehavior == .alwaysDeny {
            throw SelectionError.clipboardDenied
        }

        // The shortcut's own keys may still be down, which would turn ⌘C into something else.
        await wait(upTo: .milliseconds(800)) {
            CGEventSource.flagsState(.combinedSessionState)
                .isDisjoint(with: [.maskAlternate, .maskShift, .maskControl, .maskCommand])
        }

        let snapshot = PasteboardSnapshot(pasteboard)
        let countBefore = pasteboard.changeCount
        sendCopyCommand()

        guard await wait(upTo: .seconds(1), until: { pasteboard.changeCount != countBefore }) else {
            return nil
        }
        // Apps clear the clipboard first and add the text a moment later.
        await wait(upTo: .milliseconds(200)) { pasteboard.string(forType: .string) != nil }

        let text = copiedWholeLine(pasteboard) ? nil : pasteboard.string(forType: .string)
        snapshot.restore(to: pasteboard)
        return text
    }

    private func sendCopyCommand() {
        let key = KeyboardLayout.keyCode(for: "c") ?? CGKeyCode(kVK_ANSI_C)
        let source = CGEventSource(stateID: .privateState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgSessionEventTap)
        }
    }

    /// With nothing selected, VS Code and apps based on it copy the whole current line,
    /// and say so in the clipboard data.
    private func copiedWholeLine(_ pasteboard: NSPasteboard) -> Bool {
        guard let data = pasteboard.data(forType: .init("org.chromium.web-custom-data")),
              let marker = #""isFromEmptySelection":true"#.data(using: .utf16LittleEndian)
        else { return false }
        return data.range(of: marker) != nil
    }

    @discardableResult
    private func wait(upTo limit: Duration, until condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + limit
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }
}

/// A copy of everything on the clipboard, in every format.
@MainActor
private struct PasteboardSnapshot {
    private let items: [[(type: NSPasteboard.PasteboardType, data: Data)]]

    init(_ pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.writeObjects(items.enumerated().map { index, contents in
            let item = NSPasteboardItem()
            for (type, data) in contents { item.setData(data, forType: type) }
            // Tells clipboard managers that this is not a new copy (see nspasteboard.org).
            if index == 0 { item.setData(Data(), forType: .init("org.nspasteboard.RestoredType")) }
            return item
        })
    }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
