import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Accessibility (event tap + posting events) and Input Monitoring (seeing mouse buttons).
final class PermissionsManager: ObservableObject {
    @Published private(set) var accessibilityGranted = false
    @Published private(set) var inputMonitoringGranted = false
    @Published private(set) var postEventGranted = false

    var allGranted: Bool { accessibilityGranted && inputMonitoringGranted }

    init() { refresh() }

    func refresh() {
        accessibilityGranted = AXIsProcessTrusted()
        inputMonitoringGranted = CGPreflightListenEventAccess()
        postEventGranted = CGPreflightPostEventAccess()
    }

    /// Presents the system Accessibility prompt (adds the app to the list), then opens
    /// the Accessibility pane so the user can toggle it on. The prompt alone is a no-op
    /// when the app is already listed, so opening Settings is what actually helps.
    func requestAccessibility() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): NSNumber(value: true)]
        _ = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.openSettings(for: .accessibility)
            self?.refresh()
        }
    }

    /// Requests Input Monitoring access (adds the app to the list), then opens the
    /// Input Monitoring pane — the system prompt does not appear when the app is
    /// already listed, so going straight to the toggle is the reliable path.
    func requestInputMonitoring() {
        _ = CGRequestListenEventAccess()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.openSettings(for: .inputMonitoring)
            self?.refresh()
        }
    }

    func requestPostEventAccess() {
        _ = CGRequestPostEventAccess()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.openSettings(for: .postEvents)
            self?.refresh()
        }
    }

    func openSettings(for kind: Kind) {
        let pane: String
        switch kind {
        case .accessibility: pane = "Privacy_Accessibility"
        case .inputMonitoring: pane = "Privacy_ListenEvent"
        case .postEvents: pane = "Privacy_ListenEvent"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    enum Kind { case accessibility, inputMonitoring, postEvents }
}
