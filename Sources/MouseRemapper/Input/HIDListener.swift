import CoreGraphics
import Foundation
import IOKit

/// Raw HID listener (IOHIDManager) on its own run-loop thread.
///
/// Why: some mice (especially cheap BLE/2.4G vertical mice) send extra buttons as
/// non-standard HID usages that macOS turns into no CGEvent at all — the event tap
/// then never sees them. HID sees every report the device actually sends.
///
/// Standard button-page usages (0x09) are normalized to CG button numbers
/// (HID usage 4 = first side button = CG button 3) and deduped against the tap
/// in InputCoordinator. Vendor-page usages keep their raw "hid:page:usage" ID.
final class HIDListener {
    private let coordinator: InputCoordinator
    private var manager: IOHIDManager?
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private let lock = NSLock()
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
        let t = Thread { [weak self] in self?.runLoopMain() }
        t.name = "com.mouseremapper.hid"
        thread = t
        t.start()
    }

    func stop() {
        lock.lock()
        let mgr = manager
        let loop = runLoop
        _isRunning = false
        lock.unlock()
        if let mgr, let loop {
            IOHIDManagerUnscheduleFromRunLoop(mgr, loop, CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let loop { CFRunLoopStop(loop) }
    }

    private func runLoopMain() {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        lock.lock(); manager = mgr; runLoop = CFRunLoopGetCurrent(); lock.unlock()

        // Match generic-desktop mice (usage page 1, usage 2).
        let matching: [String: Int] = [
            kIOHIDDeviceUsagePageKey as String: 0x01,
            kIOHIDDeviceUsageKey as String: 0x02
        ]
        IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)
        IOHIDManagerRegisterInputValueCallback(mgr, HIDListener.inputCallback, Unmanaged.passUnretained(self).toOpaque())

        let openResult = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        if openResult != kIOReturnSuccess {
            logError("HIDListener: IOHIDManagerOpen failed (\(openResult)) — Input Monitoring permission missing?")
        }
        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        logInfo("HIDListener: running")
        CFRunLoopRun()

        lock.lock()
        if manager === mgr {
            _isRunning = false; manager = nil; runLoop = nil
        }
        lock.unlock()
    }

    fileprivate func handleValue(usagePage: Int, usage: Int, pressed: Bool) {
        // Ignore axes/wheel (primary X/Y 0x30/0x31, wheel 0x38): not buttons.
        if usagePage == 0x01 && (usage == 0x30 || usage == 0x31 || usage == 0x38) { return }

        let buttonID: String
        if usagePage == 0x09 {
            // Button page: usage 1 = left … 3 = middle, 4+ = extra buttons.
            // CG numbering is usage - 1. Left/right pass through the tap only
            // (we never remap them via HID to avoid fighting normal clicks).
            if usage <= 3 { return }
            buttonID = ButtonIDs.cg(usage - 1)
        } else {
            buttonID = ButtonIDs.hid(usagePage: usagePage, usage: usage)
            guard coordinator.shouldHandleRawButton(buttonID) else { return }
        }

        let location = CGEvent(source: nil)?.location ?? .zero
        if pressed {
            _ = coordinator.handleButtonDown(buttonID: buttonID, location: location)
        } else {
            _ = coordinator.handleButtonUp(buttonID: buttonID)
        }
    }

    private static let inputCallback: IOHIDValueCallback = { context, _, _, value in
        guard let context else { return }
        let listener = Unmanaged<HIDListener>.fromOpaque(context).takeUnretainedValue()
        let element = IOHIDValueGetElement(value)
        let usagePage = IOHIDElementGetUsagePage(element)
        let usage = IOHIDElementGetUsage(element)
        let pressed = IOHIDValueGetIntegerValue(value) != 0
        listener.handleValue(usagePage: Int(usagePage), usage: Int(usage), pressed: pressed)
    }
}
