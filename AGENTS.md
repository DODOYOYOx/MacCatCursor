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
    ./scripts/bundle-app.sh                              # 默认 release（ad-hoc 签名并验签）
    IDENTITY="MacCatCursor Dev" ./scripts/bundle-app.sh  # 固定本地证书签名（保留 TCC 权限）
    open dist/MacCatCursor.app
    ```
- **依赖策略**：
  - 纯原生 **Swift + AppKit + SwiftUI (`MenuBarExtra`) + CoreGraphics (`CGContext`) + Accelerate (`vImage`) + QuartzCore (`CADisplayLink`)**。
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
  - Xcode 工具链内置 `xcrun swift-format`（等价于 `swift format`，实测版本 `6.4.4`）；注意其默认规则为 2 空格缩进（本仓库采用 Swift/Xcode 通用的 4 空格缩进，暂未添加 `.swift-format` 配置文件）。
  - 本仓库现阶段的静态检查以 **Swift 6 严格并发模式（`.swiftLanguageMode(.v6)`）下的 `swift build` / `swift build -c release` 零报错、零 warning** 与 `swift test` 全量通过为准。

## 3. 代码风格、目录约定与禁区

- **代码风格与并发约定**：
  - 所有 Swift 6 并发边界必须显式清晰：UI / AppKit / 渲染 / 监听管理器（`AppController`、`AppDelegate`、`OverlayPanel`、`OverlayPanelManager`、`CatRendererView`、`GlobalEventMonitor`）统一标注 `@MainActor`；`CGEventTap` C 回调仅通过 `OSAllocatedUnfairLock` 保护的 `Sendable` 队列入队，禁止在回调内阻塞或操作 UI；纯状态与数学模型（`CatCursorCore`）保持 `Sendable` 且不依赖 AppKit。
  - 命名遵循 Swift API Design Guidelines（类型 `UpperCamelCase`，属性与方法 `lowerCamelCase`），使用 `Swift Testing`（`import Testing`）编写核心逻辑测试。
  - CoreGraphics 绘制在 `CGContext` 中保持坐标系清晰、复用预分配缓冲并避免每帧临时堆分配。
- **目录结构与职责边界**：
  - `Package.swift`：定义 `CatCursorCore`、`MacCatCursor`、`CatCursorCoreTests` 三个 target（均启用 Swift 6 语言模式）。
  - `Sources/CatCursorCore/Math3D.swift`：右手局部 3D 向量、`23°` 俯视正交投影、最短角差插值、2-Bone 解析 IK 及全边界安全数学函数。
  - `Sources/CatCursorCore/MetaballSmoothing.swift`：纯原生 `Accelerate.vImage` 紧致 ROI 离屏融球平滑与双阈值抗锯齿重建管线（预分配 `rawAlpha` / `blurScratch` / `smoothedAlpha` / `bodyMask` / `stickerMask` / `rimMask` 缓冲零每帧堆分配、`3.2–4.0pt` Soft Union 卷积消除凹角折角、256 字节 smoothstep LUT 重建锐利主体与 `#F6F6F3` 暖白贴纸边界）。
  - `Sources/CatCursorCore/CatAppearance.swift`：4 套原创哑光贴纸配色方案（曜石黑 Obsidian 默认首位且为纯正炭黑 `#09090B` / `#040405` + `#EAB73C` 暖金大眼 + `#3F3F44` 细弧、暖橘虎斑、三花布偶、烟灰蓝猫，统一 `#F6F6F3` 暖白贴纸边）与 3 档尺寸预设（小 `1.20×` / 中 `1.55×` / 大 `1.85×`，贴纸边 `2.50pt / 2.90pt / 3.30pt`）。
  - `Sources/CatCursorCore/CatSkeleton.swift`：挺拔猫科 3D 骨架（舒展躯干与腹下负空间、抬高颈部、高耸尖耳、先水平后伸再高翘 `J` 形 10 段 2.5:1 锥形尾巴、3 段猫科 Z 字折线四肢、3D 球面切平面眼睛法线/切向量）、非对称 42%/58% 猫科步态曲线、蓄力回弹拍爪曲线、体积守恒挤压拉伸、耳朵微颤与 17 态（16 标准动作组 + `dragPounce`）姿态构建。
  - `Sources/CatCursorCore/DragYarnGeometry.swift`：纯数学、可单测的弹性毛线拖拽几何求解器（`DragYarnState` + `DragYarnGeometry`），解算前爪中点至鼠标热点的 `15pt` 回退目标或预览虚拟毛线球目标、随松紧度动态下垂的二次贝塞尔控制点及 `320×320pt` 安全内边距 `16pt` 限幅。
  - `Sources/CatCursorCore/MotionState.swift`：解析临界阻尼弹簧追随（`FollowFeelMode.spring` 默认 `ω = 11.5 / dragPounce 13.5 rad/s` + `< 0.35pt & < 3.0 pt/s` 归零收敛，支持与 `.exponential` 轻量指数实时切换）、双阈值迟滞步态、0.5s X 轴速度过零率（ZCR）摇晃判定（过滤 `|vx| < 60 pt/s` 与 `< 14pt` 单段微抖，`>= 6` 触发 `dizzy`、`3..<6` 触发 `purr`）、头→颈→胸→骨盆级联相位延迟（~0.04s/0.06s/0.11s）、启停俯仰过冲与尾巴余波衰减、`1s sit → 1.8s waitThinking → 0.75s lieDown → sleep` 静止演化、`0.65s wakeUp` 唤醒伸展过渡、`1.8s stretch` 伸懒腰、点击短队列、滚轮毛球翻滚、拖拽扑伸（`dragPounce`）与 `0.25s` 毛线平滑淡出、喵叫（`meow`）、两段式 Spin and Fall（`dizzy`）、原地转圈 Purr and Turn（`purr`）、完整 17 项动作预览及三级动态节能状态机。
  - `Sources/MacCatCursor/App/`：`MacCatCursorApp.swift`（`MenuBarExtra` 含状态/权限引导/17 项动作预览/4 套配色与尺寸切换/跟随手感切换/「显示骨骼（Show bones）」开关）、`AppDelegate.swift`、`AppController.swift`（含 `UserDefaults` 持久化配色、尺寸与跟随手感，新装默认曜石黑与柔和弹簧，`showBones` 默认 `false`）。
  - `Sources/MacCatCursor/Input/GlobalEventMonitor.swift`：只读 `CGEventTap`（`.listenOnly`），支持点击/滚轮/拖拽扑伸，并可选尝试监听 `systemDefined` 音量键触发 `meow`（不支持时自动回退核心鼠标/滚轮掩码）；启动先用 `CGPreflightListenEventAccess()` 检测，未授权限时不弹窗并优雅降级至「基础跟随模式」。
  - `Sources/MacCatCursor/Overlay/`：`OverlayPanel.swift`（固定 `320×320pt` 无边框非激活置顶点击穿透 `NSPanel`）、`OverlayPanelManager.swift`（浮层平移与亚像素偏移拆分、多屏负坐标兼容、屏幕参数变更监听、三级 `CADisplayLink` / 睡眠 `Timer` 调度、`showBones` 即时重绘）。
  - `Sources/MacCatCursor/Rendering/CatRendererView.swift`：`NSView` 透明视图，托管 macOS 14+ `CADisplayLink` 弱引用代理、预分配渲染缓冲、调用 `MetaballSilhouetteFilter` 裁切五层无内缝融合 CoreGraphics 哑光贴纸绘制（36% 地面参考基线、7 层叠印柔影、`stickerMask` 收敛精致 `#F6F6F3` 暖白贴纸边、`bodyMask` 内 100% 实心主色与零溢出斑纹、克制 `>= 1px` 遮挡弧、3D 球面切平面投影侧颜可见大圆眼、全特效 `#F6F6F3` 描边、`Drag yarn` 珊瑚红毛线曲线与毛线球，及 Layer 6 零离屏缓冲彩色骨骼调试覆盖层）。
  - `Tests/CatCursorCoreTests/MotionStateTests.swift`：`CatCursorCore` 单元测试套件。
  - `Resources/Info.plist` & `scripts/bundle-app.sh`：`.app` 打包配置（`LSUIElement = true`、`com.maccatcursor.app`）与支持固定签名 `IDENTITY` 及 `codesign --verify` 的构建脚本。
- **明确禁区**：
  - 禁止引入 Electron、Tauri 或任何第三方重型依赖；
  - **严禁调用隐藏系统光标的 API**（如 `CGDisplayHideCursor`）；
  - 未授权权限时禁止在启动阶段无条件弹窗阻断运行，必须保持「基础跟随模式」可用；
  - 禁止将浮层窗口改为全屏透明大窗口（必须保持固定小尺寸 `320×320pt` 透明面板随小猫位置居中平移）；
  - `Resources/Info.plist` 中的 Bundle ID（`com.maccatcursor.app`）不要随意改动；
  - 代码实现与贴纸风小猫角色形象必须保持完全原创自研。

## 4. 提交、PR 标题格式与合并前检查

- **提交与 PR 标题格式**：
  - 采用 Conventional Commits：`feat:`、`fix:`、`docs:`、`refactor:`、`test:`、`chore:`，标题简短明确。
- **合并前必跑检查清单**：
  1. `swift build` 与 `swift build -c release` 通过且无新增 warning；
  2. `swift test` 全量通过；
  3. 代码审计确认未调用任何隐藏系统光标 API，零第三方依赖，且启动无意外权限弹窗；
  4. 运行 `./scripts/bundle-app.sh` 验证 `dist/MacCatCursor.app` 打包、验签正常且 `LSUIElement = true`；
  5. 确认 `git status` 洁净（`dist/`、`.build/` 已被 `.gitignore` 忽略），且相关行为变更已同步更新至 `README.md` / `AGENTS.md`。
