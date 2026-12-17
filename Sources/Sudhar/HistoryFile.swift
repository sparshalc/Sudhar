import AppKit
import UniformTypeIdentifiers

/// Opening, revealing and choosing the history file.
@MainActor
enum HistoryFile {
    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    static func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func choose(for settings: AppSettings) {
        let panel = NSSavePanel()
        panel.title = "Choose History File"
        panel.prompt = "Choose"
        panel.message = "New entries are added to the end. If you choose an existing file, "
            + "its content is kept, even though macOS asks about replacing it."
        // Adding text to any other kind of file would damage it.
        panel.allowedContentTypes = [UTType(filenameExtension: "md"), .plainText].compactMap { $0 }
        panel.directoryURL = settings.historyURL.deletingLastPathComponent()
        panel.nameFieldStringValue = settings.historyURL.lastPathComponent

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.historyURL = url
        settings.savesHistory = true
    }
}
