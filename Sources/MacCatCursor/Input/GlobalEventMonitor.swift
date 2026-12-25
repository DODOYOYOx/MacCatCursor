import AppKit
import CatCursorCore
import CoreGraphics
import Foundation
import os

/// Global interaction capability mode depending on macOS Input Monitoring permission.
enum GlobalInteractionMode: String, Equatable, Sendable {
    /// Read-only `CGEventTap` active: clicks, scroll wheel, and instant event wakeup enabled.
    case fullInteractive
    /// Zero-permission fallback: uses `NSEvent.mouseLocation` for 3D following, sit/sleep, and gestures.
    case basicFollow

    var displayName: String {
        switch self {
        case .fullInteractive:
            return "完整互动模式"
        case .basicFollow:
            return "基础跟随模式"
        }
    }
}

/// Lock-protected, O(1) thread-safe bridge between the C `CGEventTap` callback and the main actor.
private final class TapEventQueueBox: Sendable {
    private struct SendablePortBox: @unchecked Sendable {
        var port: CFMachPort?
    }

    private struct State: Sendable {
        var events: [CatInputEvent] = []
        var wakeScheduled = false
        var portBox = SendablePortBox()
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())
    private let maxQueueCapacity = 64
    private let wakeHandler: @Sendable () -> Void

    init(wakeHandler: @escaping @Sendable () -> Void) {
        self.wakeHandler = wakeHandler
    }

    func setTapPort(_ port: CFMachPort?) {
        let box = SendablePortBox(port: port)
        lock.withLock { state in
            state.portBox = box
        }
    }

    func reenableTap() {
        let box = lock.withLock { $0.portBox }
        if let port = box.port {
            CGEvent.tapEnable(tap: port, enable: true)
        }
    }

    func enqueueFromCallback(_ event: CatInputEvent) {
        let shouldWake = lock.withLock { state -> Bool in
            if state.events.count >= maxQueueCapacity {
                state.events.removeFirst()
            }
            state.events.append(event)
            if !state.wakeScheduled {
                state.wakeScheduled = true
                return true
            }
            return false
        }
        if shouldWake {
            wakeHandler()
        }
    }

    func drain() -> [CatInputEvent] {
        lock.withLock { state in
            state.wakeScheduled = false
            guard !state.events.isEmpty else { return [] }
            let drained = state.events
            state.events.removeAll(keepingCapacity: true)
            return drained
        }
    }
}

/// Read-only `CGEventTap` listener with strict Swift 6 concurrency isolation and graceful
/// fallback to Basic Follow Mode when Input Monitoring permission is absent.
@MainActor
final class GlobalEventMonitor {
    var onEventsAvailable: (() -> Void)?
    var onModeChange: ((GlobalInteractionMode) -> Void)?

    private(set) var mode: GlobalInteractionMode = .basicFollow

    private var tapPort: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private lazy var queueBox: TapEventQueueBox = {
        TapEventQueueBox { [weak self] in
            Task { @MainActor [weak self] in
                self?.onEventsAvailable?()
            }
        }
    }()

    /// Starts the read-only `CGEventTap` only if Input Monitoring permission is already granted,
    /// avoiding unsolicited TCC prompts at launch.
    @discardableResult
    func startIfAuthorized() -> GlobalInteractionMode {
        guard tapPort == nil else { return mode }

        guard CGPreflightListenEventAccess() else {
            updateMode(.basicFollow)
            return mode
        }

        let coreMask: CGEventMask =
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.rightMouseUp.rawValue) |
            (1 << CGEventType.otherMouseDown.rawValue) |
            (1 << CGEventType.otherMouseUp.rawValue) |
            (1 << CGEventType.scrollWheel.rawValue) |
            (1 << CGEventType.mouseMoved.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue)

        // Optionally include systemDefined (rawValue 14) to trigger meow on volume keys;
        // automatically falls back to coreMask if tap creation with systemDefined is disallowed.
        let systemDefinedMask: CGEventMask = 1 << 14
        let extendedMask: CGEventMask = coreMask | systemDefinedMask

        let userInfo = Unmanaged.passUnretained(queueBox).toOpaque()
        let createdPort = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: extendedMask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: coreMask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        )

        guard let port = createdPort else {
            updateMode(.basicFollow)
            return mode
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            updateMode(.basicFollow)
            return mode
        }

        self.tapPort = port
        self.runLoopSource = source
        queueBox.setTapPort(port)

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        updateMode(.fullInteractive)
        return mode
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let port = tapPort {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
            tapPort = nil
        }
        queueBox.setTapPort(nil)
        _ = queueBox.drain()
    }

    @discardableResult
    func recheckPermissionAndStart() -> GlobalInteractionMode {
        stop()
        return startIfAuthorized()
    }

    func requestInputMonitoringPermission() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        _ = recheckPermissionAndStart()
    }

    func drainEvents() -> [CatInputEvent] {
        queueBox.drain()
    }

    private func updateMode(_ newMode: GlobalInteractionMode) {
        if mode != newMode {
            mode = newMode
            onModeChange?(newMode)
        } else {
            onModeChange?(newMode)
        }
    }

    // MARK: - Non-Blocking C Callback

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let box = Unmanaged<TapEventQueueBox>.fromOpaque(userInfo).takeUnretainedValue()

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            box.reenableTap()
        case .leftMouseDown:
            box.enqueueFromCallback(.leftClick)
        case .rightMouseDown:
            box.enqueueFromCallback(.rightClick)
        case .otherMouseDown:
            box.enqueueFromCallback(.otherClick)
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            box.enqueueFromCallback(.mouseUp)
        case .scrollWheel:
            let dy = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
            let dx = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
            let fallbackY = event.getDoubleValueField(.scrollWheelEventDeltaAxis1) * 10.0
            let fallbackX = event.getDoubleValueField(.scrollWheelEventDeltaAxis2) * 10.0
            let finalY = abs(dy) > 0.001 ? dy : fallbackY
            let finalX = abs(dx) > 0.001 ? dx : fallbackX
            box.enqueueFromCallback(.scroll(deltaX: finalX, deltaY: finalY))
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            let dx = event.getDoubleValueField(.mouseEventDeltaX)
            let dy = event.getDoubleValueField(.mouseEventDeltaY)
            box.enqueueFromCallback(.mouseDragged(deltaX: dx, deltaY: dy))
        case .mouseMoved:
            box.enqueueFromCallback(.mouseMoved)
        default:
            // Passive systemDefined (rawValue 14) check for hardware volume/mute keys -> meow
            if type.rawValue == 14,
               let nsEvent = NSEvent(cgEvent: event),
               nsEvent.subtype.rawValue == 8 {
                let data1 = nsEvent.data1
                let keyCode = (data1 & 0xFFFF_0000) >> 16
                let keyState = (data1 & 0xFF00) >> 8
                // NX_KEYTYPE_SOUND_UP (0), SOUND_DOWN (1), MUTE (7); keyState 0x0A = keyDown
                if keyState == 0x0A && (keyCode == 0 || keyCode == 1 || keyCode == 7) {
                    box.enqueueFromCallback(.meow)
                }
            }
        }

        return Unmanaged.passUnretained(event)
    }
}
