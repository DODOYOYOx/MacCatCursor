# MacCatCursor

纯原生 macOS 桌面贴纸小猫光标伴侣（Phase 1 MVP：零权限透明置顶浮层骨架）。

## 特性（Phase 1 MVP）

- **零权限运行**：仅通过 `NSEvent.mouseLocation` 获取全局光标位置，不申请辅助功能 / 输入监控等 TCC 权限，不隐藏系统光标。
- **纯原生技术栈**：Swift 6 + AppKit（无边框非激活置顶透明 `NSPanel`）+ SwiftUI `MenuBarExtra` + CoreGraphics（`CGContext` 程序化绘制原创贴纸风小猫）+ `CADisplayLink`，零第三方依赖。
- **亚像素跟随与多屏兼容**：固定 `320×320pt` 透明浮层跟随小猫居中平移，保留亚像素偏移消除抖动，完整支持多显示器及负坐标空间，响应屏幕参数变化。
- **自动节能待机**：光标静止且小猫收敛、非眨眼状态超过 `0.5s` 后自动暂停 `CADisplayLink` 并切换至低频轻量轮询；光标移动或眨眼到期立即唤醒。
- **后台常驻无 Dock 图标**：通过 `LSUIElement = true` 与 `NSApp.setActivationPolicy(.accessory)` 确保无 Dock 图标，菜单栏提供暂停/恢复跟随、隐藏/显示浮层及退出操作。

## 目录结构

```text
.
├── Package.swift
├── README.md
├── AGENTS.md
├── Resources/
│   └── Info.plist
├── scripts/
│   └── bundle-app.sh
├── Sources/
│   ├── CatCursorCore/
│   │   └── MotionState.swift
│   └── MacCatCursor/
│       ├── App/
│       │   ├── AppController.swift
│       │   ├── AppDelegate.swift
│       │   └── MacCatCursorApp.swift
│       ├── Overlay/
│       │   ├── OverlayPanel.swift
│       │   └── OverlayPanelManager.swift
│       └── Rendering/
│           └── CatRendererView.swift
└── Tests/
    └── CatCursorCoreTests/
        └── MotionStateTests.swift
```

## 运行、测试与打包

环境要求：`macOS 14.0+`、Xcode / Swift 6 工具链。

### 1. 直接运行（命令行开发调试）

```bash
swift run
```

> 运行后不会出现 Dock 图标，菜单栏右上角会出现小猫图标（`MacCatCursor`），桌面立即出现跟随光标的贴纸小猫。

### 2. 运行构建与单元测试

```bash
swift build
swift test
```

### 3. 打包为 `.app` 并启动

```bash
./scripts/bundle-app.sh          # 默认构建 release 并输出 dist/MacCatCursor.app
# 或 ./scripts/bundle-app.sh debug

open dist/MacCatCursor.app
```
