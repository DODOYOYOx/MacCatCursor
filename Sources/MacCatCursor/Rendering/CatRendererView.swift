import AppKit
import CatCursorCore
import CoreText
import QuartzCore

@MainActor
private final class DisplayLinkProxy: NSObject {
    weak var owner: CatRendererView?

    init(owner: CatRendererView) {
        self.owner = owner
    }

    @objc func handleDisplayLink(_ displayLink: CADisplayLink) {
        owner?.handleDisplayLinkTick(displayLink)
    }
}

/// Pre-resolved `CGColor` and typography cache updated only when `CatPaletteID` changes
/// so zero `CGColor` or `CTFont` allocations occur per frame.
private struct ResolvedCGPalette {
    let whisker: CGColor
    let stickerBorder: CGColor
    let sparkleWhite: CGColor
    let heartPink: CGColor
    let starGold: CGColor
    let sleepGray: CGColor
    let shadowLayerColor: CGColor
    let bubbleInk: CGColor
    let spinnerDotBase: CGColor
    let yarnCoral: CGColor
    let yarnCoralShade: CGColor
    let yarnCoralHighlight: CGColor
    let boneSpine: CGColor
    let boneEar: CGColor
    let boneFrontLimb: CGColor
    let boneBackLimb: CGColor
    let boneTail: CGColor
    let boneEyeNormal: CGColor

    init(_ id: CatPaletteID) {
        let p = id.colors
        self.whisker = Self.cg(p.whisker)
        self.stickerBorder = Self.cg(p.stickerBorder)
        self.sparkleWhite = CGColor(red: 1.0, green: 0.995, blue: 0.97, alpha: 0.96)
        self.heartPink = CGColor(red: 0.96, green: 0.42, blue: 0.54, alpha: 1.0)
        self.starGold = CGColor(red: 0.98, green: 0.74, blue: 0.18, alpha: 1.0)
        self.sleepGray = CGColor(red: 0.44, green: 0.47, blue: 0.53, alpha: 1.0)
        // 8-layer stacked translucent ground shadow (~0.0215/layer -> max ~16% cumulative alpha)
        self.shadowLayerColor = CGColor(red: 0.03, green: 0.03, blue: 0.035, alpha: 1.0)
        self.bubbleInk = CGColor(red: 0.14, green: 0.15, blue: 0.19, alpha: 1.0)
        self.spinnerDotBase = id == .obsidian
            ? CGColor(red: 56.0 / 255.0, green: 56.0 / 255.0, blue: 59.0 / 255.0, alpha: 1.0)
            : CGColor(red: 0.28, green: 0.31, blue: 0.38, alpha: 1.0)
        self.yarnCoral = CGColor(red: 232.0 / 255.0, green: 93.0 / 255.0, blue: 90.0 / 255.0, alpha: 1.0)
        self.yarnCoralShade = CGColor(red: 185.0 / 255.0, green: 61.0 / 255.0, blue: 59.0 / 255.0, alpha: 1.0)
        self.yarnCoralHighlight = CGColor(red: 248.0 / 255.0, green: 173.0 / 255.0, blue: 170.0 / 255.0, alpha: 0.92)
        self.boneSpine = CGColor(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0, alpha: 1.0)     // #38BDF8
        self.boneEar = CGColor(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0, alpha: 1.0)       // #34D399
        self.boneFrontLimb = CGColor(red: 251.0 / 255.0, green: 146.0 / 255.0, blue: 60.0 / 255.0, alpha: 1.0) // #FB923C
        self.boneBackLimb = CGColor(red: 244.0 / 255.0, green: 114.0 / 255.0, blue: 182.0 / 255.0, alpha: 1.0) // #F472B6
        self.boneTail = CGColor(red: 192.0 / 255.0, green: 132.0 / 255.0, blue: 252.0 / 255.0, alpha: 1.0)      // #C084FC
        self.boneEyeNormal = CGColor(red: 250.0 / 255.0, green: 204.0 / 255.0, blue: 21.0 / 255.0, alpha: 1.0) // #FACC15
    }

    private static func cg(_ c: CatRGBA) -> CGColor {
        CGColor(red: c.r, green: c.g, blue: c.b, alpha: c.a)
    }
}

/// Transparent CoreGraphics view compositing the CPU 3D orthogonal analytic ellipsoid Z-buffer
/// with 8-layer stacked ground shadows, sticker-outlined mood effects, elastic drag yarn, and `showBones`.
@MainActor
final class CatRendererView: NSView {
    var onDisplayLinkTick: ((_ timestamp: CFTimeInterval) -> Void)?

    private var pose: CatPose?
    private var subpixelOffset: CGPoint = .zero
    private var paletteID: CatPaletteID = .obsidian
    private var sizePreset: CatSizePreset = .medium
    private var showBones: Bool = false
    private var cgPalette = ResolvedCGPalette(.obsidian)
    private let meowFont: CTFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 11.5, nil)

    private var displayLink: CADisplayLink?
    private var proxy: DisplayLinkProxy?
    private var currentTier: RefreshTier = .active

    // Pre-allocated CPU 3D Z-buffer renderer (zero per-frame heap buffer allocation)
    private let zBufferRenderer = EllipsoidZBufferRenderer()

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateAppearance(palette: CatPaletteID, size: CatSizePreset) {
        if paletteID != palette {
            paletteID = palette
            cgPalette = ResolvedCGPalette(palette)
        }
        sizePreset = size
        needsDisplay = true
    }

    func setShowBones(_ enabled: Bool) {
        guard showBones != enabled else { return }
        showBones = enabled
        needsDisplay = true
    }

    func update(pose: CatPose, subpixelOffset: CGPoint) {
        self.pose = pose
        self.subpixelOffset = subpixelOffset
        needsDisplay = true
    }

    func startDisplayLink(tier: RefreshTier = .active) {
        currentTier = tier
        if displayLink == nil {
            let proxy = DisplayLinkProxy(owner: self)
            let link = self.displayLink(target: proxy, selector: #selector(DisplayLinkProxy.handleDisplayLink(_:)))
            applyFrameRateRange(to: link, tier: tier)
            link.add(to: .main, forMode: .common)
            self.proxy = proxy
            self.displayLink = link
        } else if let link = displayLink {
            applyFrameRateRange(to: link, tier: tier)
            link.isPaused = false
        }
    }

    func setDisplayLinkTier(_ tier: RefreshTier) {
        currentTier = tier
        if let link = displayLink {
            applyFrameRateRange(to: link, tier: tier)
            link.isPaused = (tier == .sleeping)
        }
    }

    func pauseDisplayLink() {
        displayLink?.isPaused = true
    }

    func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        proxy = nil
    }

    func rebuildDisplayLinkIfRunning() {
        let wasRunning = displayLink != nil && displayLink?.isPaused == false
        let tier = currentTier
        stopDisplayLink()
        if wasRunning {
            startDisplayLink(tier: tier)
        }
    }

    private func applyFrameRateRange(to link: CADisplayLink, tier: RefreshTier) {
        switch tier {
        case .active:
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 60)
        case .resting:
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 24)
        case .sleeping:
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 15, preferred: 10)
        }
    }

    fileprivate func handleDisplayLinkTick(_ displayLink: CADisplayLink) {
        onDisplayLinkTick?(displayLink.timestamp)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let pose else { return }
        context.clear(bounds)
        draw3DStickerCat(pose: pose, in: context)
    }

    // MARK: - CPU 3D Z-Buffer Composite Pipeline

    private func draw3DStickerCat(pose: CatPose, in ctx: CGContext) {
        let scale = sizePreset.scaleFactor
        let projection = Projection3D(elevationRadians: Projection3D.defaultElevationRadians, scale: scale)
        let sk = pose.skeleton
        let centerX = bounds.midX + subpixelOffset.x
        // Ground baseline lowered to ~36% of canvas height so tall ears, J-tail, MEOW!, and stars never clip inside 320x320pt
        let baselineY = bounds.height * 0.36 + subpixelOffset.y
        let headDepth = projection.project(sk.head).viewDepth

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: baselineY)

        // 1. 8-layer stacked translucent ground shadow & micro paw contact shadows (z = 0)
        drawSoftGroundShadows(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // 2. Background orbiting dizzy stars (behind the head in 3D space)
        drawOrbitingStars(pose.particles, headDepth: headDepth, drawFrontSide: false, projection: projection, scale: scale, in: ctx)

        // 3. CPU 3D orthogonal analytic ellipsoid Z-buffer (2x oversampled, single-layer crease contours, EDT #FAF9F5 sticker border)
        if let zResult = zBufferRenderer.render(skeleton: sk, paletteID: paletteID, sizePreset: sizePreset) {
            ctx.saveGState()
            ctx.interpolationQuality = .high
            ctx.draw(zResult.image, in: zResult.drawRect)
            ctx.restoreGState()
        }

        // 4. Crisp 3D vector whiskers (skipped on Obsidian for pure minimalist designer-toy face)
        if paletteID != .obsidian {
            draw3DWhiskers(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }

        // 5. Foreground orbiting stars & warm-white sticker-outlined comic effects
        drawOrbitingStars(pose.particles, headDepth: headDepth, drawFrontSide: true, projection: projection, scale: scale, in: ctx)
        drawFloatingParticles(pose.particles, projection: projection, scale: scale, in: ctx)
        if sk.behaviorState == .purr {
            drawPurrShiverArcs(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }
        if sk.behaviorState == .waitThinking {
            drawWaitThinkingSpinner(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }
        if sk.behaviorState == .meow {
            drawMeowSpeechBubble(skeleton: sk, projection: projection, scale: scale, baselineY: baselineY, in: ctx)
        }

        ctx.restoreGState()

        // Panel-space: Elastic drag yarn curve + coral yarn ball with #F6F6F3 sticker border
        if pose.dragYarn.alpha > 0.01 {
            drawDragYarn(pose: pose, scale: scale, in: ctx)
        }

        // Top layer: Lightweight vector bone debug overlay (zero extra offscreen buffer allocation)
        if showBones {
            ctx.saveGState()
            ctx.translateBy(x: centerX, y: baselineY)
            drawBonesDebugOverlay(skeleton: sk, projection: projection, in: ctx)
            ctx.restoreGState()
        }
    }

    // MARK: - Layer 1: 8-Layer Stacked Translucent Ground Shadow (~16% peak alpha)

    private func drawSoftGroundShadows(
        skeleton: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let center2D = projection.projectGroundShadow(skeleton.shadowCenter)
        let liftFactor = max(0.58, 1.0 - skeleton.elevationLift * 0.032)
        let rollScale = skeleton.behaviorState == .roll ? 0.84 : 1.0
        let lieSpread = (skeleton.behaviorState == .sleep || skeleton.behaviorState == .lieDown) ? 1.08 : 1.0
        let rx = CGFloat(skeleton.shadowRadiusX * scale * liftFactor * rollScale * lieSpread * 1.18)
        let ry = CGFloat(skeleton.shadowRadiusY * projection.sinElevation * scale * 1.55 * liftFactor * rollScale * lieSpread)
        let shadowAlpha = CGFloat(max(0.35, 1.0 - skeleton.elevationLift * 0.045) * (skeleton.behaviorState == .roll ? 0.72 : 1.0))

        // 8 concentric expanding ellipses: 1 - (1 - 0.0215)^8 ~= 15.96% (~16%) cumulative peak opacity
        if rx > 1, ry > 1 {
            let layers = 8
            let perLayerAlpha: CGFloat = 0.0215 * shadowAlpha
            ctx.saveGState()
            ctx.translateBy(x: center2D.x, y: center2D.y)
            ctx.rotate(by: skeleton.bodyYaw)
            ctx.setFillColor(cgPalette.shadowLayerColor)
            ctx.setAlpha(perLayerAlpha)
            for idx in 0..<layers {
                let t = CGFloat(idx) / CGFloat(layers - 1)
                let expand = 1.20 - t * 0.72 // 1.20 down to 0.48
                let w = rx * 2.0 * expand
                let h = ry * 2.0 * expand
                ctx.fillEllipse(in: CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h))
            }
            ctx.restoreGState()
        }

        // Stacked micro contact shadows beneath planted paws
        let paws = [
            (skeleton.frontLeftLeg.paw, skeleton.frontLeftLeg.pawRadius),
            (skeleton.frontRightLeg.paw, skeleton.frontRightLeg.pawRadius),
            (skeleton.backLeftLeg.paw, skeleton.backLeftLeg.pawRadius),
            (skeleton.backRightLeg.paw, skeleton.backRightLeg.pawRadius)
        ]
        for (paw, pawRadius) in paws {
            let heightFade = max(0.0, 1.0 - max(0.0, paw.z - pawRadius) * 0.18)
            guard heightFade > 0.10 else { continue }
            let pt = projection.projectGroundShadow(paw)
            let prx = CGFloat(6.8 * scale * (0.75 + 0.25 * heightFade))
            let pry = CGFloat(4.0 * scale * (0.75 + 0.25 * heightFade))
            ctx.saveGState()
            ctx.setFillColor(cgPalette.shadowLayerColor)
            ctx.setAlpha(CGFloat(0.022 * heightFade))
            for idx in 0..<4 {
                let expand = 1.15 - CGFloat(idx) * 0.22
                let w = prx * 2.0 * expand
                let h = pry * 2.0 * expand
                ctx.fillEllipse(in: CGRect(x: pt.x - w * 0.5, y: pt.y - h * 0.5, width: w, height: h))
            }
            ctx.restoreGState()
        }
    }

    // MARK: - 3D Whiskers

    private func draw3DWhiskers(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let f = sk.headForward
        let l = sk.headLeft
        let u = sk.headUp

        ctx.saveGState()
        ctx.setStrokeColor(cgPalette.whisker)
        ctx.setLineWidth(max(0.85, CGFloat(1.35 * min(scale, 1.15))))
        ctx.setLineCap(.round)
        for side in [1.0, -1.0] {
            let sideNormal = (f * 0.55 + l * (0.83 * side)).normalized()
            if projection.facingDot(sideNormal) > -0.18 {
                let root1 = projection.project(sk.head + f * 12.8 + l * (11.0 * side) - u * 2.6).screen
                let tip1 = projection.project(sk.head + f * 10.2 + l * (22.0 * side) - u * 1.2).screen
                let root2 = projection.project(sk.head + f * 12.4 + l * (11.2 * side) - u * 4.8).screen
                let tip2 = projection.project(sk.head + f * 9.6 + l * (21.4 * side) - u * 6.0).screen
                ctx.move(to: root1)
                ctx.addLine(to: tip1)
                ctx.move(to: root2)
                ctx.addLine(to: tip2)
            }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Particles & Comic Action Overlays (All with #FAF9F5 Sticker Border)

    private func drawOrbitingStars(
        _ particles: [CatParticle],
        headDepth: Double,
        drawFrontSide: Bool,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        for particle in particles where particle.kind == .star {
            let p = projection.project(particle.position)
            let isFront = p.viewDepth <= headDepth
            guard isFront == drawFrontSide else { continue }
            let s = CGFloat(particle.scale * scale * 1.72)
            let alpha = CGFloat(AngleMath.clamp(particle.alpha, min: 0, max: 1))
            guard alpha > 0.02 else { continue }
            drawVectorStar(at: p.screen, radius: 5.0 * s, rotation: CGFloat(particle.rotation), alpha: alpha, in: ctx)
        }
    }

    private func drawFloatingParticles(
        _ particles: [CatParticle],
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        for particle in particles where particle.kind != .star {
            let p = projection.project(particle.position)
            let s = CGFloat(particle.scale * scale * 1.72)
            let alpha = CGFloat(AngleMath.clamp(particle.alpha, min: 0, max: 1))
            guard alpha > 0.02 else { continue }

            switch particle.kind {
            case .sleepZ:
                drawVectorZ(at: p.screen, size: 6.8 * s, alpha: alpha, in: ctx)
            case .heart:
                drawVectorHeart(at: p.screen, size: 5.8 * s, alpha: alpha, rotation: CGFloat(particle.rotation), in: ctx)
            case .pawSpark:
                drawPawSpark(at: p.screen, size: 9.2 * s, alpha: alpha, rotation: CGFloat(particle.rotation), in: ctx)
            case .star:
                break
            }
        }
    }

    private func drawVectorZ(at center: CGPoint, size: CGFloat, alpha: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let h = size * 0.5
        let strokeW = max(1.4, size * 0.24)

        func addZPath() {
            ctx.move(to: CGPoint(x: center.x - h * 0.8, y: center.y + h))
            ctx.addLine(to: CGPoint(x: center.x + h * 0.8, y: center.y + h))
            ctx.addLine(to: CGPoint(x: center.x - h * 0.8, y: center.y - h))
            ctx.addLine(to: CGPoint(x: center.x + h * 0.8, y: center.y - h))
        }

        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        // Warm-white (#FAF9F5) sticker outline behind gray Z
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(strokeW + 2.4 * borderScale)
        addZPath()
        ctx.strokePath()

        ctx.setStrokeColor(cgPalette.sleepGray)
        ctx.setLineWidth(strokeW)
        addZPath()
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawVectorHeart(at center: CGPoint, size: CGFloat, alpha: CGFloat, rotation: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        ctx.setAlpha(alpha)
        ctx.setLineJoin(.round)

        let s = size
        func addHeartPath() {
            ctx.move(to: CGPoint(x: 0, y: -s * 0.65))
            ctx.addCurve(
                to: CGPoint(x: -s, y: s * 0.2),
                control1: CGPoint(x: -s * 0.55, y: -s * 0.35),
                control2: CGPoint(x: -s, y: -s * 0.05)
            )
            ctx.addCurve(
                to: CGPoint(x: 0, y: s * 0.35),
                control1: CGPoint(x: -s, y: s * 0.72),
                control2: CGPoint(x: -s * 0.25, y: s * 0.75)
            )
            ctx.addCurve(
                to: CGPoint(x: s, y: s * 0.2),
                control1: CGPoint(x: s * 0.25, y: s * 0.75),
                control2: CGPoint(x: s, y: s * 0.72)
            )
            ctx.addCurve(
                to: CGPoint(x: 0, y: -s * 0.65),
                control1: CGPoint(x: s, y: -s * 0.05),
                control2: CGPoint(x: s * 0.55, y: -s * 0.35)
            )
            ctx.closePath()
        }

        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(2.4 * borderScale)
        addHeartPath()
        ctx.strokePath()

        ctx.setFillColor(cgPalette.heartPink)
        addHeartPath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawVectorStar(at center: CGPoint, radius: CGFloat, rotation: CGFloat, alpha: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        ctx.setAlpha(alpha)
        ctx.setLineJoin(.round)

        let innerRadius = radius * 0.45
        func addStarPath() {
            for i in 0..<10 {
                let angle = CGFloat(i) * (.pi / 5.0)
                let r = (i % 2 == 0) ? radius : innerRadius
                let pt = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
                if i == 0 {
                    ctx.move(to: pt)
                } else {
                    ctx.addLine(to: pt)
                }
            }
            ctx.closePath()
        }

        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(2.2 * borderScale)
        addStarPath()
        ctx.strokePath()

        ctx.setFillColor(cgPalette.starGold)
        addStarPath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawPawSpark(at center: CGPoint, size: CGFloat, alpha: CGFloat, rotation: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        ctx.setAlpha(alpha)
        ctx.setLineCap(.round)
        let rayW = max(1.5, size * 0.16)

        func addSparkPaths() {
            for i in 0..<6 {
                let angle = CGFloat(i) * (.pi / 3.0)
                let inner = size * 0.30
                let outer = size * 0.90
                ctx.move(to: CGPoint(x: cos(angle) * inner, y: sin(angle) * inner))
                ctx.addLine(to: CGPoint(x: cos(angle) * outer, y: sin(angle) * outer))
            }
        }

        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(rayW + 2.2 * borderScale)
        addSparkPaths()
        ctx.strokePath()

        ctx.setStrokeColor(cgPalette.starGold)
        ctx.setLineWidth(rayW)
        addSparkPaths()
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawPurrShiverArcs(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let pBody = projection.project(sk.torso).screen
        let uiScale = scale * 1.72
        let phase = sk.actionProgress * .pi * 8.0
        let jitter = CGFloat(sin(phase) * 1.4 * uiScale)
        let bodySpan = CGFloat(25.5 * scale)
        let arcStroke = max(1.2, CGFloat(1.50 * min(uiScale, 1.65)))
        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            for tier in 0..<2 {
                let xBase = pBody.x + s * (bodySpan + CGFloat(tier) * CGFloat(4.0 * uiScale)) + jitter * s
                let yMid = pBody.y + CGFloat(2.0 * uiScale) + CGFloat(tier) * CGFloat(1.2 * uiScale)
                let halfH = CGFloat((6.8 - Double(tier) * 1.8) * uiScale)
                let bend = s * CGFloat(3.0 * uiScale)

                let topPt = CGPoint(x: xBase - bend * 0.4, y: yMid + halfH)
                let botPt = CGPoint(x: xBase - bend * 0.4, y: yMid - halfH)
                let ctrl = CGPoint(x: xBase + bend, y: yMid)

                ctx.setStrokeColor(cgPalette.stickerBorder)
                ctx.setLineWidth(arcStroke + 2.4 * borderScale)
                ctx.move(to: botPt)
                ctx.addQuadCurve(to: topPt, control: ctrl)
                ctx.strokePath()

                ctx.setStrokeColor(cgPalette.bubbleInk)
                ctx.setLineWidth(arcStroke)
                ctx.move(to: botPt)
                ctx.addQuadCurve(to: topPt, control: ctrl)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
    }

    private func drawWaitThinkingSpinner(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let pHead = projection.project(sk.head).screen
        let earTopY = max(
            projection.project(sk.leftEar.tip).screen.y,
            projection.project(sk.rightEar.tip).screen.y
        )
        let uiScale = scale * 1.72
        let center = CGPoint(x: pHead.x, y: max(pHead.y + CGFloat(28.0 * scale), earTopY + CGFloat(12.0 * scale)))
        let ringRadius = CGFloat(5.6 * uiScale)
        let dotCount = 8
        let spinPhase = CACurrentMediaTime() * 4.4
        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        ctx.saveGState()
        for idx in 0..<dotCount {
            let frac = Double(idx) / Double(dotCount)
            let angle = spinPhase - frac * .pi * 2.0
            let pt = CGPoint(
                x: center.x + CGFloat(cos(angle)) * ringRadius,
                y: center.y + CGFloat(sin(angle)) * ringRadius
            )
            let fade = CGFloat(0.25 + 0.75 * (1.0 - frac))
            let dotR = CGFloat((1.05 + 0.65 * (1.0 - frac)) * min(uiScale, 1.65))
            let haloR = dotR + 1.15 * borderScale

            ctx.setAlpha(fade)
            ctx.setFillColor(cgPalette.stickerBorder)
            ctx.fillEllipse(in: CGRect(x: pt.x - haloR, y: pt.y - haloR, width: haloR * 2, height: haloR * 2))

            ctx.setFillColor(cgPalette.spinnerDotBase)
            ctx.fillEllipse(in: CGRect(x: pt.x - dotR, y: pt.y - dotR, width: dotR * 2, height: dotR * 2))
        }
        ctx.restoreGState()
    }

    private func drawMeowSpeechBubble(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        baselineY: CGFloat,
        in ctx: CGContext
    ) {
        let pHead = projection.project(sk.head).screen
        let earTopY = max(
            projection.project(sk.leftEar.tip).screen.y,
            projection.project(sk.rightEar.tip).screen.y
        )
        let p = AngleMath.clamp(sk.actionProgress, min: 0.0, max: 1.0)
        let popIn = AngleMath.smoothstep(min(1.0, p / 0.14))
        let fadeOut = AngleMath.smoothstep(min(1.0, (1.0 - p) / 0.16))
        let popScale = CGFloat(0.76 + 0.24 * popIn)
        let alpha = CGFloat(min(popIn, fadeOut))
        let uiScale = CGFloat(min(scale * 1.72, 1.65))
        let bob = CGFloat(sin(p * .pi * 4.0) * 1.4) * uiScale
        guard alpha > 0.02 else { return }

        let bubbleW = 54.0 * uiScale * popScale
        let bubbleH = 22.0 * uiScale * popScale
        let tailH = 6.0 * uiScale * popScale

        // Clamp strictly inside 320x320pt bounds relative to shifted baselineY so MEOW! never clips even at large scale
        let halfW = bounds.width * 0.5 - 10.0
        let minAllowedY = -baselineY + tailH + 8.0
        let maxAllowedY = (bounds.height - baselineY) - bubbleH - 8.0
        let desiredCenterX = pHead.x + 8.0 * uiScale
        let desiredBottomY = max(pHead.y + 30.0 * CGFloat(scale), earTopY + 9.0 * CGFloat(scale)) + bob

        let clampedX = max(-halfW + bubbleW * 0.5, min(halfW - bubbleW * 0.5, desiredCenterX))
        let clampedBottomY = max(minAllowedY, min(maxAllowedY, desiredBottomY))

        let bubbleRect = CGRect(
            x: clampedX - bubbleW * 0.5,
            y: clampedBottomY,
            width: bubbleW,
            height: bubbleH
        )
        let cornerR = min(bubbleH * 0.44, 9.5 * uiScale)
        let tailTip = CGPoint(x: max(bubbleRect.minX + cornerR + 4, min(bubbleRect.maxX - cornerR - 4, pHead.x + 2.0 * uiScale)), y: bubbleRect.minY - tailH)
        let tailLeft = CGPoint(x: tailTip.x - 3.8 * uiScale, y: bubbleRect.minY + 0.5)
        let tailRight = CGPoint(x: tailTip.x + 4.8 * uiScale, y: bubbleRect.minY + 0.5)

        let bubblePath = CGMutablePath()
        bubblePath.addRoundedRect(in: bubbleRect, cornerWidth: cornerR, cornerHeight: cornerR)

        let tailPath = CGMutablePath()
        tailPath.move(to: tailLeft)
        tailPath.addLine(to: tailTip)
        tailPath.addLine(to: tailRight)
        tailPath.closeSubpath()

        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)

        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)

        // Outer warm-white (#FAF9F5) sticker border
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(4.0 * borderScale)
        ctx.addPath(bubblePath)
        ctx.strokePath()
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Crisp comic ink border
        ctx.setStrokeColor(cgPalette.bubbleInk)
        ctx.setLineWidth(max(1.2, 2.1 * borderScale))
        ctx.addPath(bubblePath)
        ctx.strokePath()
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Warm-white speech bubble interior fill
        ctx.setFillColor(cgPalette.stickerBorder)
        ctx.addPath(bubblePath)
        ctx.fillPath()
        ctx.addPath(tailPath)
        ctx.fillPath()

        // Bold "MEOW!" typography centered in bubble
        let fontSize = 11.0 * uiScale * popScale
        let scaledFont = CTFontCreateCopyWithAttributes(meowFont, fontSize, nil, nil)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: scaledFont,
            .foregroundColor: cgPalette.bubbleInk
        ]
        let attrStr = NSAttributedString(string: "MEOW!", attributes: attrs)
        let ctLine = CTLineCreateWithAttributedString(attrStr)
        let textBounds = CTLineGetBoundsWithOptions(ctLine, [.useGlyphPathBounds])
        let textX = bubbleRect.midX - textBounds.width * 0.5 - textBounds.minX
        let textY = bubbleRect.midY - textBounds.height * 0.5 - textBounds.minY
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: textX, y: textY)
        CTLineDraw(ctLine, ctx)

        ctx.restoreGState()
    }

    // MARK: - Panel-Space: Elastic Drag Yarn

    private func drawDragYarn(pose: CatPose, scale: Double, in ctx: CGContext) {
        guard let yarn = DragYarnGeometry.compute(
            skeleton: pose.skeleton,
            yarnState: pose.dragYarn,
            scale: scale,
            panelSize: bounds.size,
            subpixelOffset: subpixelOffset
        ) else {
            return
        }

        let uiScale = CGFloat(min(scale * 1.72, 1.65))
        let borderScale = CGFloat(sizePreset.stickerBorderWidth / 3.15)
        let yarnWidth = max(1.8, 1.85 * uiScale)
        let borderExpand = 2.4 * borderScale
        let ballR = CGFloat(yarn.ballRadius)
        let ballBorderR = ballR + 1.55 * borderScale

        ctx.saveGState()
        if yarn.alpha < 0.99 {
            ctx.setAlpha(CGFloat(yarn.alpha))
            ctx.beginTransparencyLayer(in: bounds, auxiliaryInfo: nil)
        }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 1. Warm-white (#F6F6F3) sticker border beneath yarn curve & ball
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(yarnWidth + borderExpand * 2.0)
        ctx.move(to: yarn.start)
        ctx.addQuadCurve(to: yarn.end, control: yarn.control)
        ctx.strokePath()

        ctx.setFillColor(cgPalette.stickerBorder)
        ctx.fillEllipse(in: CGRect(
            x: yarn.end.x - ballBorderR,
            y: yarn.end.y - ballBorderR,
            width: ballBorderR * 2.0,
            height: ballBorderR * 2.0
        ))

        // 2. Coral-red (#E85D5A) elastic yarn cord
        ctx.setStrokeColor(cgPalette.yarnCoral)
        ctx.setLineWidth(yarnWidth)
        ctx.move(to: yarn.start)
        ctx.addQuadCurve(to: yarn.end, control: yarn.control)
        ctx.strokePath()

        // 3. Coral-red yarn ball with clipped winding texture arcs
        let ballRect = CGRect(
            x: yarn.end.x - ballR,
            y: yarn.end.y - ballR,
            width: ballR * 2.0,
            height: ballR * 2.0
        )
        ctx.setFillColor(cgPalette.yarnCoral)
        ctx.fillEllipse(in: ballRect)

        ctx.saveGState()
        ctx.addEllipse(in: ballRect)
        ctx.clip()

        ctx.setFillColor(cgPalette.yarnCoralShade)
        ctx.setAlpha(0.28)
        ctx.fillEllipse(in: ballRect.offsetBy(dx: ballR * 0.28, dy: -ballR * 0.28))
        ctx.setAlpha(1.0)

        let texWidth = max(0.85, ballR * 0.16)
        ctx.setLineWidth(texWidth)
        ctx.setStrokeColor(cgPalette.yarnCoralHighlight)
        ctx.move(to: CGPoint(x: yarn.end.x - ballR * 0.82, y: yarn.end.y + ballR * 0.35))
        ctx.addQuadCurve(
            to: CGPoint(x: yarn.end.x + ballR * 0.65, y: yarn.end.y + ballR * 0.62),
            control: CGPoint(x: yarn.end.x - ballR * 0.05, y: yarn.end.y + ballR * 0.04)
        )
        ctx.strokePath()

        ctx.setStrokeColor(cgPalette.yarnCoralShade)
        ctx.move(to: CGPoint(x: yarn.end.x - ballR * 0.72, y: yarn.end.y - ballR * 0.18))
        ctx.addQuadCurve(
            to: CGPoint(x: yarn.end.x + ballR * 0.85, y: yarn.end.y + ballR * 0.08),
            control: CGPoint(x: yarn.end.x + ballR * 0.12, y: yarn.end.y - ballR * 0.42)
        )
        ctx.strokePath()

        ctx.move(to: CGPoint(x: yarn.end.x - ballR * 0.30, y: yarn.end.y - ballR * 0.86))
        ctx.addQuadCurve(
            to: CGPoint(x: yarn.end.x + ballR * 0.38, y: yarn.end.y + ballR * 0.82),
            control: CGPoint(x: yarn.end.x + ballR * 0.35, y: yarn.end.y - ballR * 0.06)
        )
        ctx.strokePath()

        ctx.restoreGState()

        if yarn.alpha < 0.99 {
            ctx.endTransparencyLayer()
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 6: Lightweight Vector Show-Bones Overlay (Zero Offscreen Buffers)

    private func drawBonesDebugOverlay(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let boneLineWidth: CGFloat = 1.5
        let jointRadius: CGFloat = 2.2

        func drawJointDot(_ pt: CGPoint, radius: CGFloat = jointRadius, color: CGColor) {
            ctx.setFillColor(color)
            ctx.fillEllipse(in: CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2.0, height: radius * 2.0))
        }

        func drawArrowhead(from start: CGPoint, to tip: CGPoint, size: CGFloat = 4.2) {
            let dx = tip.x - start.x
            let dy = tip.y - start.y
            let len = hypot(dx, dy)
            guard len > 1e-3 else { return }
            let ux = dx / len
            let uy = dy / len
            let px = -uy
            let py = ux
            let back = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
            ctx.move(to: CGPoint(x: back.x + px * size * 0.55, y: back.y + py * size * 0.55))
            ctx.addLine(to: tip)
            ctx.addLine(to: CGPoint(x: back.x - px * size * 0.55, y: back.y - py * size * 0.55))
            ctx.strokePath()
        }

        // 1. Spine & head axis (#38BDF8 sky blue)
        ctx.setStrokeColor(cgPalette.boneSpine)
        ctx.setLineWidth(boneLineWidth)
        let pRump = projection.project(sk.rump).screen
        let pTorso = projection.project(sk.torso).screen
        let pChest = projection.project(sk.chest).screen
        let pNeck = projection.project(sk.neck).screen
        let pHead = projection.project(sk.head).screen
        let pHeadForward = projection.project(sk.head + sk.headForward * 14.0).screen

        if sk.spinePoints.count >= 2 {
            let first = projection.project(sk.spinePoints[0]).screen
            ctx.move(to: first)
            for idx in 1..<sk.spinePoints.count {
                ctx.addLine(to: projection.project(sk.spinePoints[idx]).screen)
            }
            ctx.addLine(to: pHead)
        } else {
            ctx.move(to: pRump)
            ctx.addLine(to: pTorso)
            ctx.addLine(to: pChest)
            ctx.addLine(to: pNeck)
            ctx.addLine(to: pHead)
        }
        ctx.strokePath()

        ctx.move(to: pHead)
        ctx.addLine(to: pHeadForward)
        ctx.strokePath()
        drawArrowhead(from: pHead, to: pHeadForward, size: 4.0)

        for pt in [pRump, pTorso, pChest, pNeck, pHead] {
            drawJointDot(pt, color: cgPalette.boneSpine)
        }

        // 2. Ear bones (#34D399 emerald green): crown -> ear root -> ear tip
        let pCrown = projection.project(sk.head + sk.headUp * (sk.headRadius * 0.55)).screen
        drawJointDot(pCrown, radius: 1.9, color: cgPalette.boneEar)
        for ear in [sk.leftEar, sk.rightEar] {
            let earRoot3D = (ear.baseOuter + ear.baseInner) * 0.5
            let pBaseOuter = projection.project(ear.baseOuter).screen
            let pBaseInner = projection.project(ear.baseInner).screen
            let pEarRoot = projection.project(earRoot3D).screen
            let pEarTip = projection.project(ear.tip).screen

            ctx.setStrokeColor(cgPalette.boneEar)
            ctx.setLineWidth(boneLineWidth)
            ctx.move(to: pCrown)
            ctx.addLine(to: pEarRoot)
            ctx.addLine(to: pEarTip)
            ctx.strokePath()

            ctx.setAlpha(0.55)
            ctx.setLineWidth(1.0)
            ctx.move(to: pBaseOuter)
            ctx.addLine(to: pBaseInner)
            ctx.strokePath()
            ctx.setAlpha(1.0)

            drawJointDot(pEarRoot, radius: 1.9, color: cgPalette.boneEar)
            drawJointDot(pEarTip, radius: 2.1, color: cgPalette.boneEar)
        }

        // 3. Front 3-segment feline limbs (#FB923C warm orange): shoulder -> elbow -> wrist -> paw
        ctx.setStrokeColor(cgPalette.boneFrontLimb)
        ctx.setLineWidth(boneLineWidth)
        for limb in [sk.frontLeftLeg, sk.frontRightLeg] {
            let p0 = projection.project(limb.root).screen
            let p1 = projection.project(limb.joint).screen
            let p2 = projection.project(limb.ankle).screen
            let p3 = projection.project(limb.paw).screen
            ctx.move(to: p0)
            ctx.addLine(to: p1)
            ctx.addLine(to: p2)
            ctx.addLine(to: p3)
            ctx.strokePath()
            for pt in [p0, p1, p2, p3] {
                drawJointDot(pt, color: cgPalette.boneFrontLimb)
            }
        }

        // 4. Hind 3-segment feline limbs (#F472B6 coral pink): hip -> knee -> hock -> paw
        ctx.setStrokeColor(cgPalette.boneBackLimb)
        ctx.setLineWidth(boneLineWidth)
        for limb in [sk.backLeftLeg, sk.backRightLeg] {
            let p0 = projection.project(limb.root).screen
            let p1 = projection.project(limb.joint).screen
            let p2 = projection.project(limb.ankle).screen
            let p3 = projection.project(limb.paw).screen
            ctx.move(to: p0)
            ctx.addLine(to: p1)
            ctx.addLine(to: p2)
            ctx.addLine(to: p3)
            ctx.strokePath()
            for pt in [p0, p1, p2, p3] {
                drawJointDot(pt, color: cgPalette.boneBackLimb)
            }
        }

        // 5. 10-segment tail bone chain (#C084FC lavender)
        if sk.tailPoints.count >= 2 {
            ctx.setStrokeColor(cgPalette.boneTail)
            ctx.setLineWidth(1.35)
            let pTail0 = projection.project(sk.tailPoints[0]).screen
            ctx.move(to: pTail0)
            for idx in 1..<sk.tailPoints.count {
                ctx.addLine(to: projection.project(sk.tailPoints[idx]).screen)
            }
            ctx.strokePath()

            for pt3D in sk.tailPoints {
                drawJointDot(projection.project(pt3D).screen, radius: 1.75, color: cgPalette.boneTail)
            }
        }

        // 6. Left/Right eye outward normals (#FACC15 bright gold; faded & dashed when back-facing)
        ctx.setStrokeColor(cgPalette.boneEyeNormal)
        for eye in [sk.leftEye, sk.rightEye] {
            let facing = projection.facingDot(eye.normal)
            let pEye = projection.project(eye.position).screen
            let pTip = projection.project(eye.position + eye.normal * 14.5).screen
            let isFrontFacing = facing > 0.08

            ctx.saveGState()
            ctx.setAlpha(isFrontFacing ? 0.95 : 0.40)
            ctx.setLineWidth(isFrontFacing ? 1.55 : 1.15)
            if !isFrontFacing {
                ctx.setLineDash(phase: 0, lengths: [2.5, 2.5])
            }
            ctx.move(to: pEye)
            ctx.addLine(to: pTip)
            ctx.strokePath()

            ctx.setLineDash(phase: 0, lengths: [])
            drawArrowhead(from: pEye, to: pTip, size: 3.6)
            drawJointDot(pEye, radius: isFrontFacing ? 2.1 : 1.7, color: cgPalette.boneEyeNormal)
            ctx.restoreGState()
        }

        ctx.restoreGState()
    }
}
