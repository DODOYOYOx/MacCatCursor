import AppKit
import CatCursorCore
import CoreGraphics
import Foundation
import os

/// Global interaction capability mode depending on macOS Input Monitoring permission.
enum GlobalInteractionMode: String, Equatable, Sendable {
    /// Read-only `CGEventTap` active: clicks, scroll wheel, drag pounce, and instant event wakeup enabled.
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

/// Live health state of the read-only `CGEventTap`.
enum TapDiagnosticStatus: String, Equatable, Sendable {
    case active
    case disabledByTimeout
    case disabledByUserInput
    case permissionDenied
    case createFailed
    case runLoopSourceFailed

    var displayName: String {
        switch self {
        case .active:
            return "active"
        case .disabledByTimeout:
            return "disabled（超时）"
        case .disabledByUserInput:
            return "disabled（系统输入暂停）"
        case .permissionDenied:
            return "permission denied"
        case .createFailed:
            return "create failed"
        case .runLoopSourceFailed:
            return "create failed（RunLoopSource）"
        }
    }
}

/// Snapshot of a captured mouse/system input event for live menu diagnostics.
struct CapturedEventRecord: Equatable, Sendable {
    let label: String
    let detail: String
    let timestamp: Date
    let isMoveOnly: Bool

    var displayText: String {
        let timeStr = timestamp.formatted(date: .omitted, time: .standard)
        if detail.isEmpty {
            return "\(label)（\(timeStr)）"
        }
        return "\(label) \(detail)（\(timeStr)）"
    }
}

/// Diagnostic snapshot exposed to `AppController` and `MenuBarExtra`.
struct GlobalMonitorDiagnostics: Equatable, Sendable {
    var mode: GlobalInteractionMode = .basicFollow
    var tapStatus: TapDiagnosticStatus = .permissionDenied
    var preflightGranted: Bool = false
    var usingCoreMaskFallback: Bool = false
    var timeoutReenableCount: Int = 0
    var userInputDisableCount: Int = 0
    var lastFailureReason: String? = "缺少输入监控权限（CGPreflightListenEventAccess 返回 false）"
    var lastCapturedEvent: CapturedEventRecord? = nil
    var recentActionLabels: [String] = []
    var nseventCrossCheckStatus: String? = nil
    var needsRelaunchHint: Bool = false

    var modeSummaryText: String {
        switch mode {
        case .fullInteractive:
            return "当前模式：完整互动模式"
        case .basicFollow:
            switch tapStatus {
            case .permissionDenied:
                return "当前模式：基础跟随模式（缺少输入监控权限）"
            case .createFailed:
                return "当前模式：基础跟随模式（CGEventTap 创建失败）"
            case .runLoopSourceFailed:
                return "当前模式：基础跟随模式（RunLoopSource 创建失败）"
            case .disabledByTimeout:
                return "当前模式：基础跟随模式（Tap 超时被禁用）"
            case .disabledByUserInput:
                return "当前模式：基础跟随模式（Tap 被系统禁用）"
            case .active:
                return "当前模式：基础跟随模式"
            }
        }
    }

    var tapStatusSummaryText: String {
        var parts: [String] = ["CGEventTap：\(tapStatus.displayName)"]
        if tapStatus == .active && usingCoreMaskFallback {
            parts.append("仅核心鼠标掩码")
        }
        if timeoutReenableCount > 0 {
            parts.append("超时已自动重启用 \(timeoutReenableCount) 次")
        }
        if userInputDisableCount > 0 {
            parts.append("系统暂停恢复 \(userInputDisableCount) 次")
        }
        return parts.joined(separator: " · ")
    }

    var lastEventSummaryText: String {
        guard let lastCapturedEvent else {
            return "上次事件：暂无"
        }
        return "上次事件：\(lastCapturedEvent.displayText)"
    }
}

/// Lock-protected, O(1) thread-safe bridge between the C `CGEventTap` callback and the main actor.
private final class TapEventQueueBox: Sendable {
    private struct SendablePortBox: @unchecked Sendable {
        var port: CFMachPort?
    }

    struct TapHealthSnapshot: Sendable, Equatable {
        var timeoutReenableCount: Int = 0
        var userInputDisableCount: Int = 0
        var lastDisabledWasTimeout: Bool = false
        var lastTapEnableSucceeded: Bool = true
        var lastDisabledTimestamp: Date? = nil
    }

    private struct State: Sendable {
        var queue = CatInputEventQueue(capacity: 128)
        var wakeScheduled = false
        var statusScheduled = false
        var portBox = SendablePortBox()
        var health = TapHealthSnapshot()
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())
    private let wakeHandler: @Sendable () -> Void
    private let statusHandler: @Sendable () -> Void

    init(
        wakeHandler: @escaping @Sendable () -> Void,
        statusHandler: @escaping @Sendable () -> Void
    ) {
        self.wakeHandler = wakeHandler
        self.statusHandler = statusHandler
    }

    func setTapPort(_ port: CFMachPort?) {
        let isCleared = (port == nil)
        let box = SendablePortBox(port: port)
        lock.withLock { state in
            state.portBox = box
            if isCleared {
                state.statusScheduled = false
            }
        }
    }

    func resetHealthCounters() {
        lock.withLock { state in
            state.health = TapHealthSnapshot()
            state.statusScheduled = false
        }
    }

    func recordTapDisabledAndReenable(isTimeout: Bool) {
        let box = lock.withLock { $0.portBox }
        let tapEnabled: Bool
        if let port = box.port {
            CGEvent.tapEnable(tap: port, enable: true)
            tapEnabled = CGEvent.tapIsEnabled(tap: port)
        } else {
            tapEnabled = false
        }

        let shouldNotify = lock.withLock { state -> Bool in
            if isTimeout {
                state.health.timeoutReenableCount += 1
            } else {
                state.health.userInputDisableCount += 1
            }
            state.health.lastDisabledWasTimeout = isTimeout
            state.health.lastTapEnableSucceeded = tapEnabled
            state.health.lastDisabledTimestamp = Date()

            if !state.statusScheduled {
                state.statusScheduled = true
                return true
            }
            return false
        }

        if shouldNotify {
            statusHandler()
        }
    }

    func readHealth() -> TapHealthSnapshot {
        lock.withLock { state in
            state.statusScheduled = false
            return state.health
        }
    }

    func enqueueFromCallback(_ event: CatInputEvent) {
        let shouldWake = lock.withLock { state -> Bool in
            state.queue.enqueue(event)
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
            return state.queue.drain()
        }
    }
}

/// Read-only `CGEventTap` listener with strict Swift 6 concurrency isolation,
/// live diagnostics, and graceful fallback to Basic Follow Mode when Input Monitoring permission is absent.
@MainActor
final class GlobalEventMonitor {
    var onEventsAvailable: (() -> Void)?
    var onModeChange: ((GlobalInteractionMode) -> Void)?
    var onDiagnosticsChange: ((GlobalMonitorDiagnostics) -> Void)?

    private(set) var mode: GlobalInteractionMode = .basicFollow
    private(set) var diagnostics = GlobalMonitorDiagnostics()

    private var tapPort: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var diagnosticNSEventMonitor: Any?
    private var permissionWatchTimer: Timer?
    private var permissionWatchRemainingTicks = 0
    private var didBecomeActiveObserver: NSObjectProtocol?
    private var hasRequestedPermissionThisSession = false
    private var lastMoveDiagnosticUpdate = Date.distantPast

    private lazy var queueBox: TapEventQueueBox = {
        TapEventQueueBox(
            wakeHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.onEventsAvailable?()
                }
            },
            statusHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.syncTapHealthFromCallback()
                }
            }
        )
    }()

    /// Starts the read-only `CGEventTap` only if Input Monitoring permission is already granted,
    /// avoiding unsolicited TCC prompts at launch.
    @discardableResult
    func startIfAuthorized() -> GlobalInteractionMode {
        observeAppActivationIfNeeded()

        if let existingPort = tapPort {
            if CGEvent.tapIsEnabled(tap: existingPort) {
                return mode
            }
            CGEvent.tapEnable(tap: existingPort, enable: true)
            if CGEvent.tapIsEnabled(tap: existingPort) {
                diagnostics.tapStatus = .active
                diagnostics.lastFailureReason = nil
                removeDiagnosticCrossCheckMonitor()
                updateMode(.fullInteractive)
                return mode
            }
            stopTapOnly()
        }

        let preflightGranted = CGPreflightListenEventAccess()
        diagnostics.preflightGranted = preflightGranted

        guard preflightGranted else {
            removeDiagnosticCrossCheckMonitor()
            diagnostics.tapStatus = .permissionDenied
            diagnostics.usingCoreMaskFallback = false
            diagnostics.lastFailureReason = "缺少输入监控权限（CGPreflightListenEventAccess 返回 false）"
            diagnostics.nseventCrossCheckStatus = nil
            diagnostics.needsRelaunchHint = hasRequestedPermissionThisSession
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
        var usedCoreFallback = false
        var createdPort = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: extendedMask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        )
        if createdPort == nil {
            usedCoreFallback = true
            createdPort = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: coreMask,
                callback: Self.eventTapCallback,
                userInfo: userInfo
            )
        }

        guard let port = createdPort else {
            diagnostics.tapStatus = .createFailed
            diagnostics.usingCoreMaskFallback = false
            diagnostics.lastFailureReason = "已获权限但 CGEvent.tapCreate 返回 nil（extendedMask 与 coreMask 均失败）"
            installDiagnosticCrossCheckMonitorIfAuthorized()
            updateMode(.basicFollow)
            return mode
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            diagnostics.tapStatus = .runLoopSourceFailed
            diagnostics.usingCoreMaskFallback = false
            diagnostics.lastFailureReason = "CFMachPortCreateRunLoopSource 返回 nil"
            installDiagnosticCrossCheckMonitorIfAuthorized()
            updateMode(.basicFollow)
            return mode
        }

        queueBox.resetHealthCounters()
        self.tapPort = port
        self.runLoopSource = source
        queueBox.setTapPort(port)

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        if !CGEvent.tapIsEnabled(tap: port) {
            CGEvent.tapEnable(tap: port, enable: true)
        }

        guard CGEvent.tapIsEnabled(tap: port) else {
            stopTapOnly()
            diagnostics.tapStatus = .createFailed
            diagnostics.usingCoreMaskFallback = usedCoreFallback
            diagnostics.lastFailureReason = "CGEventTap 已创建但 tapIsEnabled 返回 false"
            installDiagnosticCrossCheckMonitorIfAuthorized()
            updateMode(.basicFollow)
            return mode
        }

        stopPermissionWatchTimer()
        removeDiagnosticCrossCheckMonitor()
        diagnostics.tapStatus = .active
        diagnostics.usingCoreMaskFallback = usedCoreFallback
        diagnostics.timeoutReenableCount = 0
        diagnostics.userInputDisableCount = 0
        diagnostics.lastFailureReason = nil
        diagnostics.nseventCrossCheckStatus = nil
        diagnostics.needsRelaunchHint = false
        updateMode(.fullInteractive)
        return mode
    }

    func stop() {
        stopPermissionWatchTimer()
        removeDiagnosticCrossCheckMonitor()
        if let observer = didBecomeActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            didBecomeActiveObserver = nil
        }
        stopTapOnly()
    }

    @discardableResult
    func recheckPermissionAndStart() -> GlobalInteractionMode {
        stopTapOnly()
        let result = startIfAuthorized()
        if hasRequestedPermissionThisSession && !diagnostics.preflightGranted {
            diagnostics.needsRelaunchHint = true
            publishDiagnostics()
        }
        return result
    }

    func requestInputMonitoringPermission() {
        hasRequestedPermissionThisSession = true
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        _ = recheckPermissionAndStart()
        if mode != .fullInteractive {
            startPermissionWatchTimer()
        }
    }

    func drainEvents() -> [CatInputEvent] {
        let events = queueBox.drain()
        if !events.isEmpty {
            recordCapturedEvents(events)
        }
        return events
    }

    private func stopTapOnly() {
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

    private func syncTapHealthFromCallback() {
        let health = queueBox.readHealth()
        diagnostics.timeoutReenableCount = health.timeoutReenableCount
        diagnostics.userInputDisableCount = health.userInputDisableCount

        let portEnabled = tapPort.map { CGEvent.tapIsEnabled(tap: $0) } ?? false
        if portEnabled && health.lastTapEnableSucceeded {
            diagnostics.tapStatus = .active
            diagnostics.lastFailureReason = nil
            removeDiagnosticCrossCheckMonitor()
            updateMode(.fullInteractive)
        } else {
            diagnostics.tapStatus = health.lastDisabledWasTimeout ? .disabledByTimeout : .disabledByUserInput
            diagnostics.lastFailureReason = health.lastDisabledWasTimeout
                ? "CGEventTap 因回调超时被系统禁用且自动重启用失败"
                : "CGEventTap 被系统/安全输入暂时禁用且重启用失败"
            installDiagnosticCrossCheckMonitorIfAuthorized()
            updateMode(.basicFollow)
        }
    }

    private func recordCapturedEvents(_ events: [CatInputEvent]) {
        let now = Date()
        var discreteChanged = false
        var sawMoveOnly = false

        for event in events {
            switch event {
            case .leftClick:
                updateLastDiscreteEvent(label: "Left click", detail: "", at: now)
                discreteChanged = true
            case .rightClick:
                updateLastDiscreteEvent(label: "Right click", detail: "", at: now)
                discreteChanged = true
            case .otherClick:
                updateLastDiscreteEvent(label: "Other/Middle click", detail: "", at: now)
                discreteChanged = true
            case .mouseUp:
                // Preserve prior click/drag/scroll label if it just occurred; only update timestamp if no discrete label yet
                if diagnostics.lastCapturedEvent == nil || diagnostics.lastCapturedEvent?.isMoveOnly == true {
                    updateLastDiscreteEvent(label: "Mouse up", detail: "", at: now)
                    discreteChanged = true
                }
            case let .scroll(dx, dy):
                let detail = String(format: "(dx: %.0f, dy: %.0f)", dx, dy)
                updateLastDiscreteEvent(label: "Scroll", detail: detail, at: now)
                discreteChanged = true
            case let .mouseDragged(dx, dy):
                let dist = hypot(dx, dy)
                let detail = String(format: "(Δ %.1fpt)", dist)
                if diagnostics.lastCapturedEvent?.label != "Drag" || now.timeIntervalSince(lastMoveDiagnosticUpdate) >= 0.12 {
                    updateLastDiscreteEvent(label: "Drag", detail: detail, at: now)
                    lastMoveDiagnosticUpdate = now
                    discreteChanged = true
                }
            case .meow:
                updateLastDiscreteEvent(label: "Volume / Meow", detail: "", at: now)
                discreteChanged = true
            case .mouseMoved:
                sawMoveOnly = true
            }
        }

        if !discreteChanged && sawMoveOnly {
            // Do not overwrite a real click/scroll/drag readout with mouseMoved,
            // and throttle initial move-only UI refreshes to <= 2Hz.
            if diagnostics.lastCapturedEvent == nil ||
                (diagnostics.lastCapturedEvent?.isMoveOnly == true && now.timeIntervalSince(lastMoveDiagnosticUpdate) >= 0.5) {
                diagnostics.lastCapturedEvent = CapturedEventRecord(
                    label: "Mouse move",
                    detail: "",
                    timestamp: now,
                    isMoveOnly: true
                )
                lastMoveDiagnosticUpdate = now
                publishDiagnostics()
            }
            return
        }

        if discreteChanged {
            publishDiagnostics()
        }
    }

    private func updateLastDiscreteEvent(label: String, detail: String, at timestamp: Date) {
        diagnostics.lastCapturedEvent = CapturedEventRecord(
            label: label,
            detail: detail,
            timestamp: timestamp,
            isMoveOnly: false
        )
        if diagnostics.recentActionLabels.first != label {
            diagnostics.recentActionLabels.insert(label, at: 0)
            if diagnostics.recentActionLabels.count > 4 {
                diagnostics.recentActionLabels.removeLast()
            }
        }
    }

    /// Diagnostic-only contrast when Input Monitoring IS authorized (`CGPreflightListenEventAccess() == true`)
    /// yet `CGEventTap` creation or re-enable failed. Never installed when unauthorized.
    private func installDiagnosticCrossCheckMonitorIfAuthorized() {
        guard CGPreflightListenEventAccess(), diagnosticNSEventMonitor == nil else { return }

        diagnostics.nseventCrossCheckStatus = "对照监听已挂载（等待事件检验是 Tap 创建异常还是系统事件流中断）"
        let mask: NSEvent.EventTypeMask = [
            .leftMouseDown,
            .rightMouseDown,
            .otherMouseDown,
            .scrollWheel,
            .leftMouseDragged,
            .rightMouseDragged,
            .otherMouseDragged
        ]
        diagnosticNSEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] nsEvent in
            let label = Self.label(for: nsEvent.type)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let timeStr = Date().formatted(date: .omitted, time: .standard)
                self.diagnostics.nseventCrossCheckStatus = "NSEvent 对照捕获到 \(label)（\(timeStr)），说明权限有效但 CGEventTap 异常"
                self.publishDiagnostics()
            }
        }
    }

    private func removeDiagnosticCrossCheckMonitor() {
        if let token = diagnosticNSEventMonitor {
            NSEvent.removeMonitor(token)
            diagnosticNSEventMonitor = nil
        }
    }

    private func observeAppActivationIfNeeded() {
        guard didBecomeActiveObserver == nil else { return }
        didBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.mode != .fullInteractive else { return }
                _ = self.recheckPermissionAndStart()
            }
        }
    }

    private func startPermissionWatchTimer() {
        stopPermissionWatchTimer()
        permissionWatchRemainingTicks = 45
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.mode == .fullInteractive || self.permissionWatchRemainingTicks <= 0 {
                    self.stopPermissionWatchTimer()
                    return
                }
                self.permissionWatchRemainingTicks -= 1
                _ = self.recheckPermissionAndStart()
            }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        permissionWatchTimer = timer
    }

    private func stopPermissionWatchTimer() {
        permissionWatchTimer?.invalidate()
        permissionWatchTimer = nil
        permissionWatchRemainingTicks = 0
    }

    private func updateMode(_ newMode: GlobalInteractionMode) {
        mode = newMode
        diagnostics.mode = newMode
        onModeChange?(newMode)
        publishDiagnostics()
    }

    private func publishDiagnostics() {
        onDiagnosticsChange?(diagnostics)
    }

    private static func label(for type: NSEvent.EventType) -> String {
        switch type {
        case .leftMouseDown: return "Left click"
        case .rightMouseDown: return "Right click"
        case .otherMouseDown: return "Other click"
        case .scrollWheel: return "Scroll"
        case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged: return "Drag"
        default: return "Event(\(type.rawValue))"
        }
    }

    // MARK: - Non-Blocking C Callback

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let box = Unmanaged<TapEventQueueBox>.fromOpaque(userInfo).takeUnretainedValue()

        switch type {
        case .tapDisabledByTimeout:
            box.recordTapDisabledAndReenable(isTimeout: true)
        case .tapDisabledByUserInput:
            box.recordTapDisabledAndReenable(isTimeout: false)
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
