import AppKit
import CoreGraphics
import Foundation

/// Executes a `MouseAction`: keyboard shortcuts via CGEvent, media/console keys via
/// system-defined events, clicks/presses synthesized at the cursor, app/URL launches,
/// and shell / AppleScript via subprocesses. All work happens on a serial queue.
final class ActionEngine {
    private let queue = DispatchQueue(label: "com.mouseremapper.actionengine")

    func execute(_ action: MouseAction) {
        queue.async { [weak self] in self?.perform(action) }
    }

    private func perform(_ action: MouseAction) {
        switch action.kind {
        case .none:
            break
        case .switchSpaceLeft:
            postShortcut(KeyShortcut(keyCode: 123, modifiers: [.control])) // Ctrl+←
        case .switchSpaceRight:
            postShortcut(KeyShortcut(keyCode: 124, modifiers: [.control])) // Ctrl+→
        case .missionControl:
            postShortcut(KeyShortcut(keyCode: 126, modifiers: [.control])) // Ctrl+↑
        case .appExpose:
            postShortcut(KeyShortcut(keyCode: 125, modifiers: [.control])) // Ctrl+↓
        case .showDesktop:
            // "Show Desktop" has no default shortcut on modern macOS; F11 is its
            // historical key and the one System Settings binds it to by default.
            postShortcut(KeyShortcut(keyCode: 107, modifiers: [])) // F11
        case .nextWindowSameApp:
            postShortcut(KeyShortcut(keyCode: 50, modifiers: [.command])) // Cmd+`
        case .appSwitcher:
            postShortcut(KeyShortcut(keyCode: 48, modifiers: [.command])) // Cmd+Tab (tap = previous app)
        case .customShortcut:
            if let shortcut = action.shortcut { postShortcut(shortcut) }
        case .launchApp:
            launchApp(parameter: action.parameter)
        case .openURL:
            openURLString(action.parameter)
        case .runShellScript:
            runShell(action.parameter)
        case .runAppleScript:
            runAppleScript(action.parameter)
        case .mediaKey:
            if let media = action.mediaKey { sendMediaKey(media) }
        case .leftClick:
            postMouseClick(isDown: true, button: .left)
            postMouseClick(isDown: false, button: .left)
        case .rightClick:
            postMouseClick(isDown: true, button: .right)
            postMouseClick(isDown: false, button: .right)
        case .middleClick:
            postMouseClick(isDown: true, button: .center)
            postMouseClick(isDown: false, button: .center)
        case .scrollUp:
            postScroll(delta: 3)
        case .scrollDown:
            postScroll(delta: -3)
        }
    }

    // MARK: - Keyboard

    private func postShortcut(_ shortcut: KeyShortcut) {
        postKey(keyCode: shortcut.keyCode, flags: shortcut.cgFlags, isDown: true)
        postKey(keyCode: shortcut.keyCode, flags: shortcut.cgFlags, isDown: false)
    }

    private func postKey(keyCode: UInt16, flags: CGEventFlags, isDown: Bool) {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown) else { return }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: SynthMarker.value)
        event.post(tap: .cgSessionEventTap)
    }

    // MARK: - Media / console keys (system-defined events)

    private func sendMediaKey(_ media: MediaKeyKind) {
        let nxKeyType = media.nxKeyType
        for state: Int32 in [0x0A, 0x0B] { // 0xA = key down, 0xB = key up
            let data1: Int = Int((nxKeyType << 16) | (state << 8))
            guard let event = NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: data1, data2: -1
            ) else { continue }
            event.cgEvent?.post(tap: .cgSessionEventTap)
        }
    }

    // MARK: - Mouse

    private func postMouseClick(isDown: Bool, button: CGMouseButton) {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        let cursor = CGEvent(source: nil)?.location ?? .zero
        let type: CGEventType
        switch (button, isDown) {
        case (.left, true): type = .leftMouseDown
        case (.left, false): type = .leftMouseUp
        case (.right, true): type = .rightMouseDown
        case (.right, false): type = .rightMouseUp
        case (.center, true): type = .otherMouseDown
        default: type = .otherMouseUp
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: cursor, mouseButton: button) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: SynthMarker.value)
        event.post(tap: .cgSessionEventTap)
    }

    private func postScroll(delta: Int32) {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel,
                                  wheelCount: 1, wheel1: delta, wheel2: 0, wheel3: 0) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: SynthMarker.value)
        event.post(tap: .cgSessionEventTap)
    }

    // MARK: - Launch / open

    private func launchApp(parameter: String) {
        let target = parameter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        DispatchQueue.main.async {
            // URLs passed to "Launch App" are opened as URLs, for convenience.
            if target.contains("://"), let url = URL(string: target) {
                NSWorkspace.shared.open(url)
                return
            }
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: target) {
                NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                    if let error { logError("ActionEngine: launching \(target) failed: \(error.localizedDescription)") }
                }
                return
            }
            let url = URL(fileURLWithPath: (target as NSString).expandingTildeInPath)
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                if let error { logError("ActionEngine: launching \(target) failed: \(error.localizedDescription)") }
            }
        }
    }

    private func openURLString(_ string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let urlString = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: urlString) else { return }
        DispatchQueue.main.async { NSWorkspace.shared.open(url) }
    }

    // MARK: - Shell / AppleScript

    private func runShell(_ script: String) {
        let trimmed = script.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-c", trimmed]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            logError("ActionEngine: shell script failed: \(error.localizedDescription)")
        }
    }

    private func runAppleScript(_ source: String) {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let script = NSAppleScript(source: trimmed) else { return }
        var errorDict: NSDictionary?
        script.executeAndReturnError(&errorDict)
        if let errorDict {
            logError("ActionEngine: AppleScript error: \(errorDict)")
        }
    }
}

private extension MediaKeyKind {
    /// NX_KEYTYPE_* values from <IOKit/hidsystem/ev_keymap.h>
    var nxKeyType: Int32 {
        switch self {
        case .volumeUp: return 0
        case .volumeDown: return 1
        case .brightnessUp: return 2
        case .brightnessDown: return 3
        case .mute: return 7
        case .playPause: return 16
        case .nextTrack: return 17
        case .previousTrack: return 18
        }
    }
}
