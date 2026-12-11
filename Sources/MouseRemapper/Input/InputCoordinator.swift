import CoreGraphics
import Foundation

/// Single decision point shared by the CGEvent tap and the HID listener.
///
/// - Resolves the active profile (per-app or global default) for every press.
/// - Applies learn mode: capture instead of firing, and swallow the event.
/// - Applies debounce/dedupe so a press seen by BOTH the tap and HID fires once.
/// - Maintains down/up pairs: swallowed downs always swallow their ups.
/// - Drives hold-button swipe gestures from mouse-moved events.
///
/// Called from the event-tap thread and the HID thread; all state is lock-guarded.
/// Action execution is handed off (async) so the tap callback never blocks.
final class InputCoordinator {
    // Wired up by AppState.
    var configProvider: () -> AppConfig = { AppConfig.seeded() }
    var bundleIDProvider: () -> String? = { nil }
    var actionExecutor: (MouseAction) -> Void = { _ in }
    var onDetected: ((_ buttonID: String, _ label: String) -> Void)?
    var onLearned: ((_ buttonID: String, _ label: String) -> Void)?

    private let lock = NSLock()
    private var learning = false
    private var swallowedButtons: Set<String> = []
    private var lastDownTime: [String: TimeInterval] = [:]
    private var gesture: GestureState?

    private struct GestureState {
        var holdButtonID: String
        var actionsByDirection: [GestureDirection: MouseAction]
        var tapAction: MouseAction?
        var threshold: Double
        var anchor: CGPoint
        var fired: Bool = false
    }

    func setLearning(_ value: Bool) {
        lock.lock(); learning = value; lock.unlock()
    }

    var isLearning: Bool {
        lock.lock(); defer { lock.unlock() }; return learning
    }

    /// HID raw usages: forward only when learning or explicitly mapped (avoids noise).
    func shouldHandleRawButton(_ buttonID: String) -> Bool {
        if isLearning { return true }
        let config = configProvider()
        let profile = config.profile(for: bundleIDProvider())
        return profile.mappings.contains { $0.buttonID == buttonID }
            || profile.gestures.contains { $0.holdButtonID == buttonID }
    }

    // MARK: - Button down. Returns true if the original event must be swallowed.

    func handleButtonDown(buttonID: String, location: CGPoint) -> Bool {
        let label = ButtonIDs.label(for: buttonID)
        var swallow = false
        var learned: (String, String)?
        var detected: (String, String)?
        var actionToFire: MouseAction?

        lock.lock()
        if learning {
            learned = (buttonID, label)
            swallowedButtons.insert(buttonID)
            swallow = true
            lock.unlock()
            if let learned { onLearned?(learned.0, learned.1) }
            return swallow
        }

        detected = (buttonID, label)

        let now = Date().timeIntervalSinceReferenceDate
        if let last = lastDownTime[buttonID], now - last < 0.18 {
            // Duplicate press (tap + HID both saw it, or key bounce). Keep the
            // original swallow decision, but never fire twice.
            swallow = swallowedButtons.contains(buttonID)
            lock.unlock()
            if let detected { onDetected?(detected.0, detected.1) }
            return swallow
        }
        lastDownTime[buttonID] = now

        let config = configProvider()
        if config.enabled {
            let profile = config.profile(for: bundleIDProvider())

            let gestureActions = profile.gestures.filter { $0.enabled && $0.holdButtonID == buttonID }
            if !gestureActions.isEmpty {
                var byDirection: [GestureDirection: MouseAction] = [:]
                var threshold: Double = 60
                for g in gestureActions {
                    if let a = g.action, a.kind != .none { byDirection[g.direction] = a }
                    threshold = g.threshold
                }
                let tapAction = profile.mappings.first(where: { $0.buttonID == buttonID && $0.enabled })?.action
                gesture = GestureState(
                    holdButtonID: buttonID,
                    actionsByDirection: byDirection,
                    tapAction: (tapAction?.kind != ActionKind.none) ? tapAction : nil,
                    threshold: max(10, threshold),
                    anchor: location
                )
                swallowedButtons.insert(buttonID)
                swallow = true
            } else if let mapping = profile.mappings.first(where: { $0.buttonID == buttonID && $0.enabled }),
                      let action = mapping.action, action.kind != .none {
                swallowedButtons.insert(buttonID)
                swallow = true
                actionToFire = action
            }
        }
        lock.unlock()

        if let detected { onDetected?(detected.0, detected.1) }
        if let actionToFire { actionExecutor(actionToFire) }
        return swallow
    }

    // MARK: - Button up. Returns true if the original event must be swallowed.

    func handleButtonUp(buttonID: String) -> Bool {
        var actionToFire: MouseAction?
        lock.lock()
        if learning {
            let swallow = swallowedButtons.remove(buttonID) != nil
            lock.unlock()
            return swallow
        }
        if let g = gesture, g.holdButtonID == buttonID {
            // Released without (or after) a swipe. If no swipe fired, treat as a tap.
            if !g.fired { actionToFire = g.tapAction }
            gesture = nil
            let swallow = swallowedButtons.remove(buttonID) != nil
            lock.unlock()
            if let actionToFire { actionExecutor(actionToFire) }
            return swallow
        }
        let swallow = swallowedButtons.remove(buttonID) != nil
        lock.unlock()
        return swallow
    }

    // MARK: - Mouse moved (gestures)

    func handleMouseMoved(location: CGPoint) {
        var actionToFire: MouseAction?
        lock.lock()
        guard var g = gesture else { lock.unlock(); return }
        let dx = location.x - g.anchor.x
        let dy = location.y - g.anchor.y
        var direction: GestureDirection?
        if abs(dx) >= g.threshold && abs(dx) > abs(dy) {
            direction = dx > 0 ? .right : .left
        } else if abs(dy) >= g.threshold {
            direction = dy > 0 ? .down : .up // CG coordinates: y grows downward
        }
        if let direction, let action = g.actionsByDirection[direction] {
            actionToFire = action
            g.fired = true
            g.anchor = location // re-anchor so one long hold can swipe repeatedly
            gesture = g
        }
        lock.unlock()
        if let actionToFire { actionExecutor(actionToFire) }
    }
}
