import Foundation
import Testing
@testable import SudharCore

struct PromptTests {
    @Test func removesWrapperTagsAndWhitespace() {
        #expect(Prompt.clean("\n<text>\nHello\n</text>\n") == "Hello")
        #expect(Prompt.clean("  Use <text> here.  ") == "Use <text> here.")
    }
}

struct ShortcutTests {
    @Test func standardShortcut() {
        #expect(Shortcut.standard.displayName == "⌥⇧R")
        #expect(Shortcut.standard.isUsable)
    }

    @Test func needsARealModifierUnlessItIsAFunctionKey() {
        #expect(!Shortcut(keyCode: 15, modifiers: [.shift], keyName: "R").isUsable)
        #expect(!Shortcut(keyCode: 3, modifiers: [], keyName: "F").isUsable)
        #expect(Shortcut(keyCode: 96, modifiers: [], keyName: "F5").isUsable)
    }
}

struct HistoryStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "sudhar-\(UUID().uuidString)")
    private let entry = HistoryEntry(style: .friendly, original: "line one\n\n## two", rephrased: "Better")

    @Test func appendsWithoutTouchingExistingContent() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "notes.md")
        try "My notes\n\n".write(to: url, atomically: true, encoding: .utf8)

        let store = HistoryStore()
        try await store.append(entry, to: url)
        try await store.append(entry, to: url)

        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.hasPrefix("My notes\n\n## "))
        #expect(text.contains("> line one\n>\n> ## two\n"))
        #expect(text.components(separatedBy: "\n## ").count == 3)
    }

    @Test func newFilesArePrivate() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "new.md")
        try await HistoryStore().append(entry, to: url)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    @Test func reportsAMissingFolder() async {
        await #expect(throws: HistoryError.self) {
            try await HistoryStore().append(entry, to: folder.appending(path: "x.md"))
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }
}

struct APIKeyStoreTests {
    @Test func savesReplacesAndDeletes() throws {
        let store = KeychainAPIKeyStore(service: "io.github.sparshalc.sudhar.tests.\(UUID().uuidString)")
        defer { try? store.deleteKey(for: "test") }

        #expect(!store.hasKey(for: "test"))
        #expect(try store.key(for: "test") == nil)
        try store.save("  first\n", for: "test")
        #expect(store.hasKey(for: "test"))
        #expect(try store.key(for: "test") == "first")
        try store.save("second", for: "test")
        #expect(try store.key(for: "test") == "second")
        try store.deleteKey(for: "test")
        #expect(!store.hasKey(for: "test"))
        try store.deleteKey(for: "test")
    }

    @Test(arguments: ["", "  ", "two words", "line\nbreak", "kéy"])
    func rejectsMalformedKeys(key: String) {
        #expect(throws: APIKeyError.malformed) { try KeychainAPIKeyStore.validated(key) }
    }
}
