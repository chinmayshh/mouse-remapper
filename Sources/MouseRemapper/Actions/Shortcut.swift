import CoreGraphics
import Foundation

/// Virtual key codes (kVK_*): letters share the US-layout codes.
enum KeyNames {
    static let names: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        31: "O", 32: "U", 34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        24: "=", 27: "-", 33: "[", 30: "]", 39: "'", 41: ";", 42: "\\", 43: ",", 44: ".", 47: "/",
        50: "`", 49: "Space", 36: "Return", 76: "Return", 51: "Delete", 53: "Escape",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "Home", 119: "End", 116: "Page Up", 121: "Page Down", 114: "Help",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 109: "F10", 107: "F11",
        111: "F12", 118: "F4", 127: "F2", 122: "F1", 103: "F13", 105: "F14", 106: "F15",
        48: "Tab", 57: "Caps Lock"
    ]

    static func name(for keyCode: UInt16) -> String {
        names[keyCode] ?? "Key \(keyCode)"
    }
}

extension ModifierKey {
    var cgFlags: CGEventFlags {
        switch self {
        case .control: return .maskControl
        case .option: return .maskAlternate
        case .shift: return .maskShift
        case .command: return .maskCommand
        }
    }
}

extension KeyShortcut {
    var displayString: String {
        let ordered: [ModifierKey] = [.control, .option, .shift, .command]
        let mods = ordered.filter { modifiers.contains($0) }.map { $0.symbol }.joined()
        return mods + KeyNames.name(for: keyCode)
    }

    var cgFlags: CGEventFlags {
        modifiers.reduce(CGEventFlags()) { $0.union($1.cgFlags) }
    }
}

/// Value stamped into `eventSourceUserData` on every event we synthesize,
/// so our own event tap can ignore them instead of re-triggering actions.
enum SynthMarker {
    static let value: Int64 = 0x4D52_5350 // "MRSP"
}
