import AppKit
import CatCursorCore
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

/// Pre-resolved `CGColor` and `CGGradient` palette cached whenever `CatPaletteID` changes
/// so zero `CGColor` or `CGGradient` allocations occur per frame.
private struct ResolvedCGPalette {
    let baseCoat: CGColor
    let bellyHighlight: CGColor
    let rimHighlight: CGColor
    let underShade: CGColor
    let depthShade: CGColor
    let primaryPatch: CGColor
    let secondaryPatch: CGColor
    let stripeAccent: CGColor
    let stripeSoftGlow: CGColor
    let innerEar: CGColor
    let nose: CGColor
    let cheekBlush: CGColor
    let outline: CGColor
    let whisker: CGColor
    let stickerBorder: CGColor
    let outerRimTint: CGColor
    let occlusionArc: CGColor
    let rimArcHighlight: CGColor
    let eyeIris: CGColor?
    let sparkleWhite: CGColor
    let heartPink: CGColor
    let starGold: CGColor
    let sleepBlue: CGColor

    /// Pre-interpolated depth-darkening ramps (index 0 = full lit, last = ~14% far-side darkened).
    let coatDepthRamp: [CGColor]
    let pawHighlightDepthRamp: [CGColor]
    let primaryPatchDepthRamp: [CGColor]
    let secondaryPatchDepthRamp: [CGColor]

    /// Pre-allocated radial gradients for Layer 1 soft shadows, Layer 3 global volume lighting, and blush.
    let bodyShadowGradient: CGGradient?
    let pawShadowGradient: CGGradient?
    let globalKeyLightGradient: CGGradient?
    let globalAmbientShadeGradient: CGGradient?
    let softRimGradient: CGGradient?
    let softPrimaryPatchGradient: CGGradient?
    let blushGradient: CGGradient?
    let primaryEarGradients: [CGGradient]
    let secondaryEarGradients: [CGGradient]

    init(_ id: CatPaletteID) {
        let p = id.colors
        self.baseCoat = Self.cg(p.baseCoat)
        self.bellyHighlight = Self.cg(p.bellyHighlight)
        self.rimHighlight = Self.cg(p.rimHighlight)
        self.underShade = Self.cg(p.underShade)
        self.depthShade = Self.cg(p.depthShade)
        self.primaryPatch = Self.cg(p.primaryPatch)
        self.secondaryPatch = Self.cg(p.secondaryPatch)
        self.stripeAccent = Self.cg(p.stripeAccent)
        self.stripeSoftGlow = CGColor(
            red: p.stripeAccent.r,
            green: p.stripeAccent.g,
            blue: p.stripeAccent.b,
            alpha: p.stripeAccent.a * 0.28
        )
        self.innerEar = Self.cg(p.innerEar)
        self.nose = Self.cg(p.nose)
        self.cheekBlush = Self.cg(p.cheekBlush)
        self.outline = Self.cg(p.outline)
        self.whisker = Self.cg(p.whisker)
        self.stickerBorder = Self.cg(p.stickerBorder)
        self.outerRimTint = Self.cg(p.outerRimTint)
        self.occlusionArc = Self.cg(p.occlusionArc)
        self.rimArcHighlight = Self.cg(p.rimArcHighlight)
        self.eyeIris = p.eyeIris.map(Self.cg)
        self.sparkleWhite = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
        self.heartPink = CGColor(red: 0.97, green: 0.45, blue: 0.56, alpha: 1.0)
        self.starGold = CGColor(red: 1.0, green: 0.82, blue: 0.28, alpha: 1.0)
        self.sleepBlue = CGColor(red: 0.48, green: 0.62, blue: 0.85, alpha: 1.0)

        let rampSteps = 8
        self.coatDepthRamp = (0..<rampSteps).map { idx in
            let t = Double(idx) / Double(rampSteps - 1)
            return Self.lerpCG(p.baseCoat, p.depthShade, t: t)
        }
        let pawFarTarget = CatRGBA(
            r: p.bellyHighlight.r * 0.86,
            g: p.bellyHighlight.g * 0.86,
            b: p.bellyHighlight.b * 0.87,
            a: p.bellyHighlight.a
        )
        self.pawHighlightDepthRamp = (0..<rampSteps).map { idx in
            let t = Double(idx) / Double(rampSteps - 1)
            return Self.lerpCG(p.bellyHighlight, pawFarTarget, t: t)
        }
        let primaryFarTarget = CatRGBA(
            r: p.primaryPatch.r * 0.86,
            g: p.primaryPatch.g * 0.86,
            b: p.primaryPatch.b * 0.88,
            a: p.primaryPatch.a
        )
        self.primaryPatchDepthRamp = (0..<rampSteps).map { idx in
            let t = Double(idx) / Double(rampSteps - 1)
            return Self.lerpCG(p.primaryPatch, primaryFarTarget, t: t)
        }
        let secondaryFarTarget = CatRGBA(
            r: p.secondaryPatch.r * 0.86,
            g: p.secondaryPatch.g * 0.86,
            b: p.secondaryPatch.b * 0.88,
            a: p.secondaryPatch.a
        )
        self.secondaryPatchDepthRamp = (0..<rampSteps).map { idx in
            let t = Double(idx) / Double(rampSteps - 1)
            return Self.lerpCG(p.secondaryPatch, secondaryFarTarget, t: t)
        }

        let space = CGColorSpaceCreateDeviceRGB()

        let bodyStops = [
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.24),
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.13),
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.035),
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.0)
        ] as CFArray
        let bodyLocs: [CGFloat] = [0.0, 0.45, 0.78, 1.0]
        self.bodyShadowGradient = CGGradient(colorsSpace: space, colors: bodyStops, locations: bodyLocs)

        let pawStops = [
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.16),
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.055),
            CGColor(red: 0.06, green: 0.05, blue: 0.05, alpha: 0.0)
        ] as CFArray
        let pawLocs: [CGFloat] = [0.0, 0.55, 1.0]
        self.pawShadowGradient = CGGradient(colorsSpace: space, colors: pawStops, locations: pawLocs)

        let keyStops = [
            CGColor(red: p.rimHighlight.r, green: p.rimHighlight.g, blue: p.rimHighlight.b, alpha: 0.24),
            CGColor(red: p.rimHighlight.r, green: p.rimHighlight.g, blue: p.rimHighlight.b, alpha: 0.08),
            CGColor(red: p.rimHighlight.r, green: p.rimHighlight.g, blue: p.rimHighlight.b, alpha: 0.0)
        ] as CFArray
        let lightLocs: [CGFloat] = [0.0, 0.55, 1.0]
        self.globalKeyLightGradient = CGGradient(colorsSpace: space, colors: keyStops, locations: lightLocs)

        let shadeStops = [
            CGColor(red: p.underShade.r, green: p.underShade.g, blue: p.underShade.b, alpha: 0.22),
            CGColor(red: p.underShade.r, green: p.underShade.g, blue: p.underShade.b, alpha: 0.07),
            CGColor(red: p.underShade.r, green: p.underShade.g, blue: p.underShade.b, alpha: 0.0)
        ] as CFArray
        self.globalAmbientShadeGradient = CGGradient(colorsSpace: space, colors: shadeStops, locations: lightLocs)

        let softRimStops = [
            CGColor(red: p.rimHighlight.r, green: p.rimHighlight.g, blue: p.rimHighlight.b, alpha: p.rimHighlight.a * 0.72),
            CGColor(red: p.rimHighlight.r, green: p.rimHighlight.g, blue: p.rimHighlight.b, alpha: p.rimHighlight.a * 0.24),
            CGColor(red: p.rimHighlight.r, green: p.rimHighlight.g, blue: p.rimHighlight.b, alpha: 0.0)
        ] as CFArray
        self.softRimGradient = CGGradient(colorsSpace: space, colors: softRimStops, locations: lightLocs)

        let softPatchStops = [
            CGColor(red: p.primaryPatch.r, green: p.primaryPatch.g, blue: p.primaryPatch.b, alpha: 0.78),
            CGColor(red: p.primaryPatch.r, green: p.primaryPatch.g, blue: p.primaryPatch.b, alpha: 0.38),
            CGColor(red: p.primaryPatch.r, green: p.primaryPatch.g, blue: p.primaryPatch.b, alpha: 0.0)
        ] as CFArray
        self.softPrimaryPatchGradient = CGGradient(colorsSpace: space, colors: softPatchStops, locations: lightLocs)

        let blushStops = [
            Self.cg(p.cheekBlush),
            CGColor(red: p.cheekBlush.r, green: p.cheekBlush.g, blue: p.cheekBlush.b, alpha: 0.0)
        ] as CFArray
        let blushLocs: [CGFloat] = [0.0, 1.0]
        self.blushGradient = CGGradient(colorsSpace: space, colors: blushStops, locations: blushLocs)

        let earLocs: [CGFloat] = [0.0, 0.56, 1.0]
        var pEarGrads: [CGGradient] = []
        var sEarGrads: [CGGradient] = []
        pEarGrads.reserveCapacity(rampSteps)
        sEarGrads.reserveCapacity(rampSteps)
        for idx in 0..<rampSteps {
            let tipP = self.primaryPatchDepthRamp[idx]
            let tipS = self.secondaryPatchDepthRamp[idx]
            let base = self.coatDepthRamp[idx]
            if let gP = CGGradient(colorsSpace: space, colors: [tipP, tipP, base] as CFArray, locations: earLocs) {
                pEarGrads.append(gP)
            }
            if let gS = CGGradient(colorsSpace: space, colors: [tipS, tipS, base] as CFArray, locations: earLocs) {
                sEarGrads.append(gS)
            }
        }
        self.primaryEarGradients = pEarGrads
        self.secondaryEarGradients = sEarGrads
    }

    func primaryEarGradient(farFactor: Double) -> CGGradient? {
        sampleGradient(primaryEarGradients, factor: farFactor)
    }

    func secondaryEarGradient(farFactor: Double) -> CGGradient? {
        sampleGradient(secondaryEarGradients, factor: farFactor)
    }

    private func sampleGradient(_ grads: [CGGradient], factor: Double) -> CGGradient? {
        guard !grads.isEmpty else { return nil }
        let t = AngleMath.clamp(factor, min: 0.0, max: 1.0)
        let idx = min(grads.count - 1, max(0, Int((t * Double(grads.count - 1)).rounded())))
        return grads[idx]
    }

    func coatColor(farFactor: Double) -> CGColor {
        sampleRamp(coatDepthRamp, factor: farFactor)
    }

    func pawHighlightColor(farFactor: Double) -> CGColor {
        sampleRamp(pawHighlightDepthRamp, factor: farFactor)
    }

    func primaryPatchColor(farFactor: Double) -> CGColor {
        sampleRamp(primaryPatchDepthRamp, factor: farFactor)
    }

    func secondaryPatchColor(farFactor: Double) -> CGColor {
        sampleRamp(secondaryPatchDepthRamp, factor: farFactor)
    }

    private func sampleRamp(_ ramp: [CGColor], factor: Double) -> CGColor {
        guard !ramp.isEmpty else { return baseCoat }
        let t = AngleMath.clamp(factor, min: 0.0, max: 1.0)
        let idx = min(ramp.count - 1, max(0, Int((t * Double(ramp.count - 1)).rounded())))
        return ramp[idx]
    }

    private static func cg(_ c: CatRGBA) -> CGColor {
        CGColor(red: c.r, green: c.g, blue: c.b, alpha: c.a)
    }

    private static func lerpCG(_ a: CatRGBA, _ b: CatRGBA, t: Double) -> CGColor {
        let u = AngleMath.clamp(t, min: 0.0, max: 1.0)
        return CGColor(
            red: a.r + (b.r - a.r) * u,
            green: a.g + (b.g - a.g) * u,
            blue: a.b + (b.b - a.b) * u,
            alpha: a.a + (b.a - a.a) * u
        )
    }
}

/// Depth-sortable Layer 3 render unit stored in pre-allocated frame buffers.
private struct DepthRenderUnit {
    enum Payload {
        case spine(farFactor: Double)
        case limb(limbIndex: Int, isFront: Bool, farFactor: Double)
        case tailSegment(range: ClosedRange<Int>, farFactor: Double, includesTip: Bool)
        case ear(isLeft: Bool, farFactor: Double)
        case head
    }

    var sortDepth: Double
    var payload: Payload
}

/// Transparent CoreGraphics view rendering the procedural 23° top-down 3D sticker cat
/// using a 5-layer seamless fusion pipeline with zero per-segment inner outlines and zero per-frame buffer churn.
@MainActor
final class CatRendererView: NSView {
    var onDisplayLinkTick: ((_ timestamp: CFTimeInterval) -> Void)?

    private var pose: CatPose?
    private var subpixelOffset: CGPoint = .zero
    private var paletteID: CatPaletteID = .apricotCream
    private var sizePreset: CatSizePreset = .medium
    private var cgPalette = ResolvedCGPalette(.apricotCream)

    private var displayLink: CADisplayLink?
    private var proxy: DisplayLinkProxy?
    private var currentTier: RefreshTier = .active

    // Pre-allocated scratch buffers reused every frame (zero per-frame heap array churn)
    private var projectedSpinePoints: [ProjectedPoint] = []
    private var scaledSpineRadii: [CGFloat] = []
    private var projectedTailPoints: [ProjectedPoint] = []
    private var scaledTailRadii: [CGFloat] = []
    private var smoothTailPoints: [CGPoint] = []
    private var smoothTailRadii: [CGFloat] = []
    private var smoothTailDepths: [Double] = []
    private var tailLeftEdge: [CGPoint] = []
    private var tailRightEdge: [CGPoint] = []
    private var renderUnits: [DepthRenderUnit] = []
    private var projectedLimbs: [(root: ProjectedPoint, joint: ProjectedPoint, paw: ProjectedPoint, rUpper: CGFloat, rLower: CGFloat, rPaw: CGFloat)] = []

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        projectedSpinePoints.reserveCapacity(16)
        scaledSpineRadii.reserveCapacity(16)
        projectedTailPoints.reserveCapacity(16)
        scaledTailRadii.reserveCapacity(16)
        smoothTailPoints.reserveCapacity(36)
        smoothTailRadii.reserveCapacity(36)
        smoothTailDepths.reserveCapacity(36)
        tailLeftEdge.reserveCapacity(36)
        tailRightEdge.reserveCapacity(36)
        renderUnits.reserveCapacity(16)
        projectedLimbs.reserveCapacity(4)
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

    // MARK: - 5-Layer Seamless 3D Sticker Render Pipeline

    private func draw3DStickerCat(pose: CatPose, in ctx: CGContext) {
        let scale = sizePreset.scaleFactor
        let projection = Projection3D(elevationDegrees: 23.0, scale: scale)
        let sk = pose.skeleton
        let centerX = bounds.midX + subpixelOffset.x
        let centerY = bounds.midY + subpixelOffset.y

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: centerY)

        // Prepare reusable projected spine, smooth tail ribbon, limbs, and depth units
        let catBounds = prepareFrameGeometry(skeleton: sk, projection: projection, scale: scale)
        let headDepth = projection.project(sk.head).viewDepth

        // Layer 1: Soft radial-gradient feathered ground shadow & micro paw contact shadows (z = 0)
        drawSoftGroundShadows(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // Layer 2: Unified seamless die-cut white sticker silhouette (+ <=0.7pt outer soft transition)
        drawStickerBackingPass(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // Background orbiting dizzy stars (behind the head in 3D space)
        drawOrbitingStars(pose.particles, headDepth: headDepth, drawFrontSide: false, projection: projection, scale: scale, in: ctx)

        // Layer 3: Unified zero-stroke volumetric fill + clipped fur markings + unified global lighting
        drawUnifiedVolumetricCatLayer(skeleton: sk, projection: projection, scale: scale, catBounds: catBounds, in: ctx)

        // Layer 4: Minimal restrained open structure & rim highlight arcs (never closed rings)
        drawRestrainedStructureArcs(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // Layer 5: Clean 3D facial features, foreground orbiting stars, and floating mood particles
        draw3DFacialFeatures(skeleton: sk, projection: projection, scale: scale, in: ctx)
        drawOrbitingStars(pose.particles, headDepth: headDepth, drawFrontSide: true, projection: projection, scale: scale, in: ctx)
        drawFloatingParticles(pose.particles, projection: projection, scale: scale, in: ctx)

        ctx.restoreGState()
    }

    // MARK: - Geometry Preparation (Reusable Buffers)

    private func prepareFrameGeometry(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double
    ) -> CGRect {
        projectedSpinePoints.removeAll(keepingCapacity: true)
        scaledSpineRadii.removeAll(keepingCapacity: true)
        projectedTailPoints.removeAll(keepingCapacity: true)
        scaledTailRadii.reserveCapacity(16)
        scaledTailRadii.removeAll(keepingCapacity: true)
        smoothTailPoints.removeAll(keepingCapacity: true)
        smoothTailRadii.removeAll(keepingCapacity: true)
        smoothTailDepths.removeAll(keepingCapacity: true)
        projectedLimbs.removeAll(keepingCapacity: true)
        renderUnits.removeAll(keepingCapacity: true)

        var minX = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude

        func includeCircle(_ pt: CGPoint, radius: CGFloat) {
            minX = min(minX, pt.x - radius)
            maxX = max(maxX, pt.x + radius)
            minY = min(minY, pt.y - radius)
            maxY = max(maxY, pt.y + radius)
        }

        // 1. High-density spine projection (fallback to 4 core joints if empty)
        if sk.spinePoints.count >= 2 && sk.spinePoints.count == sk.spineRadii.count {
            for i in 0..<sk.spinePoints.count {
                let p = projection.project(sk.spinePoints[i])
                let r = CGFloat(sk.spineRadii[i] * scale)
                projectedSpinePoints.append(p)
                scaledSpineRadii.append(r)
                includeCircle(p.screen, radius: r)
            }
        } else {
            let fallbackPts = [sk.rump, sk.torso, sk.chest, sk.neck]
            let fallbackRadii = [sk.rumpRadius, sk.torsoRadius, sk.chestRadius, 6.6]
            for i in 0..<fallbackPts.count {
                let p = projection.project(fallbackPts[i])
                let r = CGFloat(fallbackRadii[i] * scale)
                projectedSpinePoints.append(p)
                scaledSpineRadii.append(r)
                includeCircle(p.screen, radius: r)
            }
        }

        let rumpDepth = projectedSpinePoints.first?.viewDepth ?? 0
        let chestDepth = projectedSpinePoints[max(0, projectedSpinePoints.count - 2)].viewDepth
        let neckDepth = projectedSpinePoints.last?.viewDepth ?? chestDepth
        var spineDepthSum = 0.0
        for p in projectedSpinePoints {
            spineDepthSum += p.viewDepth
        }
        let spineMeanDepth = spineDepthSum / Double(max(1, projectedSpinePoints.count))

        renderUnits.append(DepthRenderUnit(sortDepth: spineMeanDepth, payload: .spine(farFactor: 0.0)))

        // 2. 4 IK Limbs sorted cleanly relative to their spine attachment depth
        let limbs: [(limb: CatLimbPose, isFront: Bool, refDepth: Double)] = [
            (sk.frontLeftLeg, true, chestDepth),
            (sk.frontRightLeg, true, chestDepth),
            (sk.backLeftLeg, false, rumpDepth),
            (sk.backRightLeg, false, rumpDepth)
        ]

        for (idx, entry) in limbs.enumerated() {
            let pRoot = projection.project(entry.limb.root)
            let pJoint = projection.project(entry.limb.joint)
            let pPaw = projection.project(entry.limb.paw)
            let rUpper = CGFloat(entry.limb.upperRadius * scale)
            let rLower = CGFloat(entry.limb.lowerRadius * scale)
            let rPaw = CGFloat(entry.limb.pawRadius * scale)

            projectedLimbs.append((pRoot, pJoint, pPaw, rUpper, rLower, rPaw))
            includeCircle(pRoot.screen, radius: rUpper)
            includeCircle(pJoint.screen, radius: rLower)
            includeCircle(pPaw.screen, radius: rPaw)

            let meanDepth = (pRoot.viewDepth + pJoint.viewDepth + pPaw.viewDepth) / 3.0
            let depthDelta = meanDepth - entry.refDepth
            let isFar = depthDelta > 0.25
            let farFactor = AngleMath.clamp((depthDelta - 0.35) / 4.8, min: 0.0, max: 1.0)
            // Enforce clean painter order relative to spine attachment while keeping far/near separation
            let sortDepth = isFar
                ? max(spineMeanDepth + 0.8, meanDepth)
                : min(spineMeanDepth - 0.8, meanDepth)
            renderUnits.append(DepthRenderUnit(
                sortDepth: sortDepth,
                payload: .limb(limbIndex: idx, isFront: entry.isFront, farFactor: farFactor)
            ))
        }

        // 3. Smooth Catmull-Rom continuous tail ribbon
        let tailCount = min(sk.tailPoints.count, sk.tailRadii.count)
        for i in 0..<tailCount {
            projectedTailPoints.append(projection.project(sk.tailPoints[i]))
            scaledTailRadii.append(CGFloat(sk.tailRadii[i] * scale))
        }
        upsampleSmoothTail(subdivisions: 3)
        for i in 0..<smoothTailPoints.count {
            includeCircle(smoothTailPoints[i], radius: smoothTailRadii[i])
        }

        if smoothTailPoints.count >= 2 {
            let n = smoothTailPoints.count
            let minTailDepth = smoothTailDepths.min() ?? rumpDepth
            let maxTailDepth = smoothTailDepths.max() ?? rumpDepth
            let crossesSpine = minTailDepth < spineMeanDepth && maxTailDepth > spineMeanDepth

            if !crossesSpine {
                let avgTailDepth = smoothTailDepths.reduce(0.0, +) / Double(n)
                let farFactor = AngleMath.clamp((avgTailDepth - rumpDepth - 0.8) / 5.5, min: 0.0, max: 1.0)
                renderUnits.append(DepthRenderUnit(
                    sortDepth: avgTailDepth,
                    payload: .tailSegment(range: 0...(n - 1), farFactor: farFactor, includesTip: true)
                ))
            } else {
                // Split into 3 overlapping C1-continuous sub-ribbons when curling around the body
                let split1 = min(n - 2, n / 3)
                let split2 = min(n - 2, (2 * n) / 3)
                let ranges: [(ClosedRange<Int>, Bool)] = [
                    (0...split1, false),
                    (split1...split2, false),
                    (split2...(n - 1), true)
                ]
                for (range, isTip) in ranges where range.lowerBound < range.upperBound {
                    var sum = 0.0
                    for idx in range {
                        sum += smoothTailDepths[idx]
                    }
                    let avg = sum / Double(range.count)
                    let farFactor = AngleMath.clamp((avg - rumpDepth - 0.8) / 5.5, min: 0.0, max: 1.0)
                    renderUnits.append(DepthRenderUnit(
                        sortDepth: avg,
                        payload: .tailSegment(range: range, farFactor: farFactor, includesTip: isTip)
                    ))
                }
            }
        }

        // 4. Head & 2 Ears
        let pHead = projection.project(sk.head)
        let pLeftCheek = projection.project(sk.leftCheek)
        let pRightCheek = projection.project(sk.rightCheek)
        let pMuzzle = projection.project(sk.muzzle)

        let hr = CGFloat(sk.headRadius * scale)
        let cr = CGFloat(sk.cheekRadius * scale)
        let mr = CGFloat(sk.muzzleRadius * scale)

        includeCircle(pHead.screen, radius: hr)
        includeCircle(pLeftCheek.screen, radius: cr)
        includeCircle(pRightCheek.screen, radius: cr)
        includeCircle(pMuzzle.screen, radius: mr)

        let headSortDepth = pHead.viewDepth <= neckDepth + 0.5
            ? min(spineMeanDepth - 1.5, pHead.viewDepth)
            : max(spineMeanDepth + 1.5, pHead.viewDepth)
        renderUnits.append(DepthRenderUnit(sortDepth: headSortDepth, payload: .head))

        let ears: [(ear: CatEarPose, isLeft: Bool)] = [(sk.leftEar, true), (sk.rightEar, false)]
        for entry in ears {
            let pOuter = projection.project(entry.ear.baseOuter)
            let pInner = projection.project(entry.ear.baseInner)
            let pTip = projection.project(entry.ear.tip)
            includeCircle(pOuter.screen, radius: CGFloat(2.0 * scale))
            includeCircle(pInner.screen, radius: CGFloat(2.0 * scale))
            includeCircle(pTip.screen, radius: CGFloat(2.0 * scale))

            let earCenterY = (entry.ear.baseOuter.y + entry.ear.baseInner.y + entry.ear.tip.y) / 3.0
            let earTowardCamera = -(earCenterY - sk.head.y)
            let earDepth = (pOuter.viewDepth + pInner.viewDepth + pTip.viewDepth) / 3.0
            let deltaFromHead = earDepth - pHead.viewDepth
            let farFactor = AngleMath.clamp((deltaFromHead - 0.5) / 4.2, min: 0.0, max: 1.0)

            // Only draw ear in front of head when it sits on the near profile side of the skull;
            // in front, 3/4-front, and back views let the rounded cranium overlap the ear root cleanly.
            let isNearProfileEar = earTowardCamera > 2.8
            let earSortDepth = isNearProfileEar
                ? min(headSortDepth - 0.35, earDepth)
                : max(headSortDepth + 0.35, earDepth)
            renderUnits.append(DepthRenderUnit(
                sortDepth: earSortDepth,
                payload: .ear(isLeft: entry.isLeft, farFactor: farFactor)
            ))
        }

        // Painter's algorithm: descending depth (farthest drawn first, nearest drawn last)
        renderUnits.sort { $0.sortDepth > $1.sortDepth }

        guard minX.isFinite, maxX.isFinite, minY.isFinite, maxY.isFinite, maxX >= minX, maxY >= minY else {
            return bounds.offsetBy(dx: -bounds.midX, dy: -bounds.midY)
        }
        let pad = CGFloat(10.0 * scale)
        return CGRect(
            x: minX - pad,
            y: minY - pad,
            width: (maxX - minX) + pad * 2.0,
            height: (maxY - minY) + pad * 2.0
        )
    }

    private func upsampleSmoothTail(subdivisions: Int) {
        let count = projectedTailPoints.count
        guard count >= 2 else { return }

        for i in 0..<(count - 1) {
            let p0 = projectedTailPoints[max(0, i - 1)]
            let p1 = projectedTailPoints[i]
            let p2 = projectedTailPoints[i + 1]
            let p3 = projectedTailPoints[min(count - 1, i + 2)]

            let r0 = scaledTailRadii[max(0, i - 1)]
            let r1 = scaledTailRadii[i]
            let r2 = scaledTailRadii[i + 1]
            let r3 = scaledTailRadii[min(count - 1, i + 2)]

            let stepCount = (i == count - 2) ? subdivisions + 1 : subdivisions
            for s in 0..<stepCount {
                let u = CGFloat(s) / CGFloat(subdivisions)
                let u2 = u * u
                let u3 = u2 * u

                let x = 0.5 * (
                    (2 * p1.screen.x) +
                    (-p0.screen.x + p2.screen.x) * u +
                    (2 * p0.screen.x - 5 * p1.screen.x + 4 * p2.screen.x - p3.screen.x) * u2 +
                    (-p0.screen.x + 3 * p1.screen.x - 3 * p2.screen.x + p3.screen.x) * u3
                )
                let y = 0.5 * (
                    (2 * p1.screen.y) +
                    (-p0.screen.y + p2.screen.y) * u +
                    (2 * p0.screen.y - 5 * p1.screen.y + 4 * p2.screen.y - p3.screen.y) * u2 +
                    (-p0.screen.y + 3 * p1.screen.y - 3 * p2.screen.y + p3.screen.y) * u3
                )
                let rawR = 0.5 * (
                    (2 * r1) +
                    (-r0 + r2) * u +
                    (2 * r0 - 5 * r1 + 4 * r2 - r3) * u2 +
                    (-r0 + 3 * r1 - 3 * r2 + r3) * u3
                )
                let r = max(min(r1, r2) * 0.88, min(max(r1, r2) * 1.06, rawR))
                let d = p1.viewDepth + (p2.viewDepth - p1.viewDepth) * Double(u)

                smoothTailPoints.append(CGPoint(x: x.isFinite ? x : p1.screen.x, y: y.isFinite ? y : p1.screen.y))
                smoothTailRadii.append(r.isFinite ? r : r1)
                smoothTailDepths.append(d.isFinite ? d : p1.viewDepth)
            }
        }
    }

    // MARK: - Layer 1: Soft Feathered Radial Ground Shadow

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

        if let bodyGrad = cgPalette.bodyShadowGradient, rx > 1, ry > 1 {
            ctx.saveGState()
            ctx.translateBy(x: center2D.x, y: center2D.y)
            ctx.rotate(by: skeleton.bodyYaw)
            ctx.scaleBy(x: rx, y: ry)
            ctx.setAlpha(shadowAlpha)
            ctx.drawRadialGradient(
                bodyGrad,
                startCenter: .zero,
                startRadius: 0,
                endCenter: .zero,
                endRadius: 1.0,
                options: []
            )
            ctx.restoreGState()
        }

        // Micro contact gradients beneath planted paws
        if let pawGrad = cgPalette.pawShadowGradient {
            let paws = [
                skeleton.frontLeftLeg.paw,
                skeleton.frontRightLeg.paw,
                skeleton.backLeftLeg.paw,
                skeleton.backRightLeg.paw
            ]
            for paw in paws {
                let heightFade = max(0.0, 1.0 - max(0.0, paw.z - 2.45) * 0.18)
                guard heightFade > 0.10 else { continue }
                let pt = projection.projectGroundShadow(paw)
                let prx = CGFloat(3.6 * scale * (0.75 + 0.25 * heightFade))
                let pry = CGFloat(2.1 * scale * (0.75 + 0.25 * heightFade))
                ctx.saveGState()
                ctx.translateBy(x: pt.x, y: pt.y)
                ctx.scaleBy(x: prx, y: pry)
                ctx.setAlpha(CGFloat(heightFade))
                ctx.drawRadialGradient(
                    pawGrad,
                    startCenter: .zero,
                    startRadius: 0,
                    endCenter: .zero,
                    endRadius: 1.0,
                    options: []
                )
                ctx.restoreGState()
            }
        }
    }

    // MARK: - Layer 2: Seamless White Sticker Silhouette + Subtle Outer Halo

    private func drawStickerBackingPass(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let whiteBorder = CGFloat(4.2 * scale)
        fillUnifiedSilhouette(
            skeleton: sk,
            projection: projection,
            scale: scale,
            inflation: whiteBorder,
            color: cgPalette.stickerBorder,
            in: ctx
        )

        // Ultra-subtle outer rim transition (<= 0.7pt) between white backing and Layer 3 body.
        // Because Layer 3 draws opaquely at inflation=0 over the interior, zero internal seams can appear.
        let rimWidth: CGFloat
        switch paletteID {
        case .calicoRagdoll:
            rimWidth = CGFloat(0.70 * scale)
        case .apricotCream:
            rimWidth = CGFloat(0.45 * scale)
        case .smokyBlue:
            rimWidth = CGFloat(0.35 * scale)
        }
        fillUnifiedSilhouette(
            skeleton: sk,
            projection: projection,
            scale: scale,
            inflation: rimWidth,
            color: cgPalette.outerRimTint,
            in: ctx
        )
    }

    private func fillUnifiedSilhouette(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        inflation: CGFloat,
        color: CGColor,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        ctx.setFillColor(color)
        ctx.setStrokeColor(color)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 1. Continuous spine silhouette
        if projectedSpinePoints.count >= 2 {
            let spinePath = buildUnifiedSpinePath(inflation: inflation)
            ctx.addPath(spinePath)
            ctx.fillPath()
        }

        // 2. 4 IK Limbs
        for limb in projectedLimbs {
            fillTaperedCapsule(a: limb.root.screen, ra: limb.rUpper + inflation, b: limb.joint.screen, rb: limb.rLower + inflation, in: ctx)
            fillTaperedCapsule(a: limb.joint.screen, ra: limb.rLower + inflation, b: limb.paw.screen, rb: limb.rPaw * 0.92 + inflation, in: ctx)
            let pr = limb.rPaw + inflation
            ctx.fillEllipse(in: CGRect(x: limb.paw.screen.x - pr, y: limb.paw.screen.y - pr, width: pr * 2, height: pr * 2))
        }

        // 3. Single continuous smooth closed tail ribbon
        if smoothTailPoints.count >= 2 {
            let tailPath = buildTailRibbonPath(range: 0...(smoothTailPoints.count - 1), inflation: inflation)
            ctx.addPath(tailPath)
            ctx.fillPath()
        }

        // 4. Head, Cheeks & Muzzle
        let pHead = projection.project(sk.head).screen
        let pLeftCheek = projection.project(sk.leftCheek).screen
        let pRightCheek = projection.project(sk.rightCheek).screen
        let pMuzzle = projection.project(sk.muzzle).screen

        let hr = CGFloat(sk.headRadius * scale) + inflation
        let cr = CGFloat(sk.cheekRadius * scale) + inflation
        let mr = CGFloat(sk.muzzleRadius * scale) + inflation

        ctx.fillEllipse(in: CGRect(x: pHead.x - hr, y: pHead.y - hr, width: hr * 2, height: hr * 2))
        ctx.fillEllipse(in: CGRect(x: pLeftCheek.x - cr, y: pLeftCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pRightCheek.x - cr, y: pRightCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr, y: pMuzzle.y - mr, width: mr * 2, height: mr * 2))

        // 5. Left & Right rounded ears
        for ear in [sk.leftEar, sk.rightEar] {
            let pOuter = projection.project(ear.baseOuter).screen
            let pInner = projection.project(ear.baseInner).screen
            let pTip = projection.project(ear.tip).screen
            let earPath = buildRoundedEarPath(baseOuter: pOuter, baseInner: pInner, tip: pTip)
            ctx.addPath(earPath)
            ctx.fillPath()
            if inflation > 0.01 {
                ctx.setLineWidth(inflation * 2.0)
                ctx.addPath(earPath)
                ctx.strokePath()
            }
        }

        ctx.restoreGState()
    }

    // MARK: - Layer 3: Unified Zero-Stroke Volumetric Body + Clipped Markings + Global Lighting

    private func drawUnifiedVolumetricCatLayer(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        catBounds: CGRect,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        ctx.beginTransparencyLayer(in: catBounds, auxiliaryInfo: nil)

        for unit in renderUnits {
            switch unit.payload {
            case .spine:
                drawSculptedSpine(skeleton: sk, projection: projection, scale: scale, in: ctx)

            case let .limb(limbIndex, _, farFactor):
                drawVolumetricLimb(limbIndex: limbIndex, farFactor: farFactor, scale: scale, in: ctx)

            case let .tailSegment(range, farFactor, includesTip):
                drawVolumetricTailRibbon(range: range, farFactor: farFactor, includesTip: includesTip, scale: scale, in: ctx)

            case let .ear(isLeft, farFactor):
                drawVolumetricEar(
                    ear: isLeft ? sk.leftEar : sk.rightEar,
                    isLeft: isLeft,
                    farFactor: farFactor,
                    projection: projection,
                    scale: scale,
                    in: ctx
                )

            case .head:
                drawVolumetricHead(skeleton: sk, projection: projection, scale: scale, in: ctx)
            }
        }

        // Unified Global 3D Volume Lighting clipped strictly inside the fused cat silhouette (.sourceAtop)
        ctx.setBlendMode(.sourceAtop)
        let keyCenter = CGPoint(
            x: catBounds.minX + catBounds.width * 0.28,
            y: catBounds.maxY - catBounds.height * 0.26
        )
        let keyRadius = max(catBounds.width, catBounds.height) * 0.85
        if let keyGrad = cgPalette.globalKeyLightGradient {
            ctx.drawRadialGradient(
                keyGrad,
                startCenter: keyCenter,
                startRadius: 0,
                endCenter: keyCenter,
                endRadius: keyRadius,
                options: []
            )
        }

        let shadeCenter = CGPoint(
            x: catBounds.maxX - catBounds.width * 0.22,
            y: catBounds.minY + catBounds.height * 0.20
        )
        let shadeRadius = max(catBounds.width, catBounds.height) * 0.78
        if let shadeGrad = cgPalette.globalAmbientShadeGradient {
            ctx.drawRadialGradient(
                shadeGrad,
                startCenter: shadeCenter,
                startRadius: 0,
                endCenter: shadeCenter,
                endRadius: shadeRadius,
                options: []
            )
        }

        ctx.setBlendMode(.normal)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    private func drawSculptedSpine(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        guard projectedSpinePoints.count >= 2 else { return }
        let spinePath = buildUnifiedSpinePath(inflation: 0)
        let spineBox = spinePath.boundingBoxOfPath.insetBy(dx: -4, dy: -4)

        ctx.saveGState()
        ctx.beginTransparencyLayer(in: spineBox, auxiliaryInfo: nil)

        // 1. Unified zero-stroke base coat fill
        ctx.setFillColor(cgPalette.baseCoat)
        ctx.addPath(spinePath)
        ctx.fillPath()

        // 2. Clipped spine fur markings & chest highlight (.sourceAtop)
        ctx.setBlendMode(.sourceAtop)

        // Underbelly soft volume shadow
        let underPos = projection.project(sk.torso - sk.bodyUp * 4.5).screen
        let underRx = CGFloat(14.5 * scale)
        let underRy = CGFloat(8.5 * scale)
        ctx.setFillColor(cgPalette.underShade)
        ctx.fillEllipse(in: CGRect(x: underPos.x - underRx, y: underPos.y - underRy, width: underRx * 2, height: underRy * 2))

        // Palette-specific sculpted spine markings
        switch paletteID {
        case .apricotCream:
            // Warm apricot hip/rump glow
            let rumpSpot = projection.project(sk.rump + sk.bodyUp * 2.5).screen
            let rr = CGFloat(8.2 * scale)
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.saveGState()
            ctx.setAlpha(0.55)
            ctx.fillEllipse(in: CGRect(x: rumpSpot.x - rr, y: rumpSpot.y - rr * 0.85, width: rr * 2, height: rr * 1.7))
            ctx.restoreGState()

            // Soft-focus caramel tabby dorsal stripes wrapping smoothly over spine
            let dorsalNormal = (sk.bodyUp * 0.88 + sk.bodyForward * 0.12).normalized()
            if projection.facingDot(dorsalNormal) > -0.35 && sk.spinePoints.count >= 8 {
                ctx.setLineCap(.round)
                for idx in [1, 3, 5, 7] where idx < sk.spinePoints.count {
                    let pt = sk.spinePoints[idx]
                    let r = sk.spineRadii[idx]
                    let top3D = pt + sk.bodyUp * (r * 0.62)
                    let left3D = top3D + sk.bodyLeft * (r * 0.64) - sk.bodyUp * (r * 0.18)
                    let right3D = top3D - sk.bodyLeft * (r * 0.64) - sk.bodyUp * (r * 0.18)

                    let pTop = projection.project(top3D).screen
                    let pL = projection.project(left3D).screen
                    let pR = projection.project(right3D).screen

                    // Soft outer caramel bloom
                    ctx.setStrokeColor(cgPalette.stripeSoftGlow)
                    ctx.setLineWidth(CGFloat(4.2 * scale))
                    ctx.move(to: pL)
                    ctx.addQuadCurve(to: pR, control: pTop)
                    ctx.strokePath()

                    // Inner caramel tabby band
                    ctx.setStrokeColor(cgPalette.stripeAccent)
                    ctx.setLineWidth(CGFloat(2.2 * scale))
                    ctx.move(to: pL)
                    ctx.addQuadCurve(to: pR, control: pTop)
                    ctx.strokePath()
                }
            }

            // Cream milk-white chest bib
            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)

        case .calicoRagdoll:
            // Large organic ginger-orange shoulder/back patch
            let orangePos = projection.project(sk.torso - sk.bodyLeft * 3.2 + sk.bodyUp * 3.4 + sk.bodyForward * 2.8).screen
            let orx = CGFloat(8.6 * scale)
            let ory = CGFloat(6.8 * scale)
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: orangePos.x - orx, y: orangePos.y - ory, width: orx * 2, height: ory * 2))

            // Large organic cocoa hip/back patch
            let cocoaPos = projection.project(sk.rump + sk.bodyLeft * 3.4 + sk.bodyUp * 2.8 - sk.bodyForward * 1.2).screen
            let crx = CGFloat(8.2 * scale)
            let cry = CGFloat(6.6 * scale)
            ctx.setFillColor(cgPalette.secondaryPatch)
            ctx.fillEllipse(in: CGRect(x: cocoaPos.x - crx, y: cocoaPos.y - cry, width: crx * 2, height: cry * 2))

            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)

        case .smokyBlue:
            // Velvety slate dorsal saddle shading
            let backPos = projection.project(sk.torso + sk.bodyUp * 4.2).screen
            let brx = CGFloat(11.5 * scale)
            let bry = CGFloat(6.8 * scale)
            ctx.saveGState()
            ctx.setAlpha(0.55)
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: backPos.x - brx, y: backPos.y - bry, width: brx * 2, height: bry * 2))
            ctx.restoreGState()

            // Crisp milk-white chest tuft
            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }

        // Upper-back sculpted velvety sheen (soft radial gradient, no hard highlight edge)
        if let rimGrad = cgPalette.softRimGradient {
            let topSheen = projection.project(sk.torso + sk.bodyUp * 5.2 + sk.bodyLeft * 1.5).screen
            let srx = CGFloat(11.5 * scale)
            let sry = CGFloat(6.2 * scale)
            ctx.saveGState()
            ctx.translateBy(x: topSheen.x, y: topSheen.y)
            ctx.scaleBy(x: srx, y: sry)
            ctx.setAlpha(0.65)
            ctx.drawRadialGradient(rimGrad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1.0, options: [])
            ctx.restoreGState()
        }

        ctx.setBlendMode(.normal)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    private func drawChestBib(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let chestNormal = (sk.bodyForward * 0.85 - sk.bodyUp * 0.35).normalized()
        guard projection.facingDot(chestNormal) > -0.35 else { return }

        let bibPos = projection.project(sk.chest + sk.bodyForward * 4.6 - sk.bodyUp * 1.2).screen
        let rx = CGFloat(5.8 * scale)
        let ry = CGFloat(5.2 * scale)
        ctx.setFillColor(cgPalette.bellyHighlight)
        ctx.fillEllipse(in: CGRect(x: bibPos.x - rx, y: bibPos.y - ry, width: rx * 2, height: ry * 2))
    }

    private func drawVolumetricLimb(
        limbIndex: Int,
        farFactor: Double,
        scale: Double,
        in ctx: CGContext
    ) {
        guard limbIndex < projectedLimbs.count else { return }
        let limb = projectedLimbs[limbIndex]
        let coat = cgPalette.coatColor(farFactor: farFactor)
        let pawGlove = cgPalette.pawHighlightColor(farFactor: farFactor)

        ctx.saveGState()
        ctx.setFillColor(coat)
        fillTaperedCapsule(a: limb.root.screen, ra: limb.rUpper, b: limb.joint.screen, rb: limb.rLower, in: ctx)
        fillTaperedCapsule(a: limb.joint.screen, ra: limb.rLower, b: limb.paw.screen, rb: limb.rPaw * 0.92, in: ctx)
        ctx.fillEllipse(in: CGRect(
            x: limb.paw.screen.x - limb.rPaw,
            y: limb.paw.screen.y - limb.rPaw,
            width: limb.rPaw * 2,
            height: limb.rPaw * 2
        ))

        // Cute milk-white paw sock clipped inside the paw sphere (zero outer dark ring)
        let pr = limb.rPaw
        ctx.addEllipse(in: CGRect(x: limb.paw.screen.x - pr, y: limb.paw.screen.y - pr, width: pr * 2, height: pr * 2))
        ctx.clip()

        ctx.setFillColor(pawGlove)
        ctx.fillEllipse(in: CGRect(
            x: limb.paw.screen.x - pr * 0.92,
            y: limb.paw.screen.y - pr * 0.95,
            width: pr * 1.84,
            height: pr * 1.62
        ))

        // Delicate soft toe dimple ticks (restrained, open, low contrast)
        ctx.setStrokeColor(cgPalette.occlusionArc)
        ctx.setLineWidth(CGFloat(0.75 * scale))
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: limb.paw.screen.x - pr * 0.28, y: limb.paw.screen.y - pr * 0.72))
        ctx.addLine(to: CGPoint(x: limb.paw.screen.x - pr * 0.28, y: limb.paw.screen.y - pr * 0.34))
        ctx.move(to: CGPoint(x: limb.paw.screen.x + pr * 0.28, y: limb.paw.screen.y - pr * 0.72))
        ctx.addLine(to: CGPoint(x: limb.paw.screen.x + pr * 0.28, y: limb.paw.screen.y - pr * 0.34))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawVolumetricTailRibbon(
        range: ClosedRange<Int>,
        farFactor: Double,
        includesTip: Bool,
        scale: Double,
        in ctx: CGContext
    ) {
        guard smoothTailPoints.count >= 2, range.lowerBound < range.upperBound else { return }
        let ribbonPath = buildTailRibbonPath(range: range, inflation: 0)

        ctx.saveGState()
        ctx.addPath(ribbonPath)
        ctx.clip()

        ctx.setFillColor(cgPalette.coatColor(farFactor: farFactor))
        ctx.fill(ribbonPath.boundingBoxOfPath.insetBy(dx: -2, dy: -2))

        // Soft color band near tail tip (clipped inside continuous ribbon path)
        if includesTip {
            let total = smoothTailPoints.count
            let tipStart = max(range.lowerBound, Int(Double(total) * 0.68))
            let tipColor = paletteID == .calicoRagdoll
                ? cgPalette.secondaryPatchColor(farFactor: farFactor)
                : cgPalette.primaryPatchColor(farFactor: farFactor)
            ctx.setFillColor(tipColor)
            for idx in tipStart..<total {
                let pt = smoothTailPoints[idx]
                let r = smoothTailRadii[idx] * 1.15
                let alpha = CGFloat(AngleMath.clamp(Double(idx - tipStart + 1) / Double(max(1, total - tipStart)), min: 0.2, max: 1.0))
                ctx.saveGState()
                ctx.setAlpha(alpha)
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
                ctx.restoreGState()
            }
        }

        // Subtle continuous ridge highlight along tail upper curve (softened near tip)
        if range.upperBound - range.lowerBound >= 1 {
            ctx.saveGState()
            ctx.setAlpha(includesTip && paletteID == .calicoRagdoll ? 0.16 : 0.28)
            ctx.setStrokeColor(cgPalette.rimHighlight)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(CGFloat(1.0 * scale))
            for idx in range.lowerBound...range.upperBound {
                let pt = smoothTailPoints[idx]
                let offsetPt = CGPoint(x: pt.x - smoothTailRadii[idx] * 0.16, y: pt.y + smoothTailRadii[idx] * 0.34)
                if idx == range.lowerBound {
                    ctx.move(to: offsetPt)
                } else {
                    ctx.addLine(to: offsetPt)
                }
            }
            ctx.strokePath()
            ctx.restoreGState()
        }

        ctx.restoreGState()
    }

    private func drawVolumetricEar(
        ear: CatEarPose,
        isLeft: Bool,
        farFactor: Double,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let pOuter = projection.project(ear.baseOuter).screen
        let pInner = projection.project(ear.baseInner).screen
        let pTip = projection.project(ear.tip).screen
        let showInner = projection.facingDot(ear.frontNormal) > 0.08
        let earPath = buildRoundedEarPath(baseOuter: pOuter, baseInner: pInner, tip: pTip)

        let usesPrimaryPatch = isLeft && (paletteID == .apricotCream || paletteID == .calicoRagdoll)
        let usesSecondaryPatch = !isLeft && paletteID == .calicoRagdoll

        let tipColor: CGColor
        if usesPrimaryPatch {
            tipColor = cgPalette.primaryPatchColor(farFactor: farFactor)
        } else if usesSecondaryPatch {
            tipColor = cgPalette.secondaryPatchColor(farFactor: farFactor)
        } else {
            tipColor = cgPalette.coatColor(farFactor: farFactor)
        }

        ctx.saveGState()
        ctx.addPath(earPath)
        ctx.clip()

        // Smooth fur gradient from tip color down into skull base coat so ear embeds organically
        if usesPrimaryPatch, let grad = cgPalette.primaryEarGradient(farFactor: farFactor) {
            let baseMid = CGPoint(x: (pOuter.x + pInner.x) * 0.5, y: (pOuter.y + pInner.y) * 0.5)
            ctx.drawLinearGradient(grad, start: pTip, end: baseMid, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else if usesSecondaryPatch, let grad = cgPalette.secondaryEarGradient(farFactor: farFactor) {
            let baseMid = CGPoint(x: (pOuter.x + pInner.x) * 0.5, y: (pOuter.y + pInner.y) * 0.5)
            ctx.drawLinearGradient(grad, start: pTip, end: baseMid, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        } else {
            ctx.setFillColor(tipColor)
            ctx.fill(earPath.boundingBoxOfPath)
        }

        // Soft rounded pink inner ear pocket when facing camera
        if showInner {
            let centroid = CGPoint(
                x: (pOuter.x + pInner.x + pTip.x) / 3.0,
                y: (pOuter.y + pInner.y + pTip.y) / 3.0
            )
            let inset = { (p: CGPoint, t: CGFloat) -> CGPoint in
                CGPoint(x: p.x + (centroid.x - p.x) * t, y: p.y + (centroid.y - p.y) * t)
            }
            let innerPath = buildRoundedEarPath(
                baseOuter: inset(pOuter, 0.36),
                baseInner: inset(pInner, 0.36),
                tip: inset(pTip, 0.30)
            )
            ctx.setFillColor(cgPalette.innerEar)
            ctx.addPath(innerPath)
            ctx.fillPath()
        }

        ctx.restoreGState()
        _ = scale
    }

    private func drawVolumetricHead(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let pHead = projection.project(sk.head).screen
        let pLeftCheek = projection.project(sk.leftCheek).screen
        let pRightCheek = projection.project(sk.rightCheek).screen
        let pMuzzle = projection.project(sk.muzzle).screen

        let hr = CGFloat(sk.headRadius * scale)
        let cr = CGFloat(sk.cheekRadius * scale)
        let mr = CGFloat(sk.muzzleRadius * scale)

        let headBox = CGRect(
            x: min(pHead.x - hr, min(pLeftCheek.x - cr, pRightCheek.x - cr)) - 4,
            y: min(pHead.y - hr, min(pLeftCheek.y - cr, min(pRightCheek.y - cr, pMuzzle.y - mr))) - 4,
            width: max(pHead.x + hr, max(pLeftCheek.x + cr, pRightCheek.x + cr)) - min(pHead.x - hr, min(pLeftCheek.x - cr, pRightCheek.x - cr)) + 8,
            height: max(pHead.y + hr, max(pLeftCheek.y + cr, pRightCheek.y + cr)) - min(pHead.y - hr, min(pLeftCheek.y - cr, min(pRightCheek.y - cr, pMuzzle.y - mr))) + 8
        )

        ctx.saveGState()
        ctx.beginTransparencyLayer(in: headBox, auxiliaryInfo: nil)

        // 1. Unified zero-stroke head + cheeks + muzzle base coat fill
        ctx.setFillColor(cgPalette.baseCoat)
        ctx.fillEllipse(in: CGRect(x: pHead.x - hr, y: pHead.y - hr, width: hr * 2, height: hr * 2))
        ctx.fillEllipse(in: CGRect(x: pLeftCheek.x - cr, y: pLeftCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pRightCheek.x - cr, y: pRightCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr, y: pMuzzle.y - mr, width: mr * 2, height: mr * 2))

        // 2. Clipped facial patches, muzzle cream, forehead markings, and jaw shade (.sourceAtop)
        ctx.setBlendMode(.sourceAtop)

        // Soft jaw/under-cheek ambient shading
        ctx.setFillColor(cgPalette.underShade)
        ctx.fillEllipse(in: CGRect(
            x: pHead.x - hr * 0.85,
            y: pHead.y - hr * 1.15,
            width: hr * 1.70,
            height: hr * 0.85
        ))

        // 3D asymmetric crown fur patch (soft feathered on apricot/smoky, organic sculpted on calico)
        let crownPatch3D = sk.head + sk.headLeft * 5.8 + sk.headUp * 5.0 + sk.headForward * 1.0
        let crownPatch2D = projection.project(crownPatch3D).screen
        let patchR = CGFloat(7.2 * scale)
        if paletteID == .calicoRagdoll {
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: crownPatch2D.x - patchR, y: crownPatch2D.y - patchR * 0.9, width: patchR * 2, height: patchR * 1.8))

            let rightPatch3D = sk.head - sk.headLeft * 6.0 + sk.headUp * 4.6 - sk.headForward * 1.0
            let rightPatch2D = projection.project(rightPatch3D).screen
            let r2 = CGFloat(6.0 * scale)
            ctx.setFillColor(cgPalette.secondaryPatch)
            ctx.fillEllipse(in: CGRect(x: rightPatch2D.x - r2, y: rightPatch2D.y - r2 * 0.92, width: r2 * 2, height: r2 * 1.84))
        } else if let patchGrad = cgPalette.softPrimaryPatchGradient {
            ctx.saveGState()
            if paletteID == .smokyBlue {
                ctx.setAlpha(0.55)
            }
            ctx.drawRadialGradient(
                patchGrad,
                startCenter: crownPatch2D,
                startRadius: 0,
                endCenter: crownPatch2D,
                endRadius: patchR * 1.15,
                options: []
            )
            ctx.restoreGState()
        }

        // Forehead tabby stripes (apricot tabby prominent, misty blue subtle)
        let foreheadNormal = (sk.headForward * 0.65 + sk.headUp * 0.76).normalized()
        if projection.facingDot(foreheadNormal) > 0.05 && paletteID != .calicoRagdoll {
            ctx.saveGState()
            if paletteID == .smokyBlue {
                ctx.setAlpha(0.45)
            }
            ctx.setStrokeColor(cgPalette.stripeAccent)
            ctx.setLineWidth(CGFloat(1.45 * scale))
            ctx.setLineCap(.round)
            for lat in [-2.2, 0.0, 2.2] {
                let top3D = sk.head + sk.headForward * 5.2 + sk.headUp * 7.8 + sk.headLeft * lat
                let bot3D = sk.head + sk.headForward * 7.8 + sk.headUp * (lat == 0 ? 4.2 : 5.0) + sk.headLeft * lat
                let pTop = projection.project(top3D).screen
                let pBot = projection.project(bot3D).screen
                ctx.move(to: pTop)
                ctx.addLine(to: pBot)
            }
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Soft cream muzzle highlight pad (front & side views only)
        if projection.facingDot(sk.headForward) > -0.12 {
            ctx.setFillColor(cgPalette.bellyHighlight)
            ctx.fillEllipse(in: CGRect(
                x: pMuzzle.x - mr * 0.92,
                y: pMuzzle.y - mr * 0.88,
                width: mr * 1.84,
                height: mr * 1.56
            ))
        }

        // Upper-left cranium volumetric highlight (soft feathered radial glow)
        if let rimGrad = cgPalette.softRimGradient {
            let glowCenter = CGPoint(x: pHead.x - hr * 0.28, y: pHead.y + hr * 0.45)
            ctx.saveGState()
            ctx.translateBy(x: glowCenter.x, y: glowCenter.y)
            ctx.scaleBy(x: hr * 0.72, y: hr * 0.48)
            ctx.drawRadialGradient(rimGrad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1.0, options: [])
            ctx.restoreGState()
        }

        ctx.setBlendMode(.normal)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    // MARK: - Layer 4: Minimal Restrained Open Structure & Rim Highlight Arcs

    private func drawRestrainedStructureArcs(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let pHead = projection.project(sk.head)
        let pNeck = projection.project(sk.neck)
        let pMuzzle = projection.project(sk.muzzle).screen
        let hr = CGFloat(sk.headRadius * scale)
        let mr = CGFloat(sk.muzzleRadius * scale)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 1. Chin / cheek-over-chest soft cast arc when head overlaps chest/neck in front or 3/4 view
        if pHead.viewDepth < pNeck.viewDepth - 0.5 && projection.facingDot(sk.headForward) > -0.15 {
            let chinCenter = CGPoint(x: pMuzzle.x, y: pMuzzle.y - mr * 0.78)
            let arcSpan = CGFloat(5.2 * scale)
            ctx.setStrokeColor(cgPalette.occlusionArc)
            ctx.setLineWidth(CGFloat(1.30 * scale))
            ctx.move(to: CGPoint(x: chinCenter.x - arcSpan, y: chinCenter.y + CGFloat(1.2 * scale)))
            ctx.addQuadCurve(
                to: CGPoint(x: chinCenter.x + arcSpan, y: chinCenter.y + CGFloat(1.2 * scale)),
                control: CGPoint(x: chinCenter.x, y: chinCenter.y - CGFloat(1.5 * scale))
            )
            ctx.strokePath()
        }

        // 2. Delicate upper-left cranium rim highlight arc hugging outer edge (crisp on Misty Blue)
        let rimRadius = hr * 0.94
        ctx.setStrokeColor(cgPalette.rimArcHighlight)
        ctx.setLineWidth(CGFloat((paletteID == .smokyBlue ? 1.35 : 0.95) * scale))
        ctx.addArc(
            center: pHead.screen,
            radius: rimRadius,
            startAngle: .pi * 0.65,
            endAngle: .pi * 0.90,
            clockwise: false
        )
        ctx.strokePath()

        // 3. Subtle tail-overlap or active paw-swipe separation arc
        if sk.behaviorState == .pawLeft || sk.behaviorState == .pawRight || sk.behaviorState == .pawBoth {
            let activeIdx = (sk.behaviorState == .pawRight) ? 1 : 0
            if activeIdx < projectedLimbs.count {
                let paw = projectedLimbs[activeIdx].paw.screen
                let pr = projectedLimbs[activeIdx].rPaw
                ctx.setStrokeColor(cgPalette.occlusionArc)
                ctx.setLineWidth(CGFloat(1.05 * scale))
                ctx.addArc(
                    center: paw,
                    radius: pr * 0.92,
                    startAngle: .pi * 1.15,
                    endAngle: .pi * 1.75,
                    clockwise: false
                )
                ctx.strokePath()
            }
        } else if smoothTailPoints.count >= 12 {
            let rumpDepth = projectedSpinePoints.first?.viewDepth ?? 0
            let midIdx = smoothTailPoints.count / 2
            if smoothTailDepths[midIdx] < rumpDepth - 1.0 {
                let p0 = smoothTailPoints[midIdx - 2]
                let p1 = smoothTailPoints[midIdx]
                let p2 = smoothTailPoints[midIdx + 2]
                let r = smoothTailRadii[midIdx] * 0.82
                ctx.setStrokeColor(cgPalette.rimArcHighlight)
                ctx.setLineWidth(CGFloat(0.95 * scale))
                ctx.move(to: CGPoint(x: p0.x, y: p0.y + r))
                ctx.addQuadCurve(
                    to: CGPoint(x: p2.x, y: p2.y + r),
                    control: CGPoint(x: p1.x, y: p1.y + r * 1.15)
                )
                ctx.strokePath()
            }
        }

        ctx.restoreGState()
    }

    // MARK: - Layer 5: Clean 3D Facial Features & Mood Particles

    private func draw3DFacialFeatures(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let f = sk.headForward
        let l = sk.headLeft
        let u = sk.headUp

        // 1. Soft radial-feathered rosy cheeks
        for side in [1.0, -1.0] {
            let cheekPos = sk.head + f * 6.8 + l * (6.2 * side) - u * 2.2
            let cheekNormal = (f * 0.72 + l * (0.68 * side) - u * 0.08).normalized()
            let vis = projection.facingDot(cheekNormal)
            if vis > 0.08, let blushGrad = cgPalette.blushGradient {
                let pt = projection.project(cheekPos).screen
                let w = CGFloat(4.6 * scale * (0.45 + 0.55 * vis))
                let h = CGFloat(2.8 * scale)
                ctx.saveGState()
                ctx.translateBy(x: pt.x, y: pt.y)
                ctx.scaleBy(x: w * 0.5, y: h * 0.5)
                ctx.drawRadialGradient(blushGrad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1.0, options: [])
                ctx.restoreGState()
            }
        }

        // 2. Expressive 3D Eyes (amber-gold iris for Smoky Blue, glossy dark eyes for Apricot/Calico)
        for side in [1.0, -1.0] {
            let eyePos = sk.head + f * 8.7 + l * (4.1 * side) + u * 0.9
            let eyeNormal = (f * 0.88 + l * (0.44 * side) + u * 0.12).normalized()
            let vis = projection.facingDot(eyeNormal)
            if vis > 0.04 {
                let pt = projection.project(eyePos).screen
                draw3DEye(
                    at: pt,
                    visibility: vis,
                    expression: sk.expression,
                    eyeOpenness: sk.eyeOpenness,
                    gazeOffset: sk.gazeOffset,
                    scale: scale,
                    in: ctx
                )
            }
        }

        // 3. Cute Coral Nose
        let nosePos = sk.head + f * 10.5 - u * 1.4
        let noseVis = projection.facingDot((f * 0.98 - u * 0.15).normalized())
        if noseVis > 0.05 {
            let pt = projection.project(nosePos).screen
            let nw = CGFloat(2.4 * scale * (0.4 + 0.6 * noseVis))
            let nh = CGFloat(1.7 * scale)
            ctx.saveGState()
            ctx.setFillColor(cgPalette.nose)
            ctx.move(to: CGPoint(x: pt.x - nw * 0.5, y: pt.y + nh * 0.3))
            ctx.addLine(to: CGPoint(x: pt.x + nw * 0.5, y: pt.y + nh * 0.3))
            ctx.addLine(to: CGPoint(x: pt.x, y: pt.y - nh * 0.7))
            ctx.closePath()
            ctx.fillPath()
            ctx.restoreGState()
        }

        // 4. Clean "w" Mouth
        let mouthPos = sk.head + f * 9.9 - u * 3.1
        let mouthVis = projection.facingDot((f * 0.92 - u * 0.25).normalized())
        if mouthVis > 0.08 {
            let pt = projection.project(mouthPos).screen
            let mw = CGFloat(2.4 * scale * (0.45 + 0.55 * mouthVis))
            let mh = CGFloat(1.4 * scale)
            ctx.saveGState()
            ctx.setStrokeColor(cgPalette.outline)
            ctx.setLineWidth(CGFloat(1.15 * scale))
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: pt.x - mw, y: pt.y))
            ctx.addQuadCurve(to: CGPoint(x: pt.x, y: pt.y + mh * 0.35), control: CGPoint(x: pt.x - mw * 0.5, y: pt.y - mh))
            ctx.addQuadCurve(to: CGPoint(x: pt.x + mw, y: pt.y), control: CGPoint(x: pt.x + mw * 0.5, y: pt.y - mh))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 5. Delicate 3D Whiskers
        ctx.saveGState()
        ctx.setStrokeColor(cgPalette.whisker)
        ctx.setLineWidth(CGFloat(0.85 * scale))
        ctx.setLineCap(.round)
        for side in [1.0, -1.0] {
            let sideNormal = (f * 0.55 + l * (0.83 * side)).normalized()
            if projection.facingDot(sideNormal) > -0.18 {
                let root1 = projection.project(sk.head + f * 7.6 + l * (6.2 * side) - u * 1.4).screen
                let tip1 = projection.project(sk.head + f * 6.4 + l * (12.6 * side) - u * 0.6).screen
                let root2 = projection.project(sk.head + f * 7.4 + l * (6.3 * side) - u * 2.8).screen
                let tip2 = projection.project(sk.head + f * 6.0 + l * (12.2 * side) - u * 3.6).screen
                ctx.move(to: root1)
                ctx.addLine(to: tip1)
                ctx.move(to: root2)
                ctx.addLine(to: tip2)
            }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func draw3DEye(
        at center: CGPoint,
        visibility: Double,
        expression: CatFacialExpression,
        eyeOpenness: Double,
        gazeOffset: CGPoint,
        scale: Double,
        in ctx: CGContext
    ) {
        let foreshorten = CGFloat(0.38 + 0.62 * AngleMath.clamp(visibility, min: 0, max: 1))
        let w = CGFloat(4.3 * scale) * foreshorten
        let h = CGFloat(5.0 * scale)

        ctx.saveGState()
        switch expression {
        case .happy:
            ctx.setStrokeColor(cgPalette.outline)
            ctx.setLineWidth(CGFloat(1.45 * scale))
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: center.x - w * 0.55, y: center.y - h * 0.12))
            ctx.addQuadCurve(
                to: CGPoint(x: center.x + w * 0.55, y: center.y - h * 0.12),
                control: CGPoint(x: center.x, y: center.y + h * 0.55)
            )
            ctx.strokePath()

        case .blink, .sleepy:
            ctx.setStrokeColor(cgPalette.outline)
            ctx.setLineWidth(CGFloat(1.4 * scale))
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: center.x - w * 0.52, y: center.y))
            ctx.addQuadCurve(
                to: CGPoint(x: center.x + w * 0.52, y: center.y),
                control: CGPoint(x: center.x, y: center.y - h * 0.35)
            )
            ctx.strokePath()

        case .dizzy:
            ctx.setStrokeColor(cgPalette.outline)
            ctx.setLineWidth(CGFloat(1.15 * scale))
            ctx.setLineCap(.round)
            let turns = 2.0
            let steps = 18
            for step in 0...steps {
                let t = CGFloat(step) / CGFloat(steps)
                let angle = t * CGFloat.pi * 2.0 * CGFloat(turns)
                let r = t * (min(w, h) * 0.52)
                let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                if step == 0 {
                    ctx.move(to: pt)
                } else {
                    ctx.addLine(to: pt)
                }
            }
            ctx.strokePath()

        case .normal:
            let openH = h * CGFloat(max(0.24, eyeOpenness))
            let pupilShift = CGPoint(
                x: gazeOffset.x * CGFloat(0.75 * scale) * foreshorten,
                y: gazeOffset.y * CGFloat(0.55 * scale)
            )
            let eyeRect = CGRect(
                x: center.x - w * 0.5 + pupilShift.x * 0.35,
                y: center.y - openH * 0.5 + pupilShift.y * 0.35,
                width: w,
                height: openH
            )

            if let irisColor = cgPalette.eyeIris {
                // Luminous amber-gold outer iris with crisp dark pupil for Smoky Blue
                ctx.setFillColor(irisColor)
                ctx.fillEllipse(in: eyeRect)

                let pupilW = w * 0.68
                let pupilH = openH * 0.78
                let pupilRect = CGRect(
                    x: eyeRect.midX - pupilW * 0.5 + pupilShift.x * 0.18,
                    y: eyeRect.midY - pupilH * 0.5 + pupilShift.y * 0.18,
                    width: pupilW,
                    height: pupilH
                )
                ctx.setFillColor(cgPalette.outline)
                ctx.fillEllipse(in: pupilRect)
            } else {
                ctx.setFillColor(cgPalette.outline)
                ctx.fillEllipse(in: eyeRect)
            }

            if eyeOpenness > 0.45 {
                let spR = CGFloat(0.90 * scale) * min(1.0, foreshorten + 0.25)
                let spCenter = CGPoint(
                    x: eyeRect.midX - w * 0.16 + pupilShift.x * 0.35,
                    y: eyeRect.midY + openH * 0.18 + pupilShift.y * 0.35
                )
                ctx.setFillColor(cgPalette.sparkleWhite)
                ctx.fillEllipse(in: CGRect(x: spCenter.x - spR, y: spCenter.y - spR, width: spR * 2, height: spR * 2))

                // Tiny lower-right secondary catchlight for luminous depth
                let microR = spR * 0.46
                let microCenter = CGPoint(
                    x: eyeRect.midX + w * 0.17 + pupilShift.x * 0.25,
                    y: eyeRect.midY - openH * 0.18 + pupilShift.y * 0.25
                )
                ctx.fillEllipse(in: CGRect(x: microCenter.x - microR, y: microCenter.y - microR, width: microR * 2, height: microR * 2))
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Particles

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
            let s = CGFloat(particle.scale * scale)
            let alpha = CGFloat(AngleMath.clamp(particle.alpha, min: 0, max: 1))
            guard alpha > 0.02 else { continue }
            drawVectorStar(at: p.screen, radius: 4.8 * s, rotation: CGFloat(particle.rotation), alpha: alpha, in: ctx)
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
            let s = CGFloat(particle.scale * scale)
            let alpha = CGFloat(AngleMath.clamp(particle.alpha, min: 0, max: 1))
            guard alpha > 0.02 else { continue }

            switch particle.kind {
            case .sleepZ:
                drawVectorZ(at: p.screen, size: 6.2 * s, alpha: alpha, in: ctx)
            case .heart:
                drawVectorHeart(at: p.screen, size: 5.5 * s, alpha: alpha, rotation: CGFloat(particle.rotation), in: ctx)
            case .pawSpark:
                drawPawSpark(at: p.screen, size: 8.5 * s, alpha: alpha, rotation: CGFloat(particle.rotation), in: ctx)
            case .star:
                break
            }
        }
    }

    private func drawVectorZ(at center: CGPoint, size: CGFloat, alpha: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.setStrokeColor(cgPalette.sleepBlue)
        ctx.setLineWidth(max(1.3, size * 0.24))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        let h = size * 0.5
        ctx.move(to: CGPoint(x: center.x - h * 0.8, y: center.y + h))
        ctx.addLine(to: CGPoint(x: center.x + h * 0.8, y: center.y + h))
        ctx.addLine(to: CGPoint(x: center.x - h * 0.8, y: center.y - h))
        ctx.addLine(to: CGPoint(x: center.x + h * 0.8, y: center.y - h))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawVectorHeart(at center: CGPoint, size: CGFloat, alpha: CGFloat, rotation: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        ctx.setAlpha(alpha)
        ctx.setFillColor(cgPalette.heartPink)

        let s = size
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
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawVectorStar(at center: CGPoint, radius: CGFloat, rotation: CGFloat, alpha: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        ctx.setAlpha(alpha)

        let innerRadius = radius * 0.45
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
        ctx.setFillColor(cgPalette.starGold)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawPawSpark(at center: CGPoint, size: CGFloat, alpha: CGFloat, rotation: CGFloat, in ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rotation)
        ctx.setAlpha(alpha)
        ctx.setStrokeColor(cgPalette.starGold)
        ctx.setLineWidth(max(1.4, size * 0.16))
        ctx.setLineCap(.round)

        for i in 0..<6 {
            let angle = CGFloat(i) * (.pi / 3.0)
            let inner = size * 0.32
            let outer = size * 0.88
            ctx.move(to: CGPoint(x: cos(angle) * inner, y: sin(angle) * inner))
            ctx.addLine(to: CGPoint(x: cos(angle) * outer, y: sin(angle) * outer))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Unified Path & Geometry Builders

    /// Builds a winding-consistent (`CCW`) union path of all interpolated spine stations & tangent bridges.
    private func buildUnifiedSpinePath(inflation: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let count = projectedSpinePoints.count
        guard count > 0 else { return path }

        for i in 0..<count {
            let c = projectedSpinePoints[i].screen
            let r = max(0.5, scaledSpineRadii[i] + inflation)
            path.addArc(center: c, radius: r, startAngle: 0, endAngle: .pi * 2.0, clockwise: false)

            if i < count - 1 {
                let b = projectedSpinePoints[i + 1].screen
                let rb = max(0.5, scaledSpineRadii[i + 1] + inflation)
                appendCCWTangentQuad(a: c, ra: r, b: b, rb: rb, to: path)
            }
        }
        return path
    }

    private func appendCCWTangentQuad(a: CGPoint, ra: CGFloat, b: CGPoint, rb: CGFloat, to path: CGMutablePath) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let d = hypot(dx, dy)
        guard d > abs(ra - rb) + 0.05 else { return }

        let ux = dx / d
        let uy = dy / d
        let cosPhi = max(-1.0, min(1.0, (ra - rb) / d))
        let sinPhi = sqrt(max(0.0, 1.0 - cosPhi * cosPhi))

        let n1x = ux * cosPhi - uy * sinPhi
        let n1y = uy * cosPhi + ux * sinPhi
        let n2x = ux * cosPhi + uy * sinPhi
        let n2y = uy * cosPhi - ux * sinPhi

        let p0 = CGPoint(x: a.x + n1x * ra, y: a.y + n1y * ra)
        let p1 = CGPoint(x: b.x + n1x * rb, y: b.y + n1y * rb)
        let p2 = CGPoint(x: b.x + n2x * rb, y: b.y + n2y * rb)
        let p3 = CGPoint(x: a.x + n2x * ra, y: a.y + n2y * ra)

        let signedArea2 = (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x)
        if signedArea2 >= 0 {
            path.move(to: p0)
            path.addLine(to: p1)
            path.addLine(to: p2)
            path.addLine(to: p3)
        } else {
            path.move(to: p0)
            path.addLine(to: p3)
            path.addLine(to: p2)
            path.addLine(to: p1)
        }
        path.closeSubpath()
    }

    /// Builds a single smooth closed tapered ribbon `CGPath` along `smoothTailPoints[range]`
    /// using midpoint quadratic Bezier boundaries and semicircular caps.
    private func buildTailRibbonPath(range: ClosedRange<Int>, inflation: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let start = range.lowerBound
        let end = range.upperBound
        guard end > start, end < smoothTailPoints.count else { return path }

        tailLeftEdge.removeAll(keepingCapacity: true)
        tailRightEdge.removeAll(keepingCapacity: true)

        var fallbackTangent = CGPoint(x: 1, y: 0)
        for k in start...end {
            let pPrev = smoothTailPoints[max(start, k - 1)]
            let pNext = smoothTailPoints[min(end, k + 1)]
            let tx = pNext.x - pPrev.x
            let ty = pNext.y - pPrev.y
            let len = hypot(tx, ty)
            let tangent: CGPoint
            if len > 1e-4 {
                tangent = CGPoint(x: tx / len, y: ty / len)
                fallbackTangent = tangent
            } else {
                tangent = fallbackTangent
            }
            let nx = -tangent.y
            let ny = tangent.x
            let r = max(0.5, smoothTailRadii[k] + inflation)
            let p = smoothTailPoints[k]
            tailLeftEdge.append(CGPoint(x: p.x + nx * r, y: p.y + ny * r))
            tailRightEdge.append(CGPoint(x: p.x - nx * r, y: p.y - ny * r))
        }

        let localCount = tailLeftEdge.count
        guard localCount >= 2 else { return path }

        // Forward left side using midpoint quadratic spline
        path.move(to: tailLeftEdge[0])
        if localCount > 2 {
            for i in 1..<(localCount - 1) {
                let mid = CGPoint(
                    x: (tailLeftEdge[i].x + tailLeftEdge[i + 1].x) * 0.5,
                    y: (tailLeftEdge[i].y + tailLeftEdge[i + 1].y) * 0.5
                )
                path.addQuadCurve(to: mid, control: tailLeftEdge[i])
            }
        }
        path.addLine(to: tailLeftEdge[localCount - 1])

        // Semicircular tip cap
        let pEnd = smoothTailPoints[end]
        let rEnd = max(0.5, smoothTailRadii[end] + inflation)
        let tipStartAngle = atan2(tailLeftEdge[localCount - 1].y - pEnd.y, tailLeftEdge[localCount - 1].x - pEnd.x)
        let tipEndAngle = atan2(tailRightEdge[localCount - 1].y - pEnd.y, tailRightEdge[localCount - 1].x - pEnd.x)
        path.addArc(center: pEnd, radius: rEnd, startAngle: tipStartAngle, endAngle: tipEndAngle, clockwise: true)

        // Reverse right side using midpoint quadratic spline
        if localCount > 2 {
            for i in stride(from: localCount - 2, through: 1, by: -1) {
                let mid = CGPoint(
                    x: (tailRightEdge[i].x + tailRightEdge[i - 1].x) * 0.5,
                    y: (tailRightEdge[i].y + tailRightEdge[i - 1].y) * 0.5
                )
                path.addQuadCurve(to: mid, control: tailRightEdge[i])
            }
        }
        path.addLine(to: tailRightEdge[0])

        // Semicircular root cap
        let pStart = smoothTailPoints[start]
        let rStart = max(0.5, smoothTailRadii[start] + inflation)
        let rootStartAngle = atan2(tailRightEdge[0].y - pStart.y, tailRightEdge[0].x - pStart.x)
        let rootEndAngle = atan2(tailLeftEdge[0].y - pStart.y, tailLeftEdge[0].x - pStart.x)
        path.addArc(center: pStart, radius: rStart, startAngle: rootStartAngle, endAngle: rootEndAngle, clockwise: true)
        path.closeSubpath()

        // Ensure plump silhouette even when foreshortened straight into the camera
        for k in start...end {
            let r = max(0.5, smoothTailRadii[k] + inflation)
            if k < end {
                let segLen = hypot(smoothTailPoints[k + 1].x - smoothTailPoints[k].x, smoothTailPoints[k + 1].y - smoothTailPoints[k].y)
                if segLen < r * 0.75 {
                    let p = smoothTailPoints[k]
                    path.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                }
            }
        }

        return path
    }

    /// Builds a smooth organic cat ear contour with slightly curved flanks and rounded tip.
    private func buildRoundedEarPath(baseOuter: CGPoint, baseInner: CGPoint, tip: CGPoint) -> CGPath {
        let path = CGMutablePath()
        let baseMid = CGPoint(
            x: (baseOuter.x + baseInner.x) * 0.5,
            y: (baseOuter.y + baseInner.y) * 0.5
        )
        let outerCtrl = CGPoint(
            x: (baseOuter.x + tip.x) * 0.5 + (baseOuter.x - baseMid.x) * 0.16,
            y: (baseOuter.y + tip.y) * 0.5 + (tip.y - baseMid.y) * 0.12
        )
        let innerCtrl = CGPoint(
            x: (baseInner.x + tip.x) * 0.5 + (baseInner.x - baseMid.x) * 0.12,
            y: (baseInner.y + tip.y) * 0.5 + (tip.y - baseMid.y) * 0.10
        )
        let tipLeft = CGPoint(x: tip.x + (baseOuter.x - tip.x) * 0.14, y: tip.y + (baseOuter.y - tip.y) * 0.14)
        let tipRight = CGPoint(x: tip.x + (baseInner.x - tip.x) * 0.14, y: tip.y + (baseInner.y - tip.y) * 0.14)
        let baseCtrl = CGPoint(
            x: baseMid.x + (baseMid.x - tip.x) * 0.08,
            y: baseMid.y + (baseMid.y - tip.y) * 0.08
        )

        path.move(to: baseOuter)
        path.addQuadCurve(to: tipLeft, control: outerCtrl)
        path.addQuadCurve(to: tipRight, control: tip)
        path.addQuadCurve(to: baseInner, control: innerCtrl)
        path.addQuadCurve(to: baseOuter, control: baseCtrl)
        path.closeSubpath()
        return path
    }

    private func fillTaperedCapsule(a: CGPoint, ra: CGFloat, b: CGPoint, rb: CGFloat, in ctx: CGContext) {
        ctx.fillEllipse(in: CGRect(x: a.x - ra, y: a.y - ra, width: ra * 2, height: ra * 2))
        ctx.fillEllipse(in: CGRect(x: b.x - rb, y: b.y - rb, width: rb * 2, height: rb * 2))

        let dx = b.x - a.x
        let dy = b.y - a.y
        let d = hypot(dx, dy)
        guard d > abs(ra - rb) + 0.05 else { return }

        let ux = dx / d
        let uy = dy / d
        let cosPhi = max(-1.0, min(1.0, (ra - rb) / d))
        let sinPhi = sqrt(max(0.0, 1.0 - cosPhi * cosPhi))

        let n1x = ux * cosPhi - uy * sinPhi
        let n1y = uy * cosPhi + ux * sinPhi
        let n2x = ux * cosPhi + uy * sinPhi
        let n2y = uy * cosPhi - ux * sinPhi

        ctx.move(to: CGPoint(x: a.x + n1x * ra, y: a.y + n1y * ra))
        ctx.addLine(to: CGPoint(x: b.x + n1x * rb, y: b.y + n1y * rb))
        ctx.addLine(to: CGPoint(x: b.x + n2x * rb, y: b.y + n2y * rb))
        ctx.addLine(to: CGPoint(x: a.x + n2x * ra, y: a.y + n2y * ra))
        ctx.closePath()
        ctx.fillPath()
    }
}
