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
    let baseCoat: CGColor
    let bellyHighlight: CGColor
    let rimHighlight: CGColor
    let underShade: CGColor
    let depthShade: CGColor
    let primaryPatch: CGColor
    let secondaryPatch: CGColor
    let stripeAccent: CGColor
    let innerEar: CGColor
    let nose: CGColor
    let cheekBlush: CGColor
    let outline: CGColor
    let facialStroke: CGColor
    let whisker: CGColor
    let stickerBorder: CGColor
    let outerRimTint: CGColor
    let occlusionArc: CGColor
    let rimArcHighlight: CGColor
    let eyeIris: CGColor?
    let eyeStyle: CatEyeStyle
    let sparkleWhite: CGColor
    let heartPink: CGColor
    let starGold: CGColor
    let sleepGray: CGColor
    let shadowLayerColor: CGColor
    let meowMouthPink: CGColor
    let meowTonguePink: CGColor
    let bubbleInk: CGColor
    let spinnerDotBase: CGColor

    /// Pre-interpolated depth-darkening ramps (index 0 = full lit, last = clean far-side depth shade).
    let coatDepthRamp: [CGColor]
    let pawHighlightDepthRamp: [CGColor]
    let primaryPatchDepthRamp: [CGColor]
    let secondaryPatchDepthRamp: [CGColor]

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
        self.innerEar = Self.cg(p.innerEar)
        self.nose = Self.cg(p.nose)
        self.cheekBlush = Self.cg(p.cheekBlush)
        self.outline = Self.cg(p.outline)
        self.facialStroke = Self.cg(p.facialStroke)
        self.whisker = Self.cg(p.whisker)
        self.stickerBorder = Self.cg(p.stickerBorder)
        self.outerRimTint = Self.cg(p.outerRimTint)
        self.occlusionArc = Self.cg(p.occlusionArc)
        self.rimArcHighlight = Self.cg(p.rimArcHighlight)
        self.eyeIris = p.eyeIris.map(Self.cg)
        self.eyeStyle = p.eyeStyle
        self.sparkleWhite = CGColor(red: 1.0, green: 0.995, blue: 0.97, alpha: 0.96)
        self.heartPink = CGColor(red: 0.96, green: 0.42, blue: 0.54, alpha: 1.0)
        self.starGold = CGColor(red: 0.98, green: 0.74, blue: 0.18, alpha: 1.0)
        self.sleepGray = CGColor(red: 0.44, green: 0.47, blue: 0.53, alpha: 1.0)
        // 7-layer stacked translucent ground shadow (~0.0245/layer -> max ~16% cumulative alpha)
        self.shadowLayerColor = CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 1.0)
        self.meowMouthPink = CGColor(red: 0.93, green: 0.44, blue: 0.53, alpha: 1.0)
        self.meowTonguePink = CGColor(red: 0.99, green: 0.69, blue: 0.75, alpha: 1.0)
        self.bubbleInk = CGColor(red: 0.14, green: 0.15, blue: 0.19, alpha: 1.0)
        self.spinnerDotBase = id == .obsidian
            ? CGColor(red: 0.25, green: 0.27, blue: 0.34, alpha: 1.0)
            : CGColor(red: 0.28, green: 0.31, blue: 0.38, alpha: 1.0)

        let rampSteps = 8
        self.coatDepthRamp = (0..<rampSteps).map { idx in
            let t = Double(idx) / Double(rampSteps - 1)
            return Self.lerpCG(p.baseCoat, p.depthShade, t: t)
        }
        let pawFarTarget = CatRGBA(
            r: p.bellyHighlight.r * 0.87,
            g: p.bellyHighlight.g * 0.87,
            b: p.bellyHighlight.b * 0.88,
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
    private var paletteID: CatPaletteID = .obsidian
    private var sizePreset: CatSizePreset = .medium
    private var cgPalette = ResolvedCGPalette(.obsidian)
    private let meowFont: CTFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 11.5, nil)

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

        // Layer 1: 7-layer stacked translucent ground shadow & micro paw contact shadows (z = 0)
        drawSoftGroundShadows(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // Layer 2: Unified seamless die-cut warm-white (#F6F6F3) sticker silhouette
        drawStickerBackingPass(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // Background orbiting dizzy stars (behind the head in 3D space)
        drawOrbitingStars(pose.particles, headDepth: headDepth, drawFrontSide: false, projection: projection, scale: scale, in: ctx)

        // Layer 3: Unified zero-stroke matte volumetric fill + clipped crisp fur markings
        drawUnifiedVolumetricCatLayer(skeleton: sk, projection: projection, scale: scale, catBounds: catBounds, in: ctx)

        // Layer 4: Restrained open single-line occlusion rim arcs (>= 1px)
        drawRestrainedStructureArcs(skeleton: sk, projection: projection, scale: scale, in: ctx)

        // Layer 5: Expressive large 3D facial features, foreground stars, and warm-white sticker-outlined effects
        draw3DFacialFeatures(skeleton: sk, projection: projection, scale: scale, in: ctx)
        drawOrbitingStars(pose.particles, headDepth: headDepth, drawFrontSide: true, projection: projection, scale: scale, in: ctx)
        drawFloatingParticles(pose.particles, projection: projection, scale: scale, in: ctx)
        if sk.behaviorState == .purr {
            drawPurrShiverArcs(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }
        if sk.behaviorState == .waitThinking {
            drawWaitThinkingSpinner(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }
        if sk.behaviorState == .meow {
            drawMeowSpeechBubble(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }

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

    // MARK: - Layer 1: 7-Layer Stacked Translucent Ground Shadow (~16% peak alpha)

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

        // 7 concentric expanding ellipses: 1 - (1 - 0.0245)^7 ~= 15.94% (~16%) cumulative peak opacity
        if rx > 1, ry > 1 {
            let layers = 7
            let perLayerAlpha: CGFloat = 0.0245 * shadowAlpha
            ctx.saveGState()
            ctx.translateBy(x: center2D.x, y: center2D.y)
            ctx.rotate(by: skeleton.bodyYaw)
            ctx.setFillColor(cgPalette.shadowLayerColor)
            ctx.setAlpha(perLayerAlpha)
            for idx in 0..<layers {
                let t = CGFloat(idx) / CGFloat(layers - 1)
                let expand = 1.18 - t * 0.70 // 1.18 down to 0.48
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
            let prx = CGFloat(3.8 * scale * (0.75 + 0.25 * heightFade))
            let pry = CGFloat(2.2 * scale * (0.75 + 0.25 * heightFade))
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

    // MARK: - Layer 2: Seamless Warm-White (#F6F6F3) Sticker Silhouette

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

        // Subtle crisp outer rim separation within #F6F6F3 backing for light coats
        let rimWidth: CGFloat
        switch paletteID {
        case .obsidian:
            rimWidth = 0.0
        case .calicoRagdoll:
            rimWidth = CGFloat(0.55 * scale)
        case .apricotCream:
            rimWidth = CGFloat(0.35 * scale)
        case .smokyBlue:
            rimWidth = CGFloat(0.28 * scale)
        }
        if rimWidth > 0.01 {
            fillUnifiedSilhouette(
                skeleton: sk,
                projection: projection,
                scale: scale,
                inflation: rimWidth,
                color: cgPalette.outerRimTint,
                in: ctx
            )
        }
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

        // 1. Unified zero-stroke matte base coat fill
        ctx.setFillColor(cgPalette.baseCoat)
        ctx.addPath(spinePath)
        ctx.fillPath()

        // 2. Clipped crisp matte fur markings & chest/belly highlights (.sourceAtop)
        ctx.setBlendMode(.sourceAtop)

        switch paletteID {
        case .obsidian:
            // Sleek charcoal-velvet dorsal accent (matte, clean separation)
            let dorsalPos = projection.project(sk.torso + sk.bodyUp * 4.2).screen
            let drx = CGFloat(9.5 * scale)
            let dry = CGFloat(5.4 * scale)
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: dorsalPos.x - drx, y: dorsalPos.y - dry, width: drx * 2, height: dry * 2))
            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)

        case .apricotCream:
            // Crisp caramel tabby dorsal stripes wrapping cleanly over spine (no blurry glow)
            let dorsalNormal = (sk.bodyUp * 0.88 + sk.bodyForward * 0.12).normalized()
            if projection.facingDot(dorsalNormal) > -0.35 && sk.spinePoints.count >= 8 {
                ctx.setLineCap(.round)
                ctx.setStrokeColor(cgPalette.stripeAccent)
                ctx.setLineWidth(CGFloat(2.4 * scale))
                for idx in [1, 3, 5, 7] where idx < sk.spinePoints.count {
                    let pt = sk.spinePoints[idx]
                    let r = sk.spineRadii[idx]
                    let top3D = pt + sk.bodyUp * (r * 0.65)
                    let left3D = top3D + sk.bodyLeft * (r * 0.62) - sk.bodyUp * (r * 0.18)
                    let right3D = top3D - sk.bodyLeft * (r * 0.62) - sk.bodyUp * (r * 0.18)

                    let pTop = projection.project(top3D).screen
                    let pL = projection.project(left3D).screen
                    let pR = projection.project(right3D).screen

                    ctx.move(to: pL)
                    ctx.addQuadCurve(to: pR, control: pTop)
                    ctx.strokePath()
                }
            }
            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)

        case .calicoRagdoll:
            // Crisp ginger-orange shoulder/back block
            let orangePos = projection.project(sk.torso - sk.bodyLeft * 3.0 + sk.bodyUp * 3.2 + sk.bodyForward * 2.2).screen
            let orx = CGFloat(8.0 * scale)
            let ory = CGFloat(6.4 * scale)
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: orangePos.x - orx, y: orangePos.y - ory, width: orx * 2, height: ory * 2))

            // Crisp cocoa hip/back block
            let cocoaPos = projection.project(sk.rump + sk.bodyLeft * 3.1 + sk.bodyUp * 2.6 - sk.bodyForward * 1.0).screen
            let crx = CGFloat(7.8 * scale)
            let cry = CGFloat(6.2 * scale)
            ctx.setFillColor(cgPalette.secondaryPatch)
            ctx.fillEllipse(in: CGRect(x: cocoaPos.x - crx, y: cocoaPos.y - cry, width: crx * 2, height: cry * 2))

            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)

        case .smokyBlue:
            // Clean deeper slate dorsal saddle
            let backPos = projection.project(sk.torso + sk.bodyUp * 4.0).screen
            let brx = CGFloat(10.5 * scale)
            let bry = CGFloat(6.0 * scale)
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: backPos.x - brx, y: backPos.y - bry, width: brx * 2, height: bry * 2))
            drawChestBib(skeleton: sk, projection: projection, scale: scale, in: ctx)
        }

        // Exposed soft belly patch when flipped belly-up in dizzy state
        if sk.behaviorState == .dizzy {
            let bellyPos = projection.project(sk.torso - sk.bodyUp * 4.2).screen
            let rx = CGFloat(8.2 * scale)
            let ry = CGFloat(5.8 * scale)
            ctx.setFillColor(cgPalette.bellyHighlight)
            ctx.fillEllipse(in: CGRect(x: bellyPos.x - rx, y: bellyPos.y - ry, width: rx * 2, height: ry * 2))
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

        // Crisp matte color band near tail tip (clipped inside continuous ribbon path)
        if includesTip {
            let total = smoothTailPoints.count
            let tipStart = max(range.lowerBound, Int(Double(total) * 0.72))
            let tipColor = paletteID == .calicoRagdoll
                ? cgPalette.secondaryPatchColor(farFactor: farFactor)
                : cgPalette.primaryPatchColor(farFactor: farFactor)
            ctx.setFillColor(tipColor)
            for idx in tipStart..<total {
                let pt = smoothTailPoints[idx]
                let r = smoothTailRadii[idx] * 1.18
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2))
            }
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

        let earCoat: CGColor
        if usesPrimaryPatch {
            earCoat = cgPalette.primaryPatchColor(farFactor: farFactor)
        } else if usesSecondaryPatch {
            earCoat = cgPalette.secondaryPatchColor(farFactor: farFactor)
        } else {
            earCoat = cgPalette.coatColor(farFactor: farFactor)
        }

        ctx.saveGState()
        ctx.addPath(earPath)
        ctx.clip()

        // Crisp matte fill without blurry gradients
        ctx.setFillColor(earCoat)
        ctx.fill(earPath.boundingBoxOfPath)

        // Crisp rounded-triangle pink inner ear pocket when facing camera
        if showInner {
            let centroid = CGPoint(
                x: (pOuter.x + pInner.x + pTip.x) / 3.0,
                y: (pOuter.y + pInner.y + pTip.y) / 3.0
            )
            let inset = { (p: CGPoint, t: CGFloat) -> CGPoint in
                CGPoint(x: p.x + (centroid.x - p.x) * t, y: p.y + (centroid.y - p.y) * t)
            }
            let innerPath = buildRoundedEarPath(
                baseOuter: inset(pOuter, 0.34),
                baseInner: inset(pInner, 0.34),
                tip: inset(pTip, 0.28)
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

        // 1. Unified zero-stroke matte head + cheeks + muzzle base coat fill
        ctx.setFillColor(cgPalette.baseCoat)
        ctx.fillEllipse(in: CGRect(x: pHead.x - hr, y: pHead.y - hr, width: hr * 2, height: hr * 2))
        ctx.fillEllipse(in: CGRect(x: pLeftCheek.x - cr, y: pLeftCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pRightCheek.x - cr, y: pRightCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr, y: pMuzzle.y - mr, width: mr * 2, height: mr * 2))

        // 2. Crisp matte facial patches, muzzle highlight, and forehead tabby stripes (.sourceAtop)
        ctx.setBlendMode(.sourceAtop)

        let crownPatch3D = sk.head + sk.headLeft * 6.2 + sk.headUp * 5.6 + sk.headForward * 1.1
        let crownPatch2D = projection.project(crownPatch3D).screen
        let patchR = CGFloat(7.5 * scale)
        if paletteID == .calicoRagdoll {
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: crownPatch2D.x - patchR, y: crownPatch2D.y - patchR * 0.9, width: patchR * 2, height: patchR * 1.8))

            let rightPatch3D = sk.head - sk.headLeft * 6.2 + sk.headUp * 5.2 - sk.headForward * 1.0
            let rightPatch2D = projection.project(rightPatch3D).screen
            let r2 = CGFloat(6.2 * scale)
            ctx.setFillColor(cgPalette.secondaryPatch)
            ctx.fillEllipse(in: CGRect(x: rightPatch2D.x - r2, y: rightPatch2D.y - r2 * 0.92, width: r2 * 2, height: r2 * 1.84))
        } else if paletteID == .apricotCream {
            ctx.setFillColor(cgPalette.primaryPatch)
            ctx.fillEllipse(in: CGRect(x: crownPatch2D.x - patchR * 0.9, y: crownPatch2D.y - patchR * 0.8, width: patchR * 1.8, height: patchR * 1.6))
        }

        // Crisp forehead tabby stripes (apricot tabby prominent, misty blue subtle)
        let foreheadNormal = (sk.headForward * 0.65 + sk.headUp * 0.76).normalized()
        if projection.facingDot(foreheadNormal) > 0.05 && (paletteID == .apricotCream || paletteID == .smokyBlue) {
            ctx.saveGState()
            if paletteID == .smokyBlue {
                ctx.setAlpha(0.55)
            }
            ctx.setStrokeColor(cgPalette.stripeAccent)
            ctx.setLineWidth(CGFloat(1.7 * scale))
            ctx.setLineCap(.round)
            for lat in [-2.5, 0.0, 2.5] {
                let top3D = sk.head + sk.headForward * 5.8 + sk.headUp * 9.0 + sk.headLeft * lat
                let bot3D = sk.head + sk.headForward * 8.6 + sk.headUp * (lat == 0 ? 5.2 : 6.0) + sk.headLeft * lat
                let pTop = projection.project(top3D).screen
                let pBot = projection.project(bot3D).screen
                ctx.move(to: pTop)
                ctx.addLine(to: pBot)
            }
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Crisp cream/velvet muzzle pad (front & side views)
        if projection.facingDot(sk.headForward) > -0.12 {
            ctx.setFillColor(cgPalette.bellyHighlight)
            ctx.fillEllipse(in: CGRect(
                x: pMuzzle.x - mr * 0.94,
                y: pMuzzle.y - mr * 0.90,
                width: mr * 1.88,
                height: mr * 1.62
            ))
        }

        ctx.setBlendMode(.normal)
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    // MARK: - Layer 4: Restrained Open Single-Line Occlusion Rim Arcs (>= 1px)

    private func drawRestrainedStructureArcs(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let pHead = projection.project(sk.head)
        let pNeck = projection.project(sk.neck)
        let pMuzzle = projection.project(sk.muzzle).screen
        let mr = CGFloat(sk.muzzleRadius * scale)
        let rimWidth = max(1.0, CGFloat(1.20 * scale))

        ctx.saveGState()
        ctx.setStrokeColor(cgPalette.occlusionArc)
        ctx.setLineWidth(rimWidth)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 1. Chin-over-chest occlusion arc when head overlaps chest/neck in front or 3/4 view
        if pHead.viewDepth < pNeck.viewDepth - 0.4 && projection.facingDot(sk.headForward) > -0.15 {
            let chinCenter = CGPoint(x: pMuzzle.x, y: pMuzzle.y - mr * 0.84)
            let arcSpan = CGFloat(5.6 * scale)
            ctx.move(to: CGPoint(x: chinCenter.x - arcSpan, y: chinCenter.y + CGFloat(1.2 * scale)))
            ctx.addQuadCurve(
                to: CGPoint(x: chinCenter.x + arcSpan, y: chinCenter.y + CGFloat(1.2 * scale)),
                control: CGPoint(x: chinCenter.x, y: chinCenter.y - CGFloat(1.6 * scale))
            )
            ctx.strokePath()
        }

        // 2. Active front paw overlap arc OR raised tail crossing over rump
        if sk.behaviorState == .pawLeft || sk.behaviorState == .pawRight || sk.behaviorState == .pawBoth || sk.behaviorState == .dragPounce {
            let activeIdx = (sk.behaviorState == .pawRight) ? 1 : 0
            if activeIdx < projectedLimbs.count {
                let paw = projectedLimbs[activeIdx].paw.screen
                let pr = projectedLimbs[activeIdx].rPaw
                ctx.addArc(
                    center: paw,
                    radius: pr * 0.96,
                    startAngle: .pi * 1.12,
                    endAngle: .pi * 1.82,
                    clockwise: false
                )
                ctx.strokePath()
            }
        } else if smoothTailPoints.count >= 12 {
            let rumpDepth = projectedSpinePoints.first?.viewDepth ?? 0
            let midIdx = smoothTailPoints.count / 2
            if smoothTailDepths[midIdx] < rumpDepth - 0.8 {
                let p0 = smoothTailPoints[midIdx - 2]
                let p1 = smoothTailPoints[midIdx]
                let p2 = smoothTailPoints[midIdx + 2]
                let r = smoothTailRadii[midIdx] * 0.88
                ctx.move(to: CGPoint(x: p0.x, y: p0.y - r))
                ctx.addQuadCurve(
                    to: CGPoint(x: p2.x, y: p2.y - r),
                    control: CGPoint(x: p1.x, y: p1.y - r * 1.15)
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

        // 1. Clean matte rosy cheeks
        for side in [1.0, -1.0] {
            let cheekPos = sk.head + f * 7.8 + l * (6.8 * side) - u * 2.4
            let cheekNormal = (f * 0.72 + l * (0.68 * side) - u * 0.08).normalized()
            let vis = projection.facingDot(cheekNormal)
            if vis > 0.08 {
                let pt = projection.project(cheekPos).screen
                let w = CGFloat(4.8 * scale * (0.50 + 0.50 * vis))
                let h = CGFloat(2.9 * scale)
                ctx.saveGState()
                ctx.setFillColor(cgPalette.cheekBlush)
                ctx.setAlpha(CGFloat(AngleMath.clamp(vis, min: 0.25, max: 1.0)))
                ctx.fillEllipse(in: CGRect(x: pt.x - w * 0.5, y: pt.y - h * 0.5, width: w, height: h))
                ctx.restoreGState()
            }
        }

        // 2. Big, low-set, wide-spaced 3D Eyes (20-22% of head half-width)
        for side in [1.0, -1.0] {
            let eyePos = sk.head + f * 10.6 + l * (5.3 * side) + u * 0.4
            let eyeNormal = (f * 0.85 + l * (0.48 * side) + u * 0.08).normalized()
            let vis = projection.facingDot(eyeNormal)
            if vis > 0.02 {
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
        let nosePos = sk.head + f * 11.6 - u * 1.9
        let noseVis = projection.facingDot((f * 0.98 - u * 0.15).normalized())
        if noseVis > 0.05 {
            let pt = projection.project(nosePos).screen
            let nw = CGFloat(2.6 * scale * (0.4 + 0.6 * noseVis))
            let nh = CGFloat(1.8 * scale)
            ctx.saveGState()
            ctx.setFillColor(cgPalette.nose)
            ctx.move(to: CGPoint(x: pt.x - nw * 0.5, y: pt.y + nh * 0.3))
            ctx.addLine(to: CGPoint(x: pt.x + nw * 0.5, y: pt.y + nh * 0.3))
            ctx.addLine(to: CGPoint(x: pt.x, y: pt.y - nh * 0.7))
            ctx.closePath()
            ctx.fillPath()
            ctx.restoreGState()
        }

        // 4. Clean "w" Mouth OR Open Pink "MEOW!" Mouth with little tongue
        let mouthPos = sk.head + f * 11.0 - u * 3.7
        let mouthVis = projection.facingDot((f * 0.92 - u * 0.25).normalized())
        if mouthVis > 0.08 {
            let pt = projection.project(mouthPos).screen
            let foreshorten = CGFloat(0.45 + 0.55 * mouthVis)
            if sk.expression == .meow {
                let ow = CGFloat(3.4 * scale) * foreshorten
                let oh = CGFloat(3.6 * scale)
                let mouthRect = CGRect(x: pt.x - ow * 0.5, y: pt.y - oh * 0.65, width: ow, height: oh)
                ctx.saveGState()
                ctx.setFillColor(cgPalette.meowMouthPink)
                ctx.fillEllipse(in: mouthRect)

                // Little pink tongue tip at bottom of open mouth
                let tw = ow * 0.62
                let th = oh * 0.45
                ctx.setFillColor(cgPalette.meowTonguePink)
                ctx.fillEllipse(in: CGRect(
                    x: mouthRect.midX - tw * 0.5,
                    y: mouthRect.minY + oh * 0.06,
                    width: tw,
                    height: th
                ))

                ctx.setStrokeColor(cgPalette.facialStroke)
                ctx.setLineWidth(max(1.0, CGFloat(1.15 * scale)))
                ctx.strokeEllipse(in: mouthRect)
                ctx.restoreGState()
            } else {
                let mw = CGFloat(2.5 * scale) * foreshorten
                let mh = CGFloat(1.45 * scale)
                ctx.saveGState()
                ctx.setStrokeColor(cgPalette.facialStroke)
                ctx.setLineWidth(max(1.0, CGFloat(1.20 * scale)))
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.move(to: CGPoint(x: pt.x - mw, y: pt.y))
                ctx.addQuadCurve(to: CGPoint(x: pt.x, y: pt.y + mh * 0.35), control: CGPoint(x: pt.x - mw * 0.5, y: pt.y - mh))
                ctx.addQuadCurve(to: CGPoint(x: pt.x + mw, y: pt.y), control: CGPoint(x: pt.x + mw * 0.5, y: pt.y - mh))
                ctx.strokePath()
                ctx.restoreGState()
            }
        }

        // 5. Crisp 3D Whiskers
        ctx.saveGState()
        ctx.setStrokeColor(cgPalette.whisker)
        ctx.setLineWidth(max(0.85, CGFloat(0.92 * scale)))
        ctx.setLineCap(.round)
        for side in [1.0, -1.0] {
            let sideNormal = (f * 0.55 + l * (0.83 * side)).normalized()
            if projection.facingDot(sideNormal) > -0.18 {
                let root1 = projection.project(sk.head + f * 8.4 + l * (7.2 * side) - u * 1.7).screen
                let tip1 = projection.project(sk.head + f * 7.0 + l * (14.2 * side) - u * 0.8).screen
                let root2 = projection.project(sk.head + f * 8.2 + l * (7.3 * side) - u * 3.1).screen
                let tip2 = projection.project(sk.head + f * 6.6 + l * (13.8 * side) - u * 3.9).screen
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
        let foreshorten = CGFloat(0.42 + 0.58 * AngleMath.clamp(visibility, min: 0, max: 1))
        // Radius ~2.8 (21.5% of 13.0 head half-width) -> diameter 5.6
        let w = CGFloat(5.6 * scale) * foreshorten
        let h = CGFloat(6.1 * scale)

        ctx.saveGState()
        switch expression {
        case .happy:
            // Crisp upward smile arcs ^ ^
            ctx.setStrokeColor(cgPalette.facialStroke)
            ctx.setLineWidth(max(1.2, CGFloat(1.75 * scale)))
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: center.x - w * 0.52, y: center.y - h * 0.14))
            ctx.addQuadCurve(
                to: CGPoint(x: center.x + w * 0.52, y: center.y - h * 0.14),
                control: CGPoint(x: center.x, y: center.y + h * 0.58)
            )
            ctx.strokePath()

        case .blink, .sleepy:
            // Gentle downward sleeping arcs u u
            ctx.setStrokeColor(cgPalette.facialStroke)
            ctx.setLineWidth(max(1.2, CGFloat(1.60 * scale)))
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: center.x - w * 0.50, y: center.y + h * 0.05))
            ctx.addQuadCurve(
                to: CGPoint(x: center.x + w * 0.50, y: center.y + h * 0.05),
                control: CGPoint(x: center.x, y: center.y - h * 0.42)
            )
            ctx.strokePath()

        case .dizzy:
            // Crisp dizzy spirals @ @
            ctx.setStrokeColor(cgPalette.facialStroke)
            ctx.setLineWidth(max(1.1, CGFloat(1.30 * scale)))
            ctx.setLineCap(.round)
            let turns = 2.0
            let steps = 20
            for step in 0...steps {
                let t = CGFloat(step) / CGFloat(steps)
                let angle = t * CGFloat.pi * 2.0 * CGFloat(turns)
                let r = t * (min(w, h) * 0.50)
                let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
                if step == 0 {
                    ctx.move(to: pt)
                } else {
                    ctx.addLine(to: pt)
                }
            }
            ctx.strokePath()

        case .normal, .meow:
            let openH = h * CGFloat(max(0.24, eyeOpenness))
            let pupilShift = CGPoint(
                x: gazeOffset.x * CGFloat(0.85 * scale) * foreshorten,
                y: gazeOffset.y * CGFloat(0.60 * scale)
            )
            let eyeRect = CGRect(
                x: center.x - w * 0.5 + pupilShift.x * 0.32,
                y: center.y - openH * 0.5 + pupilShift.y * 0.32,
                width: w,
                height: openH
            )

            switch cgPalette.eyeStyle {
            case .cleanAmberOrb:
                // Obsidian signature: ultra-clean luminous amber-gold round orb/ring without cluttered pupils
                if let irisColor = cgPalette.eyeIris {
                    ctx.setFillColor(irisColor)
                    ctx.fillEllipse(in: eyeRect)

                    // Subtle inner warm-gold ring accent for crisp graphic depth
                    let ringRect = eyeRect.insetBy(dx: w * 0.19, dy: openH * 0.19)
                    if ringRect.width > 1.2 && ringRect.height > 1.2 {
                        ctx.setStrokeColor(CGColor(red: 0.85, green: 0.53, blue: 0.06, alpha: 0.55))
                        ctx.setLineWidth(max(0.85, CGFloat(0.95 * scale)))
                        ctx.strokeEllipse(in: ringRect)
                    }
                }
                if eyeOpenness > 0.45 {
                    let spR = CGFloat(0.95 * scale) * min(1.0, foreshorten + 0.25)
                    let spCenter = CGPoint(
                        x: eyeRect.midX - w * 0.18 + pupilShift.x * 0.25,
                        y: eyeRect.midY + openH * 0.20 + pupilShift.y * 0.25
                    )
                    ctx.setFillColor(cgPalette.sparkleWhite)
                    ctx.fillEllipse(in: CGRect(x: spCenter.x - spR, y: spCenter.y - spR, width: spR * 2, height: spR * 2))
                }

            case .pupilWithEyelid:
                if let irisColor = cgPalette.eyeIris {
                    ctx.setFillColor(irisColor)
                    ctx.fillEllipse(in: eyeRect)

                    let pupilW = w * 0.64
                    let pupilH = openH * 0.76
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

                // Crisp upper eyelid arc
                ctx.setStrokeColor(cgPalette.outline)
                ctx.setLineWidth(max(1.0, CGFloat(1.25 * scale)))
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: eyeRect.minX - w * 0.04, y: eyeRect.midY + openH * 0.12))
                ctx.addQuadCurve(
                    to: CGPoint(x: eyeRect.maxX + w * 0.04, y: eyeRect.midY + openH * 0.12),
                    control: CGPoint(x: eyeRect.midX, y: eyeRect.maxY + openH * 0.14)
                )
                ctx.strokePath()

                if eyeOpenness > 0.45 {
                    let spR = CGFloat(1.05 * scale) * min(1.0, foreshorten + 0.25)
                    let spCenter = CGPoint(
                        x: eyeRect.midX - w * 0.16 + pupilShift.x * 0.30,
                        y: eyeRect.midY + openH * 0.18 + pupilShift.y * 0.30
                    )
                    ctx.setFillColor(cgPalette.sparkleWhite)
                    ctx.fillEllipse(in: CGRect(x: spCenter.x - spR, y: spCenter.y - spR, width: spR * 2, height: spR * 2))
                }
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Particles & Comic Action Overlays (All with #F6F6F3 Sticker Border)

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
            drawVectorStar(at: p.screen, radius: 5.0 * s, rotation: CGFloat(particle.rotation), alpha: alpha, scale: scale, in: ctx)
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
                drawVectorZ(at: p.screen, size: 6.8 * s, alpha: alpha, scale: scale, in: ctx)
            case .heart:
                drawVectorHeart(at: p.screen, size: 5.8 * s, alpha: alpha, rotation: CGFloat(particle.rotation), scale: scale, in: ctx)
            case .pawSpark:
                drawPawSpark(at: p.screen, size: 9.2 * s, alpha: alpha, rotation: CGFloat(particle.rotation), scale: scale, in: ctx)
            case .star:
                break
            }
        }
    }

    private func drawVectorZ(at center: CGPoint, size: CGFloat, alpha: CGFloat, scale: Double, in ctx: CGContext) {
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

        // Warm-white (#F6F6F3) sticker outline behind gray Z
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(strokeW + CGFloat(3.0 * scale))
        addZPath()
        ctx.strokePath()

        ctx.setStrokeColor(cgPalette.sleepGray)
        ctx.setLineWidth(strokeW)
        addZPath()
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawVectorHeart(at center: CGPoint, size: CGFloat, alpha: CGFloat, rotation: CGFloat, scale: Double, in ctx: CGContext) {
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

        // Warm-white (#F6F6F3) sticker outline
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(CGFloat(2.8 * scale))
        addHeartPath()
        ctx.strokePath()

        ctx.setFillColor(cgPalette.heartPink)
        addHeartPath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawVectorStar(at center: CGPoint, radius: CGFloat, rotation: CGFloat, alpha: CGFloat, scale: Double, in ctx: CGContext) {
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

        // Warm-white (#F6F6F3) sticker outline
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(CGFloat(2.6 * scale))
        addStarPath()
        ctx.strokePath()

        ctx.setFillColor(cgPalette.starGold)
        addStarPath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawPawSpark(at center: CGPoint, size: CGFloat, alpha: CGFloat, rotation: CGFloat, scale: Double, in ctx: CGContext) {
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

        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(rayW + CGFloat(2.4 * scale))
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
        let phase = sk.actionProgress * .pi * 8.0
        let jitter = CGFloat(sin(phase) * 1.4 * scale)
        let bodySpan = CGFloat(18.5 * scale)
        let arcStroke = max(1.2, CGFloat(1.65 * scale))

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            for tier in 0..<2 {
                let xBase = pBody.x + s * (bodySpan + CGFloat(tier) * CGFloat(4.2 * scale)) + jitter * s
                let yMid = pBody.y + CGFloat(2.0 * scale) + CGFloat(tier) * CGFloat(1.2 * scale)
                let halfH = CGFloat((7.2 - Double(tier) * 2.0) * scale)
                let bend = s * CGFloat(3.4 * scale)

                let topPt = CGPoint(x: xBase - bend * 0.4, y: yMid + halfH)
                let botPt = CGPoint(x: xBase - bend * 0.4, y: yMid - halfH)
                let ctrl = CGPoint(x: xBase + bend, y: yMid)

                ctx.setStrokeColor(cgPalette.stickerBorder)
                ctx.setLineWidth(arcStroke + CGFloat(2.8 * scale))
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
        let center = CGPoint(x: pHead.x, y: max(pHead.y + CGFloat(20.0 * scale), earTopY + CGFloat(11.0 * scale)))
        let ringRadius = CGFloat(6.8 * scale)
        let dotCount = 8
        let spinPhase = CACurrentMediaTime() * 4.4

        ctx.saveGState()
        for idx in 0..<dotCount {
            let frac = Double(idx) / Double(dotCount)
            let angle = spinPhase - frac * .pi * 2.0
            let pt = CGPoint(
                x: center.x + CGFloat(cos(angle)) * ringRadius,
                y: center.y + CGFloat(sin(angle)) * ringRadius
            )
            let fade = CGFloat(0.25 + 0.75 * (1.0 - frac))
            let dotR = CGFloat((1.15 + 0.75 * (1.0 - frac)) * scale)
            let haloR = dotR + CGFloat(1.3 * scale)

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
        let bob = CGFloat(sin(p * .pi * 4.0) * 1.6 * scale)
        guard alpha > 0.02 else { return }

        let bubbleW = CGFloat(56.0 * scale) * popScale
        let bubbleH = CGFloat(24.0 * scale) * popScale
        let tailH = CGFloat(6.5 * scale) * popScale

        // Clamp strictly inside centered 320x320pt bounds so MEOW! never clips at 1.24x scale
        let halfW = bounds.width * 0.5 - 10.0
        let halfH = bounds.height * 0.5 - 10.0
        let desiredCenterX = pHead.x + CGFloat(10.0 * scale)
        let desiredBottomY = max(pHead.y + CGFloat(24.0 * scale), earTopY + CGFloat(8.0 * scale)) + bob

        let clampedX = max(-halfW + bubbleW * 0.5, min(halfW - bubbleW * 0.5, desiredCenterX))
        let clampedBottomY = max(-halfH + tailH + 2.0, min(halfH - bubbleH, desiredBottomY))

        let bubbleRect = CGRect(
            x: clampedX - bubbleW * 0.5,
            y: clampedBottomY,
            width: bubbleW,
            height: bubbleH
        )
        let cornerR = min(bubbleH * 0.44, CGFloat(10.0 * scale))
        let tailTip = CGPoint(x: max(bubbleRect.minX + cornerR + 4, min(bubbleRect.maxX - cornerR - 4, pHead.x + CGFloat(2.0 * scale))), y: bubbleRect.minY - tailH)
        let tailLeft = CGPoint(x: tailTip.x - CGFloat(4.0 * scale), y: bubbleRect.minY + 0.5)
        let tailRight = CGPoint(x: tailTip.x + CGFloat(5.0 * scale), y: bubbleRect.minY + 0.5)

        let bubblePath = CGMutablePath()
        bubblePath.addRoundedRect(in: bubbleRect, cornerWidth: cornerR, cornerHeight: cornerR)

        let tailPath = CGMutablePath()
        tailPath.move(to: tailLeft)
        tailPath.addLine(to: tailTip)
        tailPath.addLine(to: tailRight)
        tailPath.closeSubpath()

        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)

        // Outer warm-white (#F6F6F3) sticker border
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineWidth(CGFloat(5.2 * scale))
        ctx.addPath(bubblePath)
        ctx.strokePath()
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Crisp comic ink border
        ctx.setStrokeColor(cgPalette.bubbleInk)
        ctx.setLineWidth(max(1.2, CGFloat(2.4 * scale)))
        ctx.addPath(bubblePath)
        ctx.strokePath()
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Warm-white speech bubble interior fill (covers inner tail base seam cleanly)
        ctx.setFillColor(cgPalette.stickerBorder)
        ctx.addPath(bubblePath)
        ctx.fillPath()
        ctx.addPath(tailPath)
        ctx.fillPath()

        // Crisp bold "MEOW!" typography centered in bubble
        let fontSize = CGFloat(11.5 * scale) * popScale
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

    /// Builds a crisp pointed cat ear contour with taut flanks and a lightly softened tip (never a round blob).
    private func buildRoundedEarPath(baseOuter: CGPoint, baseInner: CGPoint, tip: CGPoint) -> CGPath {
        let path = CGMutablePath()
        let baseMid = CGPoint(
            x: (baseOuter.x + baseInner.x) * 0.5,
            y: (baseOuter.y + baseInner.y) * 0.5
        )
        let outerCtrl = CGPoint(
            x: (baseOuter.x + tip.x) * 0.5 + (baseOuter.x - baseMid.x) * 0.08,
            y: (baseOuter.y + tip.y) * 0.5 + (tip.y - baseMid.y) * 0.06
        )
        let innerCtrl = CGPoint(
            x: (baseInner.x + tip.x) * 0.5 + (baseInner.x - baseMid.x) * 0.06,
            y: (baseInner.y + tip.y) * 0.5 + (tip.y - baseMid.y) * 0.05
        )
        let tipLeft = CGPoint(x: tip.x + (baseOuter.x - tip.x) * 0.06, y: tip.y + (baseOuter.y - tip.y) * 0.06)
        let tipRight = CGPoint(x: tip.x + (baseInner.x - tip.x) * 0.06, y: tip.y + (baseInner.y - tip.y) * 0.06)
        let baseCtrl = CGPoint(
            x: baseMid.x + (baseMid.x - tip.x) * 0.06,
            y: baseMid.y + (baseMid.y - tip.y) * 0.06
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
