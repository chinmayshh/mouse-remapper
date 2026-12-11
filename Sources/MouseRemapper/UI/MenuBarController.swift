import AppKit
import Foundation

/// NSStatusItem menu-bar controller: enable toggle, learn shortcut, settings, quit.
final class MenuBarController: NSObject, NSMenuDelegate {
    private let state: AppState
    private let onOpenSettings: () -> Void
    private let onOpenOnboarding: () -> Void
    private var statusItem: NSStatusItem?

    init(state: AppState, onOpenSettings: @escaping () -> Void, onOpenOnboarding: @escaping () -> Void) {
        self.state = state
        self.onOpenSettings = onOpenSettings
        self.onOpenOnboarding = onOpenOnboarding
        super.init()
        installStatusItem()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let imageName = if #available(macOS 14, *) { "computermouse" } else { "mouse" }
        let image = NSImage(systemSymbolName: imageName, accessibilityDescription: "Mouse Remapper")
            ?? NSImage(systemSymbolName: "circle", accessibilityDescription: "Mouse Remapper")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = "Mouse Remapper"

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    // MARK: - Menu (rebuilt every open so state is always fresh)

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()

        let enabledItem = NSMenuItem(title: "Enabled", action: #selector(toggleEnabled), keyEquivalent: "")
        enabledItem.target = self
        enabledItem.state = state.config.enabled ? .on : .off
        menu.addItem(enabledItem)

        let front = state.frontmostAppName ?? state.frontmostBundleID ?? "—"
        let frontItem = NSMenuItem(title: "Frontmost app: \(front)", action: nil, keyEquivalent: "")
        menu.addItem(frontItem)

        let profileName = state.activeProfile().name
        let profileItem = NSMenuItem(title: "Profile: \(profileName)", action: nil, keyEquivalent: "")
        menu.addItem(profileItem)

        menu.addItem(.separator())

        if !state.permissions.allGranted {
            let warn = NSMenuItem(title: "Permissions needed…", action: #selector(openOnboarding), keyEquivalent: "")
            warn.target = self
            menu.addItem(warn)
        }

        let learn = NSMenuItem(title: "Learn a Button…", action: #selector(learnButton), keyEquivalent: "")
        learn.target = self
        menu.addItem(learn)

        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = state.launchAtLogin ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Mouse Remapper", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func toggleEnabled() {
        state.setEnabled(!state.config.enabled)
    }

    @objc private func toggleLaunchAtLogin() {
        state.setLaunchAtLogin(!state.launchAtLogin)
    }

    @objc private func openSettings() { onOpenSettings() }
    @objc private func openOnboarding() { onOpenOnboarding() }

    @objc private func learnButton() {
        state.beginLearn(.newMapping(profileID: state.activeProfileID()))
        onOpenSettings()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
