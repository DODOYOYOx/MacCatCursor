import AppKit
import CatCursorCore
import QuartzCore

/// Coordinates the fixed `320×320pt` transparent click-through `OverlayPanel`,
/// `CatRendererView`, `MotionState`, `GlobalEventMonitor`, 3-tier dynamic refresh scheduling,
/// and display reconfiguration events.
@MainActor
final class OverlayPanelManager {
    var onRefreshTierChange: ((RefreshTier) -> Void)?
    var onInteractionModeChange: ((GlobalInteractionMode) -> Void)?
    var onDiagnosticsChange: ((GlobalMonitorDiagnostics) -> Void)?
    var onPreviewActionChange: ((ActionPreviewKind?) -> Void)?

    private let panel: OverlayPanel
    private let rendererView: CatRendererView
    private let eventMonitor: GlobalEventMonitor
    private var motionState: MotionState

    private var isStarted = false
    private var isVisible = true
    private var isPaused = false

    private var lastPanelOrigin: CGPoint?
    private var lastActiveTimestamp: CFTimeInterval?
    private var lastSleepPollTimestamp: CFTimeInterval?
    private var sleepPollTimer: Timer?
    private var screenObserver: NSObjectProtocol?

    private let sleepPollInterval: TimeInterval = 0.12

    init(
        palette: CatPaletteID,
        sizePreset: CatSizePreset,
        followFeelMode: FollowFeelMode = .spring
    ) {
        let size = OverlayPanel.defaultSize
        self.panel = OverlayPanel(size: size)
        self.rendererView = CatRendererView(frame: NSRect(origin: .zero, size: size))
        self.eventMonitor = GlobalEventMonitor()
        self.motionState = MotionState(
            initialMouseLocation: NSEvent.mouseLocation,
            configuration: MotionConfiguration(followFeelMode: followFeelMode)
        )

        self.rendererView.updateAppearance(palette: palette, size: sizePreset)
        self.panel.contentView = rendererView

        self.rendererView.onDisplayLinkTick = { [weak self] timestamp in
            self?.handleActiveFrame(timestamp: timestamp)
        }
        self.eventMonitor.onEventsAvailable = { [weak self] in
            self?.handleIncomingTapEvents()
        }
        self.eventMonitor.onModeChange = { [weak self] mode in
            self?.onInteractionModeChange?(mode)
        }
        self.eventMonitor.onDiagnosticsChange = { [weak self] diagnostics in
            self?.onDiagnosticsChange?(diagnostics)
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true

        observeScreenChanges()
        _ = eventMonitor.startIfAuthorized()
        onDiagnosticsChange?(eventMonitor.diagnostics)
        motionState.snap(to: NSEvent.mouseLocation)
        applyPoseToPanelAndView(motionState.pose)

        if isVisible {
            panel.orderFrontRegardless()
            if !isPaused {
                enterDisplayLinkLoop(tier: .active)
            }
        }
    }

    func updateAppearance(palette: CatPaletteID, size: CatSizePreset) {
        rendererView.updateAppearance(palette: palette, size: size)
    }

    func setFollowFeelMode(_ mode: FollowFeelMode) {
        motionState.setFollowFeelMode(mode)
    }

    func setShowBones(_ enabled: Bool) {
        rendererView.setShowBones(enabled)
        if isVisible {
            rendererView.displayIfNeeded()
        }
    }

    func setPreviewAction(_ preview: ActionPreviewKind?) {
        motionState.setPreviewAction(preview)
        onPreviewActionChange?(motionState.previewAction)

        if preview != nil {
            if !isVisible {
                setVisible(true)
            }
            if isPaused {
                isPaused = false
            }
            enterDisplayLinkLoop(tier: .active)
            let pose = motionState.stepActive(mouseLocation: NSEvent.mouseLocation, deltaTime: 1.0 / 60.0)
            applyPoseToPanelAndView(pose)
        } else if isVisible && !isPaused {
            enterDisplayLinkLoop(tier: .active)
        }
    }

    func recheckPermission() -> GlobalInteractionMode {
        eventMonitor.recheckPermissionAndStart()
    }

    func requestInputMonitoringPermission() {
        eventMonitor.requestInputMonitoringPermission()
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
            enterDisplayLinkLoop(tier: .active)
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
            enterDisplayLinkLoop(tier: .active)
        }
    }

    func shutdown() {
        stopAllTimersAndDisplayLink()
        eventMonitor.stop()
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
        panel.orderOut(nil)
    }

    // MARK: - Frame & 3-Tier Power Scheduling

    private func handleIncomingTapEvents() {
        let events = eventMonitor.drainEvents()
        guard isVisible, !isPaused else {
            return
        }
        guard !events.isEmpty else { return }

        let previousTier = motionState.refreshTier
        if previousTier == .sleeping {
            let result = motionState.pollSleep(
                mouseLocation: NSEvent.mouseLocation,
                deltaTime: 0,
                events: events
            )
            if result.shouldWake {
                enterDisplayLinkLoop(tier: .active)
                let pose = motionState.stepActive(mouseLocation: NSEvent.mouseLocation, deltaTime: 1.0 / 60.0)
                applyPoseToPanelAndView(pose)
            }
        } else {
            motionState.enqueueInputEvents(events)
            if motionState.refreshTier == .active && previousTier != .active {
                enterDisplayLinkLoop(tier: .active)
                let pose = motionState.stepActive(mouseLocation: NSEvent.mouseLocation, deltaTime: 1.0 / 60.0)
                applyPoseToPanelAndView(pose)
            }
        }
    }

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

        let previousTier = motionState.refreshTier
        let pendingEvents = eventMonitor.drainEvents()
        let pose = motionState.stepActive(
            mouseLocation: NSEvent.mouseLocation,
            deltaTime: dt,
            events: pendingEvents
        )
        applyPoseToPanelAndView(pose)

        let newTier = motionState.refreshTier
        if newTier != previousTier {
            onRefreshTierChange?(newTier)
            switch newTier {
            case .active, .resting:
                rendererView.setDisplayLinkTier(newTier)
            case .sleeping:
                enterSleepPolling()
            }
        }
    }

    private func enterDisplayLinkLoop(tier: RefreshTier) {
        stopSleepTimer()
        lastActiveTimestamp = CACurrentMediaTime()
        onRefreshTierChange?(tier)
        rendererView.startDisplayLink(tier: tier)
    }

    private func enterSleepPolling() {
        rendererView.pauseDisplayLink()
        lastActiveTimestamp = nil
        lastSleepPollTimestamp = CACurrentMediaTime()

        guard sleepPollTimer == nil else { return }
        let timer = Timer(timeInterval: sleepPollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleSleepTimerTick()
            }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        sleepPollTimer = timer
    }

    private func handleSleepTimerTick() {
        guard isVisible, !isPaused else {
            stopAllTimersAndDisplayLink()
            return
        }

        let now = CACurrentMediaTime()
        let dt: TimeInterval
        if let last = lastSleepPollTimestamp {
            dt = max(0, now - last)
        } else {
            dt = sleepPollInterval
        }
        lastSleepPollTimestamp = now

        let pendingEvents = eventMonitor.drainEvents()
        let result = motionState.pollSleep(
            mouseLocation: NSEvent.mouseLocation,
            deltaTime: dt,
            events: pendingEvents
        )
        applyPoseToPanelAndView(motionState.pose)

        if result.shouldWake {
            enterDisplayLinkLoop(tier: .active)
            let pose = motionState.stepActive(mouseLocation: NSEvent.mouseLocation, deltaTime: 1.0 / 60.0)
            applyPoseToPanelAndView(pose)
        }
    }

    private func stopSleepTimer() {
        sleepPollTimer?.invalidate()
        sleepPollTimer = nil
        lastSleepPollTimestamp = nil
    }

    private func stopAllTimersAndDisplayLink() {
        stopSleepTimer()
        rendererView.stopDisplayLink()
        lastActiveTimestamp = nil
    }

    // MARK: - Subpixel-Preserving Panel Positioning

    private func applyPoseToPanelAndView(_ pose: CatPose) {
        let size = OverlayPanel.defaultSize
        let halfWidth = size.width * 0.5
        let halfHeight = size.height * 0.5

        // Round origin without clamping >= 0 so secondary displays with negative coordinates work seamlessly.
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
            enterDisplayLinkLoop(tier: .active)
        }
    }
}
