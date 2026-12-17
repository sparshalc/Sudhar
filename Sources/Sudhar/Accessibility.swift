import AppKit
import ApplicationServices

/// The permission that lets the app read selected text and send the Copy command to other apps.
@MainActor
enum Accessibility {
    static var isGranted: Bool { AXIsProcessTrusted() }

    static func requestAccess() {
        // Asking with a prompt is what adds the app to the list in System Settings.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        )
    }
}
