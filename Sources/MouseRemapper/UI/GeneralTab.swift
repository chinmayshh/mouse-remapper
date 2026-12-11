import SwiftUI

struct GeneralTab: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        Form {
            Section("Mouse Remapper") {
                Toggle("Enabled", isOn: Binding(
                    get: { state.config.enabled },
                    set: { state.setEnabled($0) }
                ))
                Toggle("Launch at login", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
                if !state.launchAtLoginMessage.isEmpty {
                    Text(state.launchAtLoginMessage)
                        .font(.caption).foregroundStyle(.red)
                }
                Text("Launch at login requires running from the app bundle (e.g. /Applications).")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Permissions") {
                PermissionSection(permissions: state.permissions)
                HStack {
                    Button("Refresh Permissions") { state.permissions.refresh() }
                    Button("Quit & Relaunch") { state.relaunchApp() }
                        .help("macOS applies some grants only to newly launched processes")
                }
                .controlSize(.small)
            }

            Section("Mission Control shortcuts") {
                Text("Space switching and Mission Control actions post Ctrl+← / → / ↑ / ↓, the shortcuts macOS defines in System Settings → Keyboard → Keyboard Shortcuts → Mission Control. If “Switch to Desktop 1–4” or “Mission Control” are unchecked there, those actions won't do anything — enable them and they will just work.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Section("Configuration file") {
                Text(state.store.configFileURL.path)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                Text("Saved automatically. Edit the file while the app is running and changes are hot-reloaded within a moment.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Open Config Folder") { state.openConfigFolder() }
                    Button("Import…") { state.importConfig() }
                    Button("Export…") { state.exportConfig() }
                }
            }
        }
        .formStyle(.grouped)
        .padding(8)
    }
}

private struct PermissionSection: View {
    @ObservedObject var permissions: PermissionsManager

    var body: some View {
        VStack(spacing: 10) {
            PermissionRow(
                title: "Accessibility",
                subtitle: "Lets Mouse Remapper intercept mouse buttons (event tap) and post keyboard shortcuts like Ctrl+←.",
                granted: permissions.accessibilityGranted,
                onRequest: { permissions.requestAccessibility() },
                onOpenSettings: { permissions.openSettings(for: .accessibility) }
            )
            PermissionRow(
                title: "Input Monitoring",
                subtitle: "Lets Mouse Remapper see raw mouse-button presses from your BLE mouse.",
                granted: permissions.inputMonitoringGranted,
                onRequest: { permissions.requestInputMonitoring() },
                onOpenSettings: { permissions.openSettings(for: .inputMonitoring) }
            )
        }
        .onAppear { permissions.refresh() }
    }
}
