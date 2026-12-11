import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var permissions: PermissionsManager

    init(permissions: PermissionsManager) {
        _permissions = ObservedObject(wrappedValue: permissions)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: "computermouse")
                        .font(.system(size: 34))
                    Text("Welcome to Mouse Remapper")
                        .font(.title).bold()
                }
                Text("Mouse Remapper turns your mouse's extra buttons into actions — switch Spaces, open Mission Control, launch apps, and more, with different mappings per app.")
                    .foregroundStyle(.secondary)
            }

            Text("macOS keeps input interception behind two permissions. Grant both so button presses can be seen — and, once a button is mapped, swallowed instead of double-firing.")
                .font(.callout)

            PermissionRow(
                title: "Accessibility",
                subtitle: "Intercept buttons and post shortcuts (Ctrl+← etc.) on your behalf.",
                granted: permissions.accessibilityGranted,
                onRequest: { permissions.requestAccessibility() },
                onOpenSettings: { permissions.openSettings(for: .accessibility) }
            )
            PermissionRow(
                title: "Input Monitoring",
                subtitle: "See raw presses from your BLE mouse, including buttons macOS would otherwise ignore.",
                granted: permissions.inputMonitoringGranted,
                onRequest: { permissions.requestInputMonitoring() },
                onOpenSettings: { permissions.openSettings(for: .inputMonitoring) }
            )

            if permissions.allGranted {
                Label("Permissions granted — you can close this and press buttons to learn them in Settings.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("One more thing:").font(.headline)
                Text("For Space switching to work, make sure “Switch to Desktop 1–4” is enabled in System Settings → Keyboard → Keyboard Shortcuts → Mission Control. Mouse Remapper posts the same Ctrl+←/→ strokes macOS uses natively.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            HStack {
                Button("Refresh") {
                    permissions.refresh()
                }
                Spacer()
                Button("Done") {
                    NSApp.windows.first(where: { $0.title.contains("Permissions") })?.close()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!permissions.allGranted)
            }

            if !permissions.allGranted {
                VStack(alignment: .leading, spacing: 6) {
                    Text("You can close this window and grant permissions later from Settings → General, but button remapping won't work until you do.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Already toggled them on in System Settings but still stuck here? macOS applies some grants only to newly launched processes. Remove any old “Mouse Remapper” entries in those panes (select it, click −), grant again from the buttons above, then:")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Quit & Relaunch Mouse Remapper") { state.relaunchApp() }
                }
            }
        }
        .padding(24)
        .frame(width: 560)
        .onAppear { permissions.refresh() }
        .onReceive(Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()) { _ in
            permissions.refresh()
        }
    }
}
