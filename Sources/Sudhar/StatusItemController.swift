import AppKit
import SudharCore

/// The menu bar icon and its menu.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    struct Actions {
        var rephrase: () -> Void
        var showAPIKey: () -> Void
        var showSettings: () -> Void
    }

    private let model: RephraseModel
    private let actions: Actions
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    var window: NSWindow? { statusItem.button?.window }

    init(model: RephraseModel, actions: Actions) {
        self.model = model
        self.actions = actions
        super.init()

        statusItem.button?.image = NSImage(
            systemSymbolName: "character.bubble", accessibilityDescription: "Sudhar"
        )
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Builds the menu each time it opens, so it always matches the current settings.
    func menuNeedsUpdate(_ menu: NSMenu) {
        let settings = model.settings
        menu.removeAllItems()

        let rephrase = menu.addItem("Rephrase Selection", actions.rephrase)
        if let (key, modifiers) = settings.shortcut.menuKeyEquivalent {
            rephrase.keyEquivalent = key
            rephrase.keyEquivalentModifierMask = modifiers
        }

        let styles = menu.addSubmenu("Style")
        for style in WritingStyle.allCases {
            let item = styles.addItem(style.title) { settings.preferredStyle = style }
            item.state = style == settings.preferredStyle ? .on : .off
        }

        menu.addItem(.separator())
        let services = menu.addSubmenu("AI Service")
        for provider in Providers.all {
            let item = services.addItem(provider.name) { [model, actions] in
                model.providerID = provider.id
                if !model.hasAPIKey { actions.showAPIKey() }
            }
            item.state = provider.id == model.providerID ? .on : .off
        }
        menu.addItem(model.hasAPIKey ? "API Key…" : "Add API Key…", actions.showAPIKey)

        let history = menu.addSubmenu("History")
        let fileExists = HistoryFile.exists(settings.historyURL)
        history.addItem("Open History File") { HistoryFile.open(settings.historyURL) }.isEnabled = fileExists
        history.addItem("Show in Finder") { HistoryFile.reveal(settings.historyURL) }.isEnabled = fileExists
        history.addItem("Choose File…") { HistoryFile.choose(for: settings) }
        history.addItem(.separator())
        history.addItem("Save History") { settings.savesHistory.toggle() }.state = settings.savesHistory ? .on : .off

        menu.addItem(.separator())
        menu.addItem("Settings…", actions.showSettings).keyEquivalent = ","
        menu.addItem("Quit Sudhar") { NSApp.terminate(nil) }.keyEquivalent = "q"
    }
}

/// A menu item that runs a closure.
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("Not used") }

    @objc private func run() { handler() }
}

private extension NSMenu {
    @discardableResult
    func addItem(_ title: String, _ handler: @escaping () -> Void) -> NSMenuItem {
        let item = ActionItem(title: title, handler: handler)
        addItem(item)
        return item
    }

    func addSubmenu(_ title: String) -> NSMenu {
        let submenu = NSMenu(title: title)
        // Items are enabled explicitly above.
        submenu.autoenablesItems = false
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        addItem(item)
        return submenu
    }
}
