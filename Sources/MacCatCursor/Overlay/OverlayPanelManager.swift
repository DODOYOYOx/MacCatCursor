import AppKit
import CatCursorCore
import QuartzCore

/// Coordinates the transparent click-through `OverlayPanel`, `CatRendererView`,
/// `MotionState`, power-saving idle polling, and display reconfiguration events.
@MainActor
final class OverlayPanelManager {
    var onActivityModeChange: ((MotionActivityMode) -> Void)?

    private let panel: OverlayPanel
    private let rendererView: CatRendererView
    private var motionState: MotionState

    private var isStarted = false
    private var isVisible = true
    private var isPaused = false

    private var lastPanelOrigin: CGPoint?
    private var lastActiveTimestamp: CFTimeInterval?
    private var lastIdlePollTimestamp: CFTimeInterval?
    private var idlePollTimer: Timer?
    private var screenObserver: NSObjectProtocol?

    private let idlePollInterval: TimeInterval = 0.08

    init() {
        let size = OverlayPanel.defaultSize
        self.panel = OverlayPanel(size: size)
        self.rendererView = CatRendererView(frame: NSRect(origin: .zero, size: size))
        self.motionState = MotionState(initialMouseLocation: NSEvent.mouseLocation)

        panel.contentView = rendererView

        rendererView.onDisplayLinkTick = { [weak self] timestamp in
            self?.handleActiveFrame(timestamp: timestamp)
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        observeScreenChanges()
        motionState.snap(to: NSEvent.mouseLocation)
        applyPoseToPanelAndView(motionState.pose)

        if isVisible {
            panel.orderFrontRegardless()
            if !isPaused {
                enterActiveLoop()
            }
        }
    }

    func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused

        if paused {
            stopAllTimersAndDisplayLink()
            return
        }

        if isVisible {
            panel.orderFrontRegardless()
            enterActiveLoop()
        }
    }

    func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible

        if !visible {
            stopAllTimersAndDisplayLink()
            panel.orderOut(nil)
            return
        }

        motionState.snap(to: NSEvent.mouseLocation)
        applyPoseToPanelAndView(motionState.pose)
        panel.orderFrontRegardless()

        if !isPaused {
            enterActiveLoop()
        }
    }

    func shutdown() {
        stopAllTimersAndDisplayLink()
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        panel.orderOut(nil)
    }

    // MARK: - Frame & Idle Scheduling

    private func handleActiveFrame(timestamp: CFTimeInterval) {
        guard isVisible, !isPaused else {
            stopAllTimersAndDisplayLink()
            return
        }

        let now = timestamp > 0 ? timestamp : CACurrentMediaTime()
        let dt: TimeInterval
        if let last = lastActiveTimestamp {
            dt = max(0, now - last)
        } else {
            dt = 1.0 / 60.0
        }
        lastActiveTimestamp = now

        let previousMode = motionState.activityMode
        let pose = motionState.stepActive(mouseLocation: NSEvent.mouseLocation, deltaTime: dt)
        applyPoseToPanelAndView(pose)

        if motionState.activityMode == .idle {
            if previousMode != .idle {
                onActivityModeChange?(.idle)
            }
            enterIdlePolling()
        }
    }

    private func enterActiveLoop() {
        stopIdleTimer()
        lastActiveTimestamp = CACurrentMediaTime()
        onActivityModeChange?(.active)
        rendererView.startDisplayLink()
    }

    private func enterIdlePolling() {
        rendererView.pauseDisplayLink()
        lastActiveTimestamp = nil
        lastIdlePollTimestamp = CACurrentMediaTime()

        guard idlePollTimer == nil else { return }
        let timer = Timer(timeInterval: idlePollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleIdleTimerTick()
            }
        }
        timer.tolerance = 0.02
        RunLoop.main.add(timer, forMode: .common)
        idlePollTimer = timer
    }

    private func handleIdleTimerTick() {
        guard isVisible, !isPaused else {
            stopAllTimersAndDisplayLink()
            return
        }

        let now = CACurrentMediaTime()
        let dt: TimeInterval
        if let last = lastIdlePollTimestamp {
            dt = max(0, now - last)
        } else {
            dt = idlePollInterval
        }
        lastIdlePollTimestamp = now

        let result = motionState.pollIdle(mouseLocation: NSEvent.mouseLocation, deltaTime: dt)
        if result.shouldWake {
            enterActiveLoop()
            // Perform an immediate step so wake-on-blink or wake-on-move draws without a one-frame delay.
            let pose = motionState.stepActive(mouseLocation: NSEvent.mouseLocation, deltaTime: 1.0 / 60.0)
            applyPoseToPanelAndView(pose)
        }
    }

    private func stopIdleTimer() {
        idlePollTimer?.invalidate()
        idlePollTimer = nil
        lastIdlePollTimestamp = nil
    }

    private func stopAllTimersAndDisplayLink() {
        stopIdleTimer()
        rendererView.stopDisplayLink()
        lastActiveTimestamp = nil
    }

    // MARK: - Subpixel-Preserving Panel Positioning

    private func applyPoseToPanelAndView(_ pose: CatPose) {
        let size = OverlayPanel.defaultSize
        let halfWidth = size.width * 0.5
        let halfHeight = size.height * 0.5

        // Round origin without clamping >= 0 so secondary screens with negative
        // coordinates work identically to the primary display.
        let snappedOrigin = CGPoint(
            x: round(pose.position.x - halfWidth),
            y: round(pose.position.y - halfHeight)
        )
        let subpixelOffset = CGPoint(
            x: pose.position.x - (snappedOrigin.x + halfWidth),
            y: pose.position.y - (snappedOrigin.y + halfHeight)
        )

        if lastPanelOrigin != snappedOrigin {
            panel.setFrameOrigin(snappedOrigin)
            lastPanelOrigin = snappedOrigin
        }

        rendererView.update(pose: pose, subpixelOffset: subpixelOffset)
    }

    // MARK: - Screen Reconfiguration Handling

    private func observeScreenChanges() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleScreenParametersChanged()
            }
        }
    }

    private func handleScreenParametersChanged() {
        panel.configureOverlayProperties()
        lastPanelOrigin = nil

        guard isVisible else { return }
        motionState.snap(to: NSEvent.mouseLocation)
        applyPoseToPanelAndView(motionState.pose)
        panel.orderFrontRegardless()

        if !isPaused {
            rendererView.rebuildDisplayLinkIfRunning()
            enterActiveLoop()
        }
    }
}
