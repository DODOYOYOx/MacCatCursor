import AppKit
import CatCursorCore
import Observation

/// Central main-actor coordinator linking AppDelegate lifecycle, MenuBarExtra state,
/// appearance persistence, action previews, permission status, and the overlay manager.
@MainActor
@Observable
final class AppController {
    static let shared = AppController()

    private enum DefaultsKey {
        static let palette = "MacCatCursor.paletteID"
        static let sizePreset = "MacCatCursor.sizePreset"
        static let followFeel = "MacCatCursor.followFeelMode"
    }

    private(set) var isPaused = false
    private(set) var isVisible = true
    private(set) var showBones = false
    private(set) var refreshTier: RefreshTier = .active
    private(set) var interactionMode: GlobalInteractionMode = .basicFollow
    private(set) var monitorDiagnostics = GlobalMonitorDiagnostics()
    private(set) var previewAction: ActionPreviewKind?
    private(set) var selectedPalette: CatPaletteID
    private(set) var selectedSize: CatSizePreset
    private(set) var followFeelMode: FollowFeelMode

    private let overlayManager: OverlayPanelManager
    private var hasStarted = false

    private init() {
        let defaults = UserDefaults.standard
        let savedPalette = defaults.string(forKey: DefaultsKey.palette).flatMap(CatPaletteID.init(rawValue:)) ?? .obsidian
        let savedSize = defaults.string(forKey: DefaultsKey.sizePreset).flatMap(CatSizePreset.init(rawValue:)) ?? .medium
        let savedFollowFeel = defaults.string(forKey: DefaultsKey.followFeel).flatMap(FollowFeelMode.init(rawValue:)) ?? .spring

        self.selectedPalette = savedPalette
        self.selectedSize = savedSize
        self.followFeelMode = savedFollowFeel
        self.overlayManager = OverlayPanelManager(
            palette: savedPalette,
            sizePreset: savedSize,
            followFeelMode: savedFollowFeel
        )

        self.overlayManager.onRefreshTierChange = { [weak self] tier in
            self?.refreshTier = tier
        }
        self.overlayManager.onInteractionModeChange = { [weak self] mode in
            self?.interactionMode = mode
        }
        self.overlayManager.onDiagnosticsChange = { [weak self] diagnostics in
            self?.monitorDiagnostics = diagnostics
            self?.interactionMode = diagnostics.mode
        }
        self.overlayManager.onPreviewActionChange = { [weak self] preview in
            self?.previewAction = preview
        }
    }

    var statusText: String {
        if !isVisible {
            return "状态：已隐藏（\(interactionMode.displayName)）"
        }
        if let previewAction {
            return "状态：预览「\(previewAction.displayName)」"
        }
        if isPaused {
            return "状态：已暂停（\(interactionMode.displayName)）"
        }
        switch refreshTier {
        case .active:
            return "状态：活跃互动（\(interactionMode.displayName)）"
        case .resting:
            return "状态：轻度休眠（\(interactionMode.displayName)）"
        case .sleeping:
            return "状态：趴睡省电（\(interactionMode.displayName)）"
        }
    }

    var isFullInteractive: Bool {
        interactionMode == .fullInteractive
    }

    var modeDiagnosticText: String {
        monitorDiagnostics.modeSummaryText
    }

    var tapStatusDiagnosticText: String {
        monitorDiagnostics.tapStatusSummaryText
    }

    var lastEventDiagnosticText: String {
        monitorDiagnostics.lastEventSummaryText
    }

    var recentActionsDiagnosticText: String? {
        guard monitorDiagnostics.recentActionLabels.count > 1 else { return nil }
        return "最近动作：\(monitorDiagnostics.recentActionLabels.joined(separator: " · "))"
    }

    var failureReasonDiagnosticText: String? {
        monitorDiagnostics.lastFailureReason
    }

    var crossCheckDiagnosticText: String? {
        monitorDiagnostics.nseventCrossCheckStatus
    }

    var needsRelaunchHint: Bool {
        monitorDiagnostics.needsRelaunchHint
    }

    func startOverlayIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        overlayManager.start()
    }

    func togglePause() {
        if previewAction != nil {
            overlayManager.setPreviewAction(nil)
        }
        isPaused.toggle()
        overlayManager.setPaused(isPaused)
    }

    func toggleVisibility() {
        isVisible.toggle()
        overlayManager.setVisible(isVisible)
    }

    func selectPreviewAction(_ action: ActionPreviewKind?) {
        if action != nil {
            isPaused = false
            isVisible = true
        }
        overlayManager.setPreviewAction(action)
    }

    func selectPalette(_ palette: CatPaletteID) {
        selectedPalette = palette
        UserDefaults.standard.set(palette.rawValue, forKey: DefaultsKey.palette)
        overlayManager.updateAppearance(palette: selectedPalette, size: selectedSize)
    }

    func selectSize(_ size: CatSizePreset) {
        selectedSize = size
        UserDefaults.standard.set(size.rawValue, forKey: DefaultsKey.sizePreset)
        overlayManager.updateAppearance(palette: selectedPalette, size: selectedSize)
    }

    func selectFollowFeel(_ mode: FollowFeelMode) {
        followFeelMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: DefaultsKey.followFeel)
        overlayManager.setFollowFeelMode(mode)
    }

    func setShowBones(_ enabled: Bool) {
        showBones = enabled
        overlayManager.setShowBones(enabled)
    }

    func toggleShowBones() {
        setShowBones(!showBones)
    }

    func requestInputMonitoringPermission() {
        overlayManager.requestInputMonitoringPermission()
    }

    func recheckPermission() {
        _ = overlayManager.recheckPermission()
    }

    func shutdown() {
        overlayManager.shutdown()
    }

    func quitApplication() {
        shutdown()
        NSApplication.shared.terminate(nil)
    }
}
