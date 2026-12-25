# AGENTS.md

本文件面向在本仓库工作的 Coding Agent 与开发者，基于 [AGENTS.md 规范](https://github.com/agentsmd/agents.md) 编写，所有命令与路径均已在当前仓库实测验证。

## 1. 开发环境与依赖

- **系统与工具链**：
  - 最低支持系统版本：`macOS 14.0+`（`.macOS(.v14)`）
  - 本机已验证环境：`macOS 27.0 (26A428)` / `Xcode 27.3` / `Swift 6.4.4 (arm64)`
- **启动开发环境与运行 App**：
  - SwiftPM 直接启动（无 Dock 图标，立即挂载透明浮层与菜单栏）：
    ```bash
    swift run
    ```
  - 打包 `.app` 并启动（输出至 `dist/MacCatCursor.app`，附带 `Resources/Info.plist`）：
    ```bash
    ./scripts/bundle-app.sh        # 默认 release；传 debug 可打调试包
    open dist/MacCatCursor.app
    ```
- **依赖策略**：
  - 纯原生 **Swift + AppKit + SwiftUI (`MenuBarExtra`) + CoreGraphics (`CGContext`) + QuartzCore (`CADisplayLink`)**。
  - **零第三方依赖**：禁止引入 Electron、Tauri 或任何第三方包；如未来确需新增依赖，必须先与维护者确认。

## 2. 构建、测试与检查命令

- **构建**：
  ```bash
  swift build
  swift build -c release
  ```
- **单元测试**（对应 `Tests/CatCursorCoreTests`）：
  ```bash
  swift test
  ```
- **代码检查与格式化（本机实测状态）**：
  - 本机未安装 `swiftlint`（`which swiftlint` 无结果）及独立 `swift-format`（`which swift-format` 无结果）。
  - Xcode 工具链内置 `xcrun swift-format`（等价于 `swift format`，实测版本 `6.4.4`，位于 `/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-format`）；注意其默认规则为 2 空格缩进（本仓库采用 Swift/Xcode 通用的 4 空格缩进，暂未添加 `.swift-format` 配置文件）。
  - 因此本仓库现阶段的静态检查以 **Swift 6 严格并发模式（`.swiftLanguageMode(.v6)`）下的 `swift build` 零报错、零 warning** 与 `swift test` 全量通过为准。

## 3. 代码风格、目录约定与禁区

- **代码风格与并发约定**：
  - 所有 Swift 6 并发边界必须显式清晰：UI / AppKit / 渲染类型（`AppController`、`AppDelegate`、`OverlayPanel`、`OverlayPanelManager`、`CatRendererView`）统一标注 `@MainActor`；纯状态与数学模型（`CatCursorCore`）保持 `Sendable` 且不依赖 AppKit。
  - 命名遵循 Swift API Design Guidelines（类型 `UpperCamelCase`，属性与方法 `lowerCamelCase`），使用 `Swift Testing`（`import Testing`）编写核心逻辑测试。
  - CoreGraphics 绘制在 `CGContext` 中保持坐标系清晰、避免每帧分配多余对象。
- **目录结构与职责边界**：
  - `Package.swift`：定义 `CatCursorCore`、`MacCatCursor`、`CatCursorCoreTests` 三个 target（均启用 Swift 6 语言模式）。
  - `Sources/CatCursorCore/MotionState.swift`：帧率无关指数衰减跟随、朝向与头倾角计算、随机眨眼状态机、静止 `0.5s` 自动节能待机与唤醒逻辑（纯逻辑，不依赖 AppKit）。
  - `Sources/MacCatCursor/App/`：`MacCatCursorApp.swift`（`MenuBarExtra` 入口）、`AppDelegate.swift`（设置 `.accessory` 策略并立即启动浮层）、`AppController.swift`（`@MainActor @Observable` 状态协调）。
  - `Sources/MacCatCursor/Overlay/`：`OverlayPanel.swift`（`320×320pt` 无边框非激活置顶点击穿透 `NSPanel`）、`OverlayPanelManager.swift`（浮层平移与亚像素偏移拆分、多屏负坐标兼容、屏幕参数变更监听、`CADisplayLink` 与低频 `Timer` 节能切换）。
  - `Sources/MacCatCursor/Rendering/CatRendererView.swift`：`NSView` 透明视图，托管 macOS 14+ `displayLink(target:selector:)` 弱引用代理及纯 `CGContext` 原创贴纸风小猫绘制。
  - `Tests/CatCursorCoreTests/MotionStateTests.swift`：`MotionState` 单元测试。
  - `Resources/Info.plist` & `scripts/bundle-app.sh`：`.app` 打包配置（`LSUIElement = true`）与构建脚本。
- **明确禁区**：
  - 禁止引入 Electron、Tauri 或任何第三方重型依赖；
  - 未经明确授权进入下一阶段前，禁止新增 TCC 权限申请（如辅助功能 `AXIsProcessTrusted`、输入监控 `CGEvent.tapCreate`）或调用隐藏系统光标的 API（如 `CGDisplayHideCursor`）；
  - 禁止将浮层窗口改为全屏透明大窗口（必须保持固定小尺寸 `320×320pt` 透明面板随小猫位置居中平移）；
  - `Resources/Info.plist` 中的 Bundle ID（`com.maccatcursor.app`）与打包签名配置一旦确定不要随意改动；
  - 代码实现与贴纸风小猫角色形象必须保持完全原创自研。

## 4. 提交、PR 标题格式与合并前检查

- **提交与 PR 标题格式**：
  - 采用 Conventional Commits：`feat:`、`fix:`、`docs:`、`refactor:`、`test:`、`chore:`，标题简短明确（例如 `feat: bootstrap Phase 1 transparent cat overlay MVP`、`docs: add AGENTS.md`）。
- **合并前必跑检查清单**：
  1. `swift build` 与 `swift build -c release` 通过且无新增 warning；
  2. `swift test` 全量通过；
  3. 确认未调用任何需要 TCC 权限或隐藏系统光标的 API，且无意外权限弹窗；
  4. 运行 `./scripts/bundle-app.sh` 验证 `dist/MacCatCursor.app` 打包正常且 `LSUIElement = true`；
  5. 确认 `git status` 洁净（`dist/`、`.build/` 已被 `.gitignore` 忽略），且相关行为变更已同步更新至 `README.md` / `AGENTS.md`。
