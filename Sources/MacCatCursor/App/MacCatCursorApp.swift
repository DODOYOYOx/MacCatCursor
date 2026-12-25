import SwiftUI

@main
struct MacCatCursorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var controller = AppController.shared

    var body: some Scene {
        MenuBarExtra {
            Text(controller.statusText)
                .foregroundStyle(.secondary)

            Divider()

            Button(controller.isPaused ? "恢复跟随" : "暂停跟随") {
                controller.togglePause()
            }
            .disabled(!controller.isVisible)

            Button(controller.isVisible ? "隐藏浮层" : "显示浮层") {
                controller.toggleVisibility()
            }

            Divider()

            Button("退出 MacCatCursor") {
                controller.quitApplication()
            }
            .keyboardShortcut("q")
        } label: {
            Label("MacCatCursor", systemImage: "cat.fill")
        }
    }
}
