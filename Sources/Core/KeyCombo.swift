import AppKit
import CoreGraphics

/// Uma combinação de tecla + modificadores, persistível e exibível.
struct KeyCombo: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt   // NSEvent.ModifierFlags.rawValue (subconjunto device-independent)

    static let defaultSwitcher = KeyCombo(keyCode: 48, modifiers: NSEvent.ModifierFlags.option.rawValue)          // ⌥Tab
    static let defaultClipboard = KeyCombo(keyCode: 9, modifiers: NSEvent.ModifierFlags([.command, .shift]).rawValue)  // ⌘⇧V
    static let defaultVoiceFlow = KeyCombo(keyCode: 49, modifiers: NSEvent.ModifierFlags.option.rawValue)         // ⌥Space (segurar)

    var modifierFlags: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiers).intersection([.command, .option, .control, .shift])
    }

    /// Modificadores no formato usado pelos event taps.
    var cgFlags: CGEventFlags {
        var flags = CGEventFlags()
        let m = modifierFlags
        if m.contains(.control) { flags.insert(.maskControl) }
        if m.contains(.option)  { flags.insert(.maskAlternate) }
        if m.contains(.shift)   { flags.insert(.maskShift) }
        if m.contains(.command) { flags.insert(.maskCommand) }
        return flags
    }

    var hasModifier: Bool { !modifierFlags.isEmpty }

    /// Ex.: "⌥⇥", "⌘⇧V".
    var displayString: String {
        var s = ""
        let m = modifierFlags
        if m.contains(.control) { s += "⌃" }
        if m.contains(.option)  { s += "⌥" }
        if m.contains(.shift)   { s += "⇧" }
        if m.contains(.command) { s += "⌘" }
        s += KeyCombo.keyName(for: keyCode)
        return s
    }

    static func keyName(for keyCode: UInt16) -> String {
        if let named = specialKeys[keyCode] { return named }
        return characterKeys[keyCode] ?? "Key \(keyCode)"
    }

    private static let specialKeys: [UInt16: String] = [
        48: "⇥", 36: "↩", 76: "⌤", 49: "Space", 51: "⌫", 117: "⌦", 53: "⎋",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    private static let characterKeys: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N",
        46: "M", 47: ".", 50: "`",
    ]
}
