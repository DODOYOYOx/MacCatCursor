import CatCursorCore
import SwiftUI

@main
struct MacCatCursorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var controller = AppController.shared

    var body: some Scene {
        MenuBarExtra {
            Text(controller.statusText)
                .foregroundStyle(.secondary)

            if !controller.isFullInteractive {
                Text("当前无输入监控权限，仅开启基础跟随与轻抚/晕倒手势")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("申请输入监控权限…") {
                    controller.requestInputMonitoringPermission()
                }
            }

            Button("重新检测权限") {
                controller.recheckPermission()
            }

            Divider()

            Button(controller.isPaused ? "恢复跟随" : "暂停跟随") {
                controller.togglePause()
            }
            .disabled(!controller.isVisible)

            Button(controller.isVisible ? "隐藏浮层" : "显示浮层") {
                controller.toggleVisibility()
            }

            Divider()

            Menu("动作预览") {
                ForEach(ActionPreviewKind.allCases) { action in
                    Button {
                        controller.selectPreviewAction(action)
                    } label: {
                        if controller.previewAction == action {
                            Label(action.displayName, systemImage: "checkmark")
                        } else {
                            Text(action.displayName)
                        }
                    }
                }

                Divider()

                Button("停止预览（恢复跟随）") {
                    controller.selectPreviewAction(nil)
                }
                .disabled(controller.previewAction == nil)
            }

            Menu("外观配色") {
                ForEach(CatPaletteID.allCases) { palette in
                    Button {
                        controller.selectPalette(palette)
                    } label: {
                        if controller.selectedPalette == palette {
                            Label(palette.displayName, systemImage: "checkmark")
                        } else {
                            Text(palette.displayName)
                        }
                    }
                }
            }

            Menu("小猫尺寸") {
                ForEach(CatSizePreset.allCases) { size in
                    Button {
                        controller.selectSize(size)
                    } label: {
                        if controller.selectedSize == size {
                            Label(size.displayName, systemImage: "checkmark")
                        } else {
                            Text(size.displayName)
                        }
                    }
                }
            }

            Menu("跟随手感") {
                ForEach(FollowFeelMode.allCases) { mode in
                    Button {
                        controller.selectFollowFeel(mode)
                    } label: {
                        if controller.followFeelMode == mode {
                            Label(mode.displayName, systemImage: "checkmark")
                        } else {
                            Text(mode.displayName)
                        }
                    }
                }
            }

            Toggle(
                "显示骨骼（Show bones）",
                isOn: Binding(
                    get: { controller.showBones },
                    set: { controller.setShowBones($0) }
                )
            )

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
