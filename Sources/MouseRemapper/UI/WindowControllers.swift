import AppKit
import SwiftUI

/// Hosts the SwiftUI Settings view in a regular AppKit window.
/// Settings windows need a regular activation policy to become key; we drop
/// back to accessory (menu-bar only) when the last window closes.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow

    init(state: AppState) {
        let hosting = NSHostingView(rootView: SettingsView().environmentObject(state))
        hosting.frame = NSRect(x: 0, y: 0, width: 900, height: 640)

        window = NSWindow(contentRect: hosting.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = "Mouse Remapper — Settings"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 760, height: 520)
        window.setFrameAutosaveName("MouseRemapperSettings")
        super.init()
        window.delegate = self
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        window.center()
    }

    func windowWillClose(_ notification: Notification) {
        if NSApp.windows.filter({ $0.isVisible && $0 !== window }).isEmpty {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

/// First-run permission onboarding window.
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private let window: NSWindow

    init(state: AppState) {
        let hosting = NSHostingView(rootView: OnboardingView(permissions: state.permissions).environmentObject(state))
        hosting.frame = NSRect(x: 0, y: 0, width: 560, height: 560)

        window = NSWindow(contentRect: hosting.frame, styleMask: [.titled, .closable],
                          backing: .buffered, defer: false)
        window.title = "Mouse Remapper — Permissions"
        window.contentView = hosting
        window.isReleasedWhenClosed = false
        super.init()
        window.delegate = self
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        window.center()
    }

    func close() { window.close() }

    func windowWillClose(_ notification: Notification) {
        if NSApp.windows.filter({ $0.isVisible && $0 !== window }).isEmpty {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
