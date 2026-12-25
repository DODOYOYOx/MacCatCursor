import AppKit
import CatCursorCore
import Observation

/// Central main-actor coordinator linking AppDelegate lifecycle, MenuBarExtra state,
/// and the zero-permission transparent overlay manager.
@MainActor
@Observable
final class AppController {
    static let shared = AppController()

    private(set) var isPaused = false
    private(set) var isVisible = true
    private(set) var activityMode: MotionActivityMode = .active

    private let overlayManager: OverlayPanelManager
    private var hasStarted = false

    private init() {
        self.overlayManager = OverlayPanelManager()
        self.overlayManager.onActivityModeChange = { [weak self] mode in
            self?.activityMode = mode
        }
    }

    var statusText: String {
        if !isVisible {
            return "状态：已隐藏"
        }
        if isPaused {
            return "状态：已暂停"
        }
        switch activityMode {
        case .active:
            return "状态：跟随中"
        case .idle:
            return "状态：节能待机"
        }
    }

    func startOverlayIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        overlayManager.start()
    }

    func togglePause() {
        isPaused.toggle()
        overlayManager.setPaused(isPaused)
    }

    func toggleVisibility() {
        isVisible.toggle()
        overlayManager.setVisible(isVisible)
    }

    func shutdown() {
        overlayManager.shutdown()
    }

    func quitApplication() {
        shutdown()
        NSApplication.shared.terminate(nil)
    }
}
