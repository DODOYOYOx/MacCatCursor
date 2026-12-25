import AppKit

/// Ensures the process runs strictly as a background accessory (no Dock icon)
/// and initializes the overlay immediately at launch without waiting for MenuBarExtra interaction.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppController.shared.startOverlayIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppController.shared.shutdown()
    }
}
