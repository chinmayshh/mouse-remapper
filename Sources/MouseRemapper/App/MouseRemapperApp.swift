import AppKit
import Foundation
import SwiftUI

@main
struct MouseRemapperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // The real UI is the menu-bar status item + AppKit windows (see AppDelegate).
        Settings { EmptyView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState?
    private var menuBarController: MenuBarController?
    private var settingsController: SettingsWindowController?
    private var onboardingController: OnboardingWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Diagnostics flags (handy in scripts/tests): --print-config, --validate-config <path>
        if let code = diagnosticExitCode() { exit(code) }

        NSApp.setActivationPolicy(.accessory) // menu-bar app: no Dock icon

        let state = AppState()
        appState = state

        let settings = SettingsWindowController(state: state)
        let onboarding = OnboardingWindowController(state: state)
        settingsController = settings
        onboardingController = onboarding

        menuBarController = MenuBarController(
            state: state,
            onOpenSettings: { settings.show() },
            onOpenOnboarding: { onboarding.show() }
        )

        state.start()

        let args = CommandLine.arguments
        // Always surface a window on launch: a menu-bar-only app that opens
        // invisibly looks broken. First launch → Settings (or onboarding when
        // permissions are missing); later launches just start in the menu bar.
        let launchedBeforeKey = "hasLaunchedBefore"
        let launchedBefore = UserDefaults.standard.bool(forKey: launchedBeforeKey)
        UserDefaults.standard.set(true, forKey: launchedBeforeKey)

        if args.contains("--open-settings") {
            settings.show()
        } else if args.contains("--show-onboarding") {
            onboarding.show()
        } else if !state.permissions.allGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onboarding.show() }
        } else if !launchedBefore {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { settings.show() }
        }
    }

    /// Clicking the app icon while it's already running (Finder/Dock) must
    /// surface a window instead of appearing to do nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard let state = appState else { return true }
        state.permissions.refresh()
        if state.permissions.allGranted {
            settingsController?.show()
        } else {
            onboardingController?.show()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false // menu-bar apps keep running with no visible windows
    }

    // MARK: - Diagnostics

    private func diagnosticExitCode() -> Int32? {
        let args = CommandLine.arguments
        if args.contains("--print-permissions") {
            let p = PermissionsManager()
            print("accessibility=\(p.accessibilityGranted) inputMonitoring=\(p.inputMonitoringGranted) postEvents=\(p.postEventGranted)")
            return p.allGranted ? 0 : 1
        }
        if args.contains("--print-config") {
            let store = ConfigStore()
            if let data = try? ConfigStore.encoder().encode(store.snapshot()),
               let text = String(data: data, encoding: .utf8) {
                print(text)
            }
            return 0
        }
        if let idx = args.firstIndex(of: "--validate-config"), args.indices.contains(idx + 1) {
            let path = args[idx + 1]
            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: path))
                let config = try JSONDecoder().decode(AppConfig.self, from: data)
                let p = config.defaultProfile
                print("OK: \(config.profiles.count) profile(s), default '\(p.name)' has \(p.mappings.count) mapping(s), \(p.gestures.count) gesture(s)")
                return 0
            } catch {
                FileHandle.standardError.write(Data("INVALID: \(error)\n".utf8))
                return 1
            }
        }
        return nil
    }
}
