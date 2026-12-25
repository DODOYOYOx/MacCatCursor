# MacCatCursor

纯原生 macOS 桌面立体贴纸小猫光标伴侣（Phase 2：俯视 3D 程序化立体骨架渲染 + 只读 `CGEventTap` 全局交互状态机 + 固定签名与优雅降级）。

## 核心特性（Phase 2）

- **23° 俯视正交 3D 立体骨架**：
  - 右手法则局部 3D 空间（地面 `(X, Y)`、`+Z` 离地高度），按 `viewDepth` 画家算法排序；
  - 完整 360° 任意朝向自然转身，头部领先躯干偏转，支持双耳正反面可见性判断与面部五官背面剔除（背对用户隐藏五官露出后脑花纹，侧身展示单侧轮廓与远侧遮挡）；
  - 4 条基于余弦定理的 **2-Bone 解析 IK 腿**，支持漫步对角步态、飞奔腾空步态、坐下收拢、趴睡蜷缩与拍爪挥出；
  - **10 段连续物理尾巴**，具备移动惯性拖尾、姿态曲线吸引、段长约束与防穿地约束（`z >= tailRadius`）。
- **五层无内缝融合 CoreGraphics 立体贴纸渲染（零高频分配）**：
  1. `CGGradient` 径向渐变羽化地面柔影与爪部微接触柔影（`z = 0`）；
  2. 整体无缝白色贴纸外轮廓（及 `<= 0.7pt` 外缘柔和过渡）；
  3. `beginTransparencyLayer` + `.sourceAtop` 零描边融合主体（10 节点光滑脊柱 + 28 节点连续变宽尾巴丝带 + 远侧景深压暗 + 裁切花纹 + 全局统一光影）；
  4. 克制局部开放结构/轮廓高光弧线（无封闭圆环）；
  5. 干净 3D 五官（含烟灰蓝琥珀金眼、5 种表情）与轻情绪粒子特效（睡觉 `zZz`、呼噜爱心、晕倒 3D 旋转星星、拍爪星芒）。
- **丰富交互状态机 & 三级动态节能**：
  - `idle ↔ walk ↔ run` 双阈值迟滞防抖；
  - 静止约 `1.0s` 坐下（`sit`）→ 约 `3.0s` 趴下（`lieDown`）→ 睡眠（`sleep`）；
  - 左/右/中键点击触发左/右/双爪拍（短队列防连点丢失），滚轮累计触发 360° 翻滚（`roll`）；
  - 靠近轻柔往返触发呼噜轻抚（`purr`），高频剧烈狂晃触发晕倒（`dizzy`）——**轻抚与晕倒在基础跟随模式下同样可用**；
  - 三级动态降频：活跃（60fps+）→ 轻度休眠（~24fps）→ 趴睡省电（暂停 `CADisplayLink` + 低频轻量轮询），任意移动或 `CGEventTap` 事件立即唤醒。
- **零侵入安全红线**：
  - 严禁隐藏系统光标；固定 `320×320pt` 透明无边框非激活点击穿透 `NSPanel`；纯原生零第三方依赖；
  - 只读 `CGEventTap`（`.listenOnly`），未授权限时不弹扰民弹窗，自动降级为「基础跟随模式」，并在菜单栏提供权限引导与实时重检。
- **菜单栏控制与个性化**：
  - 实时切换「动作预览」（漫步多角度转圈、奔跑、坐下、趴睡、左/右/双爪拍、打滚、呼噜、晕倒）；
  - 3 套原创配色（奶杏橘猫、三花布偶、烟灰蓝猫）与 3 档尺寸（小 / 中 / 大），`UserDefaults` 持久化。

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
│   │   ├── CatAppearance.swift    # 原创配色与尺寸预设
│   │   ├── CatSkeleton.swift      # 3D 骨架、10 段物理尾巴与姿态构建
│   │   ├── Math3D.swift           # 3D 向量、23° 正交投影、2-Bone 解析 IK 与安全数学
│   │   └── MotionState.swift      # 全局交互状态机、手势识别、动作预览与三级节能
│   └── MacCatCursor/
│       ├── App/
│       │   ├── AppController.swift
│       │   ├── AppDelegate.swift
│       │   └── MacCatCursorApp.swift
│       ├── Input/
│       │   └── GlobalEventMonitor.swift  # 只读 CGEventTap 与权限降级桥接
│       ├── Overlay/
│       │   ├── OverlayPanel.swift
│       │   └── OverlayPanelManager.swift
│       └── Rendering/
│           └── CatRendererView.swift     # 预分配缓冲四层 CoreGraphics 立体贴纸渲染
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

> 运行后无 Dock 图标，右上角菜单栏出现 `MacCatCursor` 图标。可在菜单栏直接体验「动作预览」「外观配色」「小猫尺寸」及权限引导。

### 2. 运行构建与单元测试

```bash
swift build
swift build -c release
swift test
```

### 3. 打包与固定签名（避免重编后 TCC 权限失效）

默认 ad-hoc 签名打包（无需本地证书，但每次重新构建会变更 CDHash）：

```bash
./scripts/bundle-app.sh          # 默认 release；传 debug 可打调试包
open dist/MacCatCursor.app
```

使用固定本地代码签名证书（推荐，用于保持 macOS「输入监控」TCC 权限持久生效）：

1. 打开「钥匙串访问（Keychain Access）」→ 菜单栏「证书助理」→「创建证书…」；
2. 名称填写 `MacCatCursor Dev`，身份类型选「自签名根证书」，证书类型选「代码签名（Code Signing）」；
3. 指定 `IDENTITY` 环境变量打包并自动验签：

```bash
IDENTITY="MacCatCursor Dev" ./scripts/bundle-app.sh
open dist/MacCatCursor.app
```

### 4. 权限降级说明

- 应用不会在启动时强制弹窗请求隐私权限；若未授予「系统设置 → 隐私与安全性 → 输入监控」权限，将自动以**基础跟随模式**运行（仍支持 3D 跟随、坐睡演化、轻抚呼噜、狂晃晕倒及全部菜单栏动作预览）。
- 如需开启全局点击拍爪与滚轮打滚，在菜单栏点击「申请输入监控权限…」，授权后点击「重新检测权限」即可热切换为**完整互动模式**。
