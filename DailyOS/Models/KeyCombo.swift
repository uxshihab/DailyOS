import Foundation

/// A global keyboard shortcut: a virtual key code plus Carbon modifier flags, as
/// `RegisterEventHotKey` expects them, and a label for the key to display.
struct KeyCombo: Equatable, Codable {
    var keyCode: UInt32
    var modifiers: UInt32
    var key: String

    // Carbon modifier masks (cmdKey, shiftKey, optionKey, controlKey in HIToolbox).
    static let command: UInt32 = 1 << 8
    static let shift: UInt32 = 1 << 9
    static let option: UInt32 = 1 << 11
    static let control: UInt32 = 1 << 12

    /// ⌃⌥D: free in macOS by default (unlike ⌥⌘D, which toggles the Dock).
    static let standard = KeyCombo(keyCode: 2, modifiers: control | option, key: "D")

    /// A global shortcut needs ⌘, ⌃ or ⌥; Shift alone would steal ordinary typing.
    var isValid: Bool {
        modifiers & (Self.command | Self.control | Self.option) != 0 && !key.isEmpty
    }

    /// Mac-style label in the standard modifier order, e.g. "⌃⌥D".
    var displayString: String {
        var text = ""
        if modifiers & Self.control != 0 { text += "⌃" }
        if modifiers & Self.option != 0 { text += "⌥" }
        if modifiers & Self.shift != 0 { text += "⇧" }
        if modifiers & Self.command != 0 { text += "⌘" }
        return text + key
    }

    /// JSON form for `UserDefaults`.
    var storageValue: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    init?(storageValue: String) {
        guard !storageValue.isEmpty, let data = storageValue.data(using: .utf8),
              let combo = try? JSONDecoder().decode(KeyCombo.self, from: data) else { return nil }
        self = combo
    }

    /// Display names for keys whose character isn't a useful label.
    static func keyName(forKeyCode code: UInt16) -> String? {
        switch code {
        case 49: "Space"
        case 36: "↩"
        case 48: "⇥"
        case 51: "⌫"
        case 117: "⌦"
        case 53: "⎋"
        case 123: "←"
        case 124: "→"
        case 125: "↓"
        case 126: "↑"
        case 115: "↖"
        case 119: "↘"
        case 116: "⇞"
        case 121: "⇟"
        case 122: "F1"
        case 120: "F2"
        case 99: "F3"
        case 118: "F4"
        case 96: "F5"
        case 97: "F6"
        case 98: "F7"
        case 100: "F8"
        case 101: "F9"
        case 109: "F10"
        case 103: "F11"
        case 111: "F12"
        default: nil
        }
    }
}
