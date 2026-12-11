import Foundation

// MARK: - Buttons

/// Stable string identifiers for physical mouse buttons.
/// - "cg:<n>"      — CGEvent buttonNumber (0 = left, 1 = right, 2 = middle, 3+ = extra)
/// - "hid:<page>:<usage>" — raw HID usage (vendor buttons macOS may ignore)
enum ButtonIDs {
    static func cg(_ n: Int) -> String { "cg:\(n)" }
    static func hid(usagePage: Int, usage: Int) -> String { "hid:\(usagePage):\(usage)" }

    static func label(for id: String) -> String {
        let parts = id.split(separator: ":").map(String.init)
        if parts.count == 2, parts[0] == "cg", let n = Int(parts[1]) {
            switch n {
            case 0: return "Left button"
            case 1: return "Right button"
            case 2: return "Middle button"
            default: return "Extra button \(n - 1) (Button \(n + 1))"
            }
        }
        if parts.count == 3, parts[0] == "hid", let page = Int(parts[1]), let usage = Int(parts[2]) {
            if page == 0x09 {
                return "HID button \(usage)"
            }
            return String(format: "HID 0x%02X usage 0x%02X", page, usage)
        }
        return id
    }
}

struct DetectedButton: Identifiable, Equatable {
    var id: String { buttonID }
    var buttonID: String
    var label: String
}

// MARK: - Keyboard shortcuts

enum ModifierKey: String, Codable, CaseIterable, Identifiable {
    case control, option, shift, command
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .control: return "⌃"
        case .option: return "⌥"
        case .shift: return "⇧"
        case .command: return "⌘"
        }
    }
    var displayName: String {
        switch self {
        case .control: return "Control"
        case .option: return "Option"
        case .shift: return "Shift"
        case .command: return "Command"
        }
    }
}

struct KeyShortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: [ModifierKey] = []
}

// MARK: - Actions

enum ActionKind: String, Codable, CaseIterable, Identifiable {
    case none = "none"
    case switchSpaceLeft = "switchSpaceLeft"
    case switchSpaceRight = "switchSpaceRight"
    case missionControl = "missionControl"
    case appExpose = "appExpose"
    case showDesktop = "showDesktop"
    case nextWindowSameApp = "nextWindowSameApp"
    case appSwitcher = "appSwitcher"
    case customShortcut = "customShortcut"
    case launchApp = "launchApp"
    case openURL = "openURL"
    case runShellScript = "runShellScript"
    case runAppleScript = "runAppleScript"
    case mediaKey = "mediaKey"
    case leftClick = "leftClick"
    case rightClick = "rightClick"
    case middleClick = "middleClick"
    case scrollUp = "scrollUp"
    case scrollDown = "scrollDown"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "No action"
        case .switchSpaceLeft: return "Switch Space Left"
        case .switchSpaceRight: return "Switch Space Right"
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .showDesktop: return "Show Desktop"
        case .nextWindowSameApp: return "Next Window (Same App)"
        case .appSwitcher: return "App Switcher"
        case .customShortcut: return "Custom Keyboard Shortcut"
        case .launchApp: return "Launch App"
        case .openURL: return "Open URL"
        case .runShellScript: return "Run Shell Script"
        case .runAppleScript: return "Run AppleScript"
        case .mediaKey: return "Media Key"
        case .leftClick: return "Left Click"
        case .rightClick: return "Right Click"
        case .middleClick: return "Middle Click"
        case .scrollUp: return "Scroll Up"
        case .scrollDown: return "Scroll Down"
        }
    }

    /// Placeholder hint for the free-text parameter field, if any.
    var parameterPlaceholder: String? {
        switch self {
        case .launchApp: return "Bundle ID (com.apple.Safari) or app path (/Applications/Arc.app)"
        case .openURL: return "https://example.com"
        case .runShellScript: return "Shell command, e.g. killall Dock"
        case .runAppleScript: return "tell application \"Finder\" to open home"
        default: return nil
        }
    }
}

enum MediaKeyKind: String, Codable, CaseIterable, Identifiable {
    case playPause = "playPause"
    case nextTrack = "nextTrack"
    case previousTrack = "previousTrack"
    case volumeUp = "volumeUp"
    case volumeDown = "volumeDown"
    case mute = "mute"
    case brightnessUp = "brightnessUp"
    case brightnessDown = "brightnessDown"

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .volumeUp: return "Volume Up"
        case .volumeDown: return "Volume Down"
        case .mute: return "Mute"
        case .brightnessUp: return "Brightness Up"
        case .brightnessDown: return "Brightness Down"
        }
    }
}

struct MouseAction: Codable, Equatable {
    var kind: ActionKind
    /// Used by .customShortcut, and stored on presets for transparency/editing.
    var shortcut: KeyShortcut? = nil
    /// Free-text parameter: app bundle/path, URL, shell script, or AppleScript source.
    var parameter: String = ""
    var mediaKey: MediaKeyKind? = nil

    init(kind: ActionKind, shortcut: KeyShortcut? = nil, parameter: String = "", mediaKey: MediaKeyKind? = nil) {
        self.kind = kind
        self.shortcut = shortcut
        self.parameter = parameter
        self.mediaKey = mediaKey
    }

    var displayName: String {
        switch kind {
        case .customShortcut:
            if let shortcut { return "Shortcut: \(shortcut.displayString)" }
            return kind.displayName
        case .mediaKey:
            return mediaKey?.displayName ?? kind.displayName
        case .launchApp, .openURL, .runShellScript, .runAppleScript:
            return parameter.isEmpty ? kind.displayName : "\(kind.displayName): \(parameter)"
        default:
            return kind.displayName
        }
    }

    // Presets. Virtual-key codes: 123 = Left, 124 = Right, 126 = Up, 127 = Down,
    // 48 = Tab, 50 = ` (grave), 107 = F11.
    static var none: MouseAction { MouseAction(kind: .none) }
    static var switchSpaceLeft: MouseAction {
        MouseAction(kind: .switchSpaceLeft, shortcut: KeyShortcut(keyCode: 123, modifiers: [.control]))
    }
    static var switchSpaceRight: MouseAction {
        MouseAction(kind: .switchSpaceRight, shortcut: KeyShortcut(keyCode: 124, modifiers: [.control]))
    }
    static var missionControl: MouseAction {
        MouseAction(kind: .missionControl, shortcut: KeyShortcut(keyCode: 126, modifiers: [.control]))
    }
    static var appExpose: MouseAction {
        MouseAction(kind: .appExpose, shortcut: KeyShortcut(keyCode: 125, modifiers: [.control]))
    }
    static var showDesktop: MouseAction {
        MouseAction(kind: .showDesktop, shortcut: KeyShortcut(keyCode: 107, modifiers: []))
    }
    static var nextWindowSameApp: MouseAction {
        MouseAction(kind: .nextWindowSameApp, shortcut: KeyShortcut(keyCode: 50, modifiers: [.command]))
    }
    static var appSwitcher: MouseAction {
        MouseAction(kind: .appSwitcher, shortcut: KeyShortcut(keyCode: 48, modifiers: [.command]))
    }
    static var customShortcut: MouseAction { MouseAction(kind: .customShortcut) }
    static var leftClick: MouseAction { MouseAction(kind: .leftClick) }
    static var rightClick: MouseAction { MouseAction(kind: .rightClick) }
    static var middleClick: MouseAction { MouseAction(kind: .middleClick) }
    static var scrollUp: MouseAction { MouseAction(kind: .scrollUp) }
    static var scrollDown: MouseAction { MouseAction(kind: .scrollDown) }

    /// A sensible default action for a newly learned/added mapping.
    static func preset(for kind: ActionKind) -> MouseAction {
        switch kind {
        case .switchSpaceLeft: return .switchSpaceLeft
        case .switchSpaceRight: return .switchSpaceRight
        case .missionControl: return .missionControl
        case .appExpose: return .appExpose
        case .showDesktop: return .showDesktop
        case .nextWindowSameApp: return .nextWindowSameApp
        case .appSwitcher: return .appSwitcher
        case .leftClick: return .leftClick
        case .rightClick: return .rightClick
        case .middleClick: return .middleClick
        case .scrollUp: return .scrollUp
        case .scrollDown: return .scrollDown
        case .mediaKey: return MouseAction(kind: .mediaKey, mediaKey: .playPause)
        case .none: return .none
        case .customShortcut, .launchApp, .openURL, .runShellScript, .runAppleScript:
            return MouseAction(kind: kind)
        }
    }
}

// MARK: - Mappings & profiles

struct ButtonMapping: Codable, Identifiable, Equatable {
    var id = UUID()
    var buttonID: String = ""
    var buttonLabel: String = ""
    var action: MouseAction? = nil
    var enabled: Bool = true

    var displayLabel: String {
        if !buttonID.isEmpty { return ButtonIDs.label(for: buttonID) }
        return buttonLabel.isEmpty ? "Not learned yet" : buttonLabel
    }
}

enum GestureDirection: String, Codable, CaseIterable, Identifiable {
    case left, right, up, down
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .left: return "Swipe Left"
        case .right: return "Swipe Right"
        case .up: return "Swipe Up"
        case .down: return "Swipe Down"
        }
    }
    var systemImage: String {
        switch self {
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        }
    }
}

struct GestureMapping: Codable, Identifiable, Equatable {
    var id = UUID()
    var holdButtonID: String = ""
    var holdButtonLabel: String = ""
    var direction: GestureDirection = .right
    var action: MouseAction? = nil
    /// Distance in points the cursor must travel (from the hold point) to trigger.
    var threshold: Double = 60
    var enabled: Bool = true

    var displayHoldLabel: String {
        if !holdButtonID.isEmpty { return ButtonIDs.label(for: holdButtonID) }
        return holdButtonLabel.isEmpty ? "Not learned yet" : holdButtonLabel
    }
}

struct AppProfile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// nil = the global default profile. Otherwise the frontmost app's bundle ID.
    var bundleID: String? = nil
    var isDefault: Bool = false
    var mappings: [ButtonMapping] = []
    var gestures: [GestureMapping] = []

    var isGlobal: Bool { bundleID == nil }

    init(name: String, bundleID: String? = nil, isDefault: Bool = false,
         mappings: [ButtonMapping] = [], gestures: [GestureMapping] = []) {
        self.name = name
        self.bundleID = bundleID
        self.isDefault = isDefault
        self.mappings = mappings
        self.gestures = gestures
    }
}

struct AppConfig: Codable, Equatable {
    var version: Int = 1
    var enabled: Bool = true
    var launchAtLogin: Bool = false
    var profiles: [AppProfile]

    static func seeded() -> AppConfig {
        // Starter mappings for a typical extra-button mouse (buttons report as CG 3, 4, 5…).
        // Edit or delete them in Settings — use Learn mode to match your actual mouse.
        let defaults = AppProfile(
            name: "Global (Default)",
            bundleID: nil,
            isDefault: true,
            mappings: [
                ButtonMapping(buttonID: ButtonIDs.cg(3), buttonLabel: ButtonIDs.label(for: ButtonIDs.cg(3)),
                              action: .switchSpaceLeft, enabled: true),
                ButtonMapping(buttonID: ButtonIDs.cg(4), buttonLabel: ButtonIDs.label(for: ButtonIDs.cg(4)),
                              action: .switchSpaceRight, enabled: true),
                ButtonMapping(buttonID: ButtonIDs.cg(5), buttonLabel: ButtonIDs.label(for: ButtonIDs.cg(5)),
                              action: .missionControl, enabled: true)
            ]
        )
        return AppConfig(version: 1, enabled: true, launchAtLogin: false, profiles: [defaults])
    }

    var defaultProfile: AppProfile {
        profiles.first(where: { $0.isDefault })
            ?? profiles.first(where: { $0.isGlobal })
            ?? profiles.first
            ?? AppProfile(name: "Global (Default)", bundleID: nil, isDefault: true)
    }

    /// Resolves the profile that applies to the given frontmost bundle ID.
    func profile(for bundleID: String?) -> AppProfile {
        if let bundleID, let match = profiles.first(where: { $0.bundleID == bundleID }) {
            return match
        }
        return defaultProfile
    }
}
