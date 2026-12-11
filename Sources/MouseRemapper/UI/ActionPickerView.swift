import AppKit
import SwiftUI

/// Action dropdown + the conditional parameter editor for the selected kind.
struct ActionPickerView: View {
    @Binding var action: MouseAction

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Action", selection: kindBinding) {
                ForEach(ActionKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()

            switch action.kind {
            case .customShortcut:
                ShortcutRecorderView(shortcut: $action.shortcut)

            case .launchApp, .openURL, .runShellScript, .runAppleScript:
                TextField(action.kind.parameterPlaceholder ?? "", text: $action.parameter)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))

            case .mediaKey:
                Picker("Media key", selection: mediaBinding) {
                    ForEach(MediaKeyKind.allCases) { media in
                        Text(media.displayName).tag(media)
                    }
                }
                .pickerStyle(.menu)

            default:
                EmptyView()
            }
        }
    }

    private var kindBinding: Binding<ActionKind> {
        Binding(
            get: { action.kind },
            set: { newKind in
                // Keep any existing shortcut/parameter, fill in preset shortcut if present.
                let preset = MouseAction.preset(for: newKind)
                action.kind = newKind
                if action.shortcut == nil { action.shortcut = preset.shortcut }
                if newKind == .mediaKey && action.mediaKey == nil { action.mediaKey = preset.mediaKey }
            }
        )
    }

    private var mediaBinding: Binding<MediaKeyKind> {
        Binding(
            get: { action.mediaKey ?? .playPause },
            set: { action.mediaKey = $0 }
        )
    }
}

/// Click, then press the key combination. Captures via a local event monitor
/// (works while the Settings window is key — which is the only place it's used).
struct ShortcutRecorderView: View {
    @Binding var shortcut: KeyShortcut?
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 8) {
            Button(recording ? "Press a shortcut… (Esc to cancel)" : (shortcut?.displayString ?? "Record Shortcut")) {
                recording ? stopRecording() : startRecording()
            }
            if shortcut != nil && !recording {
                Button("Clear") { shortcut = nil }
                    .buttonStyle(.borderless)
            }
        }
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        stopRecording()
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape
                stopRecording()
                return nil
            }
            var modifiers: [ModifierKey] = []
            if event.modifierFlags.contains(.control) { modifiers.append(.control) }
            if event.modifierFlags.contains(.option) { modifiers.append(.option) }
            if event.modifierFlags.contains(.shift) { modifiers.append(.shift) }
            if event.modifierFlags.contains(.command) { modifiers.append(.command) }
            shortcut = KeyShortcut(keyCode: event.keyCode, modifiers: modifiers)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

/// Shared permission row (onboarding + General tab).
struct PermissionRow: View {
    var title: String
    var subtitle: String
    var granted: Bool
    var onRequest: () -> Void
    var onOpenSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(granted ? Color.green : Color.orange)
                .font(.title2)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
                if !granted {
                    HStack {
                        Button("Grant Permission…", action: onRequest)
                        Button("Open System Settings", action: onOpenSettings)
                    }
                    .controlSize(.small)
                    .padding(.top, 2)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(10)
    }
}

/// "Press a mouse button now…" banner shown during learn mode.
struct LearnBanner: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("Learn mode: press the mouse button you want to assign now…")
                .font(.callout)
            Spacer()
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.15))
        .cornerRadius(8)
    }
}
