import CoreGraphics
import Foundation

/// CGEventTap on a dedicated run-loop thread. Intercepts otherMouseDown/Up (buttons 2+)
/// and mouse-moved (for swipe gestures), swallowing events the coordinator maps to actions.
/// Re-enables itself if macOS disables it (tapDisabledByTimeout / tapDisabledByUserInput).
final class EventTapController {
    private let coordinator: InputCoordinator
    private let lock = NSLock()
    private var tap: CFMachPort?
    private var tapRunLoop: CFRunLoop?
    private var thread: Thread?
    private var _isRunning = false

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }; return _isRunning
    }

    init(coordinator: InputCoordinator) {
        self.coordinator = coordinator
    }

    deinit { stop() }

    func start() {
        lock.lock()
        guard !_isRunning else { lock.unlock(); return }
        _isRunning = true
        lock.unlock()

        let t = Thread { [weak self] in self?.runTapLoop() }
        t.name = "com.mouseremapper.eventtap"
        thread = t
        t.start()
    }

    func stop() {
        lock.lock()
        let runLoop = tapRunLoop
        let currentTap = tap
        _isRunning = false
        lock.unlock()
        if let currentTap { CGEvent.tapEnable(tap: currentTap, enable: false) }
        if let runLoop { CFRunLoopStop(runLoop) }
    }

    private func runTapLoop() {
        var mask: CGEventMask = 0
        let eventTypes: [CGEventType] = [.otherMouseDown, .otherMouseUp, .mouseMoved,
                                         .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        for type in eventTypes {
            mask |= CGEventMask(1) << CGEventMask(type.rawValue)
        }

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: EventTapController.eventCallback,
            userInfo: refcon
        ) else {
            lock.lock(); _isRunning = false; lock.unlock()
            logError("EventTap: CGEventTapCreate failed — Accessibility/Input Monitoring permission missing?")
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, created, 0)
        lock.lock()
        tap = created
        tapRunLoop = CFRunLoopGetCurrent()
        lock.unlock()

        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .defaultMode)
        CGEvent.tapEnable(tap: created, enable: true)
        logInfo("EventTap: running")
        CFRunLoopRun()

        lock.lock()
        // Only clear state if it still belongs to this loop (a restart may have replaced it).
        if tap === created {
            _isRunning = false; tap = nil; tapRunLoop = nil
        }
        lock.unlock()
    }

    private func reenableTap() {
        lock.lock(); let current = tap; lock.unlock()
        if let current {
            CGEvent.tapEnable(tap: current, enable: true)
            logInfo("EventTap: re-enabled after being disabled by macOS")
        }
    }

    // MARK: - Callback (static C function; context points at EventTapController)

    private static let eventCallback: CGEventTapCallBack = { _, type, event, refcon in
        guard let refcon else { return Unmanaged.passUnretained(event) }
        let controller = Unmanaged<EventTapController>.fromOpaque(refcon).takeUnretainedValue()

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            controller.reenableTap()
            return Unmanaged.passUnretained(event)

        case .otherMouseDown:
            if event.getIntegerValueField(.eventSourceUserData) == SynthMarker.value {
                return Unmanaged.passUnretained(event) // our own synthesized click
            }
            let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
            let swallow = controller.coordinator.handleButtonDown(
                buttonID: ButtonIDs.cg(button), location: event.location)
            return swallow ? nil : Unmanaged.passUnretained(event)

        case .otherMouseUp:
            if event.getIntegerValueField(.eventSourceUserData) == SynthMarker.value {
                return Unmanaged.passUnretained(event)
            }
            let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
            let swallow = controller.coordinator.handleButtonUp(buttonID: ButtonIDs.cg(button))
            return swallow ? nil : Unmanaged.passUnretained(event)

        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            controller.coordinator.handleMouseMoved(location: event.location)
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }
}
