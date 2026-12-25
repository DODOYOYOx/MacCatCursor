import CatCursorCore
import SwiftUI

@main
struct MacCatCursorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var controller = AppController.shared

    var body: some Scene {
        MenuBarExtra {
            Text(controller.modeDiagnosticText)

            Text(controller.tapStatusDiagnosticText)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(controller.lastEventDiagnosticText)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let recentActions = controller.recentActionsDiagnosticText {
                Text(recentActions)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let failureReason = controller.failureReasonDiagnosticText {
                Text("原因：\(failureReason)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let crossCheck = controller.crossCheckDiagnosticText {
                Text(crossCheck)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(controller.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let previewAction = controller.previewAction {
                Divider()

                Text("预览锁定中：真实鼠标动作已暂停")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("停止预览「\(previewAction.displayName)」（恢复鼠标互动）") {
                    controller.selectPreviewAction(nil)
                }
            }

            if !controller.isFullInteractive {
                Divider()

                if controller.needsRelaunchHint {
                    Text("若已在「系统设置 → 隐私与安全性 → 输入监控」勾选仍未生效，macOS 需退出并重开应用；重编请用固定签名。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("当前无输入监控权限，仅开启基础跟随与轻抚/晕倒手势；源码重编建议用 IDENTITY=\"MacCatCursor Dev\" 固定签名。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button("申请权限 / 打开输入监控设置…") {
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
