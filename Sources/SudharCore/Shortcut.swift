/// A global keyboard shortcut: a physical key plus modifiers.
public struct Shortcut: Codable, Equatable, Sendable {
    public struct Modifiers: OptionSet, Codable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
    }

    public var keyCode: UInt16
    public var modifiers: Modifiers
    /// The key's name on the keyboard layout it was recorded with, such as "R" or "F5".
    public var keyName: String

    public init(keyCode: UInt16, modifiers: Modifiers, keyName: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyName = keyName
    }

    /// Option + Shift + R
    public static let standard = Shortcut(keyCode: 15, modifiers: [.option, .shift], keyName: "R")

    /// In the order macOS shows modifiers in menus, for example "⌥⇧R".
    public var displayName: String {
        var result = ""
        if modifiers.contains(.control) { result += "⌃" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        return result + keyName
    }

    /// Without one of these modifiers the shortcut would capture ordinary typing.
    public var isUsable: Bool {
        isFunctionKey || !modifiers.isDisjoint(with: [.control, .option, .command])
    }

    private var isFunctionKey: Bool {
        keyName.first == "F" && Int(keyName.dropFirst()) != nil
    }
}
