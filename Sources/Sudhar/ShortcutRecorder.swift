import AppKit
import SudharCore
import SwiftUI

/// A button that records the next key combination the user presses.
struct ShortcutRecorder: View {
    let shortcut: Shortcut
    /// Called when recording starts and stops, so the current shortcut can be paused.
    let onRecording: (Bool) -> Void
    /// Returns an error message if the shortcut cannot be used.
    let onChange: (Shortcut) -> String?

    @State private var monitor: Any?
    @State private var error: String?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button(isRecording ? "Press a shortcut…" : shortcut.displayName) {
                if isRecording { stop() } else { start() }
            }
            .accessibilityLabel(isRecording ? "Press a shortcut" : "Shortcut \(shortcut.displayName)")
            .accessibilityHint("Records a new keyboard shortcut. Press Escape to cancel.")
            if let error {
                Text(error).font(.callout).foregroundStyle(.red)
            }
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        error = nil
        onRecording(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { record(event) }
            return nil
        }
    }

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        onRecording(false)
    }

    private func record(_ event: NSEvent) {
        guard let new = Shortcut(event) else { return }
        if new.keyCode == 53 { // Escape
            stop()
            return
        }
        guard new.isUsable else {
            error = "Include ⌘, ⌥ or ⌃."
            return
        }
        stop()
        error = onChange(new)
    }
}
