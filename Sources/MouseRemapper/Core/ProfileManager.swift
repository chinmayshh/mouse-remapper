import AppKit
import Foundation

/// Tracks the frontmost app (NSWorkspace activation notifications + a 1s poll as a safety net).
/// Thread-safe getters for the event tap thread; `onChange` fires on the main queue.
final class ProfileManager {
    private let lock = NSLock()
    private var _bundleID: String?
    private var _appName: String?
    private var observer: NSObjectProtocol?
    private var timer: Timer?

    var onChange: ((_ bundleID: String?, _ appName: String?) -> Void)?

    var currentBundleID: String? {
        lock.lock(); defer { lock.unlock() }; return _bundleID
    }
    var currentAppName: String? {
        lock.lock(); defer { lock.unlock() }; return _appName
    }

    func start() {
        refresh()
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func stop() {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        timer?.invalidate()
        timer = nil
    }

    private func refresh() {
        let app = NSWorkspace.shared.frontmostApplication
        let bundle = app?.bundleIdentifier
        let name = app?.localizedName
        lock.lock()
        let changed = (bundle != _bundleID) || (name != _appName)
        _bundleID = bundle
        _appName = name
        lock.unlock()
        if changed { onChange?(bundle, name) }
    }
}
