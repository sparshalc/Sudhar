import Foundation

public struct HistoryEntry: Sendable {
    public var date: Date
    public var style: WritingStyle
    public var original: String
    public var rephrased: String

    public init(date: Date = .now, style: WritingStyle, original: String, rephrased: String) {
        self.date = date
        self.style = style
        self.original = original
        self.rephrased = rephrased
    }

    /// Text is quoted line by line, so headings inside it cannot be mistaken for new entries.
    var markdown: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return """
        ## \(formatter.string(from: date)) · \(style.title)

        **Original**

        \(Self.quoted(original))

        **Rephrased**

        \(Self.quoted(rephrased))


        """
    }

    private static func quoted(_ text: String) -> String {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { $0.isEmpty ? ">" : "> \($0)" }
            .joined(separator: "\n")
    }
}

public enum HistoryError: LocalizedError {
    case folderMissing(String)
    case notWritable(String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .folderMissing(let folder):
            "The folder “\(folder)” does not exist."
        case .notWritable(let file, let reason):
            "Could not write to “\(file)”: \(reason)."
        }
    }
}

/// Adds entries to the end of a Markdown file. An actor, so that writes never overlap.
public actor HistoryStore {
    public static let defaultURL = URL.applicationSupportDirectory
        .appending(path: "Sudhar", directoryHint: .isDirectory)
        .appending(path: "Sudhar History.md")

    public init() {}

    public func append(_ entry: HistoryEntry, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        if url == Self.defaultURL {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } else if !FileManager.default.fileExists(atPath: folder.path) {
            // Do not recreate a folder the user chose: it may be on a disk that is not connected.
            throw HistoryError.folderMissing(folder.path)
        }

        // O_APPEND never overwrites existing content. New files are readable only by the user.
        let descriptor = open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw HistoryError.notWritable(url.lastPathComponent, reason: String(cString: strerror(errno)))
        }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try file.write(contentsOf: Data(entry.markdown.utf8))
            try file.close()
        } catch {
            throw HistoryError.notWritable(url.lastPathComponent, reason: error.localizedDescription)
        }
    }
}
