import AppKit
import SudharCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private lazy var model: RephraseModel = RephraseModel(
        settings: settings,
        keyStore: KeychainAPIKeyStore(service: "io.github.sparshalc.sudhar.api-key")
    )
    private lazy var statusItem: StatusItemController = StatusItemController(
        model: model,
        actions: .init(
            rephrase: { [unowned self] in rephraseSelection() },
            showAPIKey: { [unowned self] in
                model.showAPIKeyEntry()
                popup.show()
            },
            showSettings: { [unowned self] in showSettings() }
        )
    )
    private lazy var popup: PopupController = PopupController(
        model: model,
        statusItemWindow: { [unowned self] in statusItem.window },
        openSettings: { [unowned self] in showSettings() }
    )
    private lazy var hotKey = HotKey { [unowned self] in rephraseSelection() }
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMainMenu()
        _ = statusItem
        let isShortcutFree = hotKey.register(settings.shortcut)

        Task {
            // The menu bar icon gets its final position shortly after launch.
            try? await Task.sleep(for: .milliseconds(400))
            if !isShortcutFree {
                showSettings()
            } else if model.needsSetup {
                model.showSetup()
                popup.show()
            }
        }
    }

    /// Opening the app again, for example from Finder, shows Settings: useful when the icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func rephraseSelection() {
        // A second press while the first is still reading would interfere with the clipboard.
        guard model.phase != .reading else { return }
        // Closing first returns the keyboard focus to the app that has the selection.
        popup.close()
        popup.show(takingFocus: false)
        model.rephraseSelection { [weak self] in self?.popup.takeFocus() }
    }

    // MARK: - Settings

    @objc private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(
                model: model,
                settings: settings,
                onRecordingShortcut: { [unowned self] isRecording in
                    if isRecording { hotKey.unregister() } else { _ = hotKey.register(settings.shortcut) }
                },
                onChangeShortcut: { [unowned self] in changeShortcut(to: $0) }
            )
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Sudhar Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func changeShortcut(to new: Shortcut) -> String? {
        guard hotKey.register(new) else {
            _ = hotKey.register(settings.shortcut)
            return "\(new.displayName) is already used by another app."
        }
        settings.shortcut = new
        return nil
    }

    // MARK: - Main menu

    /// Menu bar apps do not show a main menu, but without one ⌘V and the other
    /// editing shortcuts do not work in text fields.
    private func makeMainMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        app.addItem(withTitle: "Quit Sudhar", action: #selector(NSApplication.terminate), keyEquivalent: "q")

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")

        let main = NSMenu()
        for submenu in [app, edit, window] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        return main
    }
}
