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

/// Pre-resolved `CGColor` palette cached whenever `CatPaletteID` changes so
/// zero `CGColor` objects are allocated per frame.
private struct ResolvedCGPalette {
    let baseCoat: CGColor
    let bellyHighlight: CGColor
    let rimHighlight: CGColor
    let underShade: CGColor
    let primaryPatch: CGColor
    let secondaryPatch: CGColor
    let stripeAccent: CGColor
    let innerEar: CGColor
    let nose: CGColor
    let cheekBlush: CGColor
    let outline: CGColor
    let whisker: CGColor
    let stickerBorder: CGColor
    let shadowOuter: CGColor
    let shadowInner: CGColor
    let sparkleWhite: CGColor
    let heartPink: CGColor
    let starGold: CGColor
    let sleepBlue: CGColor

    init(_ id: CatPaletteID) {
        let p = id.colors
        self.baseCoat = Self.cg(p.baseCoat)
        self.bellyHighlight = Self.cg(p.bellyHighlight)
        self.rimHighlight = Self.cg(p.rimHighlight)
        self.underShade = Self.cg(p.underShade)
        self.primaryPatch = Self.cg(p.primaryPatch)
        self.secondaryPatch = Self.cg(p.secondaryPatch)
        self.stripeAccent = Self.cg(p.stripeAccent)
        self.innerEar = Self.cg(p.innerEar)
        self.nose = Self.cg(p.nose)
        self.cheekBlush = Self.cg(p.cheekBlush)
        self.outline = Self.cg(p.outline)
        self.whisker = Self.cg(p.whisker)
        self.stickerBorder = Self.cg(p.stickerBorder)
        self.shadowOuter = CGColor(red: 0.08, green: 0.06, blue: 0.05, alpha: 0.13)
        self.shadowInner = CGColor(red: 0.08, green: 0.06, blue: 0.05, alpha: 0.14)
        self.sparkleWhite = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.96)
        self.heartPink = CGColor(red: 0.97, green: 0.45, blue: 0.56, alpha: 1.0)
        self.starGold = CGColor(red: 1.0, green: 0.82, blue: 0.28, alpha: 1.0)
        self.sleepBlue = CGColor(red: 0.48, green: 0.62, blue: 0.85, alpha: 1.0)
    }

    private static func cg(_ c: CatRGBA) -> CGColor {
        CGColor(red: c.r, green: c.g, blue: c.b, alpha: c.a)
    }
}

/// Depth-sortable 3D render primitive stored in pre-allocated frame buffers.
private struct DepthRenderItem {
    enum Group: Equatable {
        case spine
        case limb(Int) // 0: FL, 1: FR, 2: BL, 3: BR
        case tail
        case ear(isLeft: Bool)
        case head
        case particle(Int)
    }

    enum Payload {
        case sphere(center: CGPoint, radius: CGFloat, role: SphereRole)
        case capsule(a: CGPoint, ra: CGFloat, b: CGPoint, rb: CGFloat, role: CapsuleRole)
        case ear(baseOuter: CGPoint, baseInner: CGPoint, tip: CGPoint, showInner: Bool, isLeft: Bool)
        case head
        case orbitingStar(center: CGPoint, scale: CGFloat, alpha: CGFloat, rotation: CGFloat)
    }

    enum SphereRole: Equatable {
        case rump
        case torso
        case chest
        case paw(isFront: Bool)
    }

    enum CapsuleRole {
        case spine
        case limbSegment
        case tailSegment(index: Int, totalSegments: Int)
    }

    var viewDepth: Double
    var group: Group
    var payload: Payload
}

/// Transparent CoreGraphics view rendering the procedural 23° top-down 3D sticker cat
/// with pre-allocated render buffers and four-layer die-cut composition.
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
    private var depthItems: [DepthRenderItem] = []
    private var projectedTailPoints: [ProjectedPoint] = []
    private var scaledTailRadii: [CGFloat] = []

    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
        depthItems.reserveCapacity(48)
        projectedTailPoints.reserveCapacity(TailSimulation.defaultNodeCount)
        scaledTailRadii.reserveCapacity(TailSimulation.defaultNodeCount)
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

    // MARK: - 4-Layer 3D Sticker Render Pipeline

    private func draw3DStickerCat(pose: CatPose, in ctx: CGContext) {
        let scale = sizePreset.scaleFactor
        let projection = Projection3D(elevationDegrees: 23.0, scale: scale)
        let skeleton = pose.skeleton
        let centerX = bounds.midX + subpixelOffset.x
        let centerY = bounds.midY + subpixelOffset.y

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: centerY)

        // Layer 1: Ground soft shadow (z = 0)
        drawGroundShadows(skeleton: skeleton, projection: projection, scale: scale, in: ctx)

        // Build reusable projected buffers
        prepareDepthItems(pose: pose, projection: projection, scale: scale)

        // Layer 2: Unified die-cut white sticker backing (Two-Pass fusion: Pass 1)
        drawStickerBackingPass(skeleton: skeleton, projection: projection, scale: scale, in: ctx)

        // Layer 3: Depth-sorted 3D volumetric parts (far -> near)
        drawDepthSortedParts(skeleton: skeleton, projection: projection, scale: scale, in: ctx)

        // Layer 4: Floating interactive particles (sleep Z, purr hearts, paw sparks)
        drawFloatingParticles(pose.particles, projection: projection, scale: scale, in: ctx)

        ctx.restoreGState()
    }

    private func prepareDepthItems(pose: CatPose, projection: Projection3D, scale: Double) {
        depthItems.removeAll(keepingCapacity: true)
        projectedTailPoints.removeAll(keepingCapacity: true)
        scaledTailRadii.removeAll(keepingCapacity: true)

        let sk = pose.skeleton

        // Spine spheres & connecting capsules
        let rumpP = projection.project(sk.rump)
        let torsoP = projection.project(sk.torso)
        let chestP = projection.project(sk.chest)
        let neckP = projection.project(sk.neck)

        let rumpR = CGFloat(sk.rumpRadius * scale)
        let torsoR = CGFloat(sk.torsoRadius * scale)
        let chestR = CGFloat(sk.chestRadius * scale)
        let neckR = CGFloat(5.4 * scale)

        depthItems.append(DepthRenderItem(
            viewDepth: rumpP.viewDepth,
            group: .spine,
            payload: .sphere(center: rumpP.screen, radius: rumpR, role: .rump)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: (rumpP.viewDepth + torsoP.viewDepth) * 0.5,
            group: .spine,
            payload: .capsule(a: rumpP.screen, ra: rumpR, b: torsoP.screen, rb: torsoR, role: .spine)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: torsoP.viewDepth,
            group: .spine,
            payload: .sphere(center: torsoP.screen, radius: torsoR, role: .torso)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: (torsoP.viewDepth + chestP.viewDepth) * 0.5,
            group: .spine,
            payload: .capsule(a: torsoP.screen, ra: torsoR, b: chestP.screen, rb: chestR, role: .spine)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: chestP.viewDepth,
            group: .spine,
            payload: .sphere(center: chestP.screen, radius: chestR, role: .chest)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: (chestP.viewDepth + neckP.viewDepth) * 0.5,
            group: .spine,
            payload: .capsule(a: chestP.screen, ra: chestR * 0.82, b: neckP.screen, rb: neckR, role: .spine)
        ))

        // 4 IK limbs
        appendLimb(sk.frontLeftLeg, limbIndex: 0, isFront: true, projection: projection, scale: scale)
        appendLimb(sk.frontRightLeg, limbIndex: 1, isFront: true, projection: projection, scale: scale)
        appendLimb(sk.backLeftLeg, limbIndex: 2, isFront: false, projection: projection, scale: scale)
        appendLimb(sk.backRightLeg, limbIndex: 3, isFront: false, projection: projection, scale: scale)

        // 10-node physics tail
        let tailCount = min(sk.tailPoints.count, sk.tailRadii.count)
        for i in 0..<tailCount {
            projectedTailPoints.append(projection.project(sk.tailPoints[i]))
            scaledTailRadii.append(CGFloat(sk.tailRadii[i] * scale))
        }
        if tailCount >= 2 {
            let segmentTotal = tailCount - 1
            for i in 0..<segmentTotal {
                let pA = projectedTailPoints[i]
                let pB = projectedTailPoints[i + 1]
                depthItems.append(DepthRenderItem(
                    viewDepth: (pA.viewDepth + pB.viewDepth) * 0.5,
                    group: .tail,
                    payload: .capsule(
                        a: pA.screen,
                        ra: scaledTailRadii[i],
                        b: pB.screen,
                        rb: scaledTailRadii[i + 1],
                        role: .tailSegment(index: i, totalSegments: segmentTotal)
                    )
                ))
            }
        }

        // Head & Ears
        let headP = projection.project(sk.head)
        depthItems.append(DepthRenderItem(viewDepth: headP.viewDepth, group: .head, payload: .head))

        appendEar(sk.leftEar, isLeft: true, projection: projection)
        appendEar(sk.rightEar, isLeft: false, projection: projection)

        // Orbiting 3D dizzy stars participate in painter's sorting around the head
        for (idx, particle) in pose.particles.enumerated() where particle.kind == .star {
            let p = projection.project(particle.position)
            depthItems.append(DepthRenderItem(
                viewDepth: p.viewDepth,
                group: .particle(idx),
                payload: .orbitingStar(
                    center: p.screen,
                    scale: CGFloat(particle.scale * scale),
                    alpha: CGFloat(particle.alpha),
                    rotation: CGFloat(particle.rotation)
                )
            ))
        }

        // Painter's algorithm: descending viewDepth (farthest drawn first, nearest drawn last)
        depthItems.sort { $0.viewDepth > $1.viewDepth }
    }

    private func appendLimb(
        _ limb: CatLimbPose,
        limbIndex: Int,
        isFront: Bool,
        projection: Projection3D,
        scale: Double
    ) {
        let pRoot = projection.project(limb.root)
        let pJoint = projection.project(limb.joint)
        let pPaw = projection.project(limb.paw)

        let rUpper = CGFloat(limb.upperRadius * scale)
        let rLower = CGFloat(limb.lowerRadius * scale)
        let rPaw = CGFloat(limb.pawRadius * scale)

        depthItems.append(DepthRenderItem(
            viewDepth: (pRoot.viewDepth + pJoint.viewDepth) * 0.5,
            group: .limb(limbIndex),
            payload: .capsule(a: pRoot.screen, ra: rUpper, b: pJoint.screen, rb: rLower, role: .limbSegment)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: (pJoint.viewDepth + pPaw.viewDepth) * 0.5,
            group: .limb(limbIndex),
            payload: .capsule(a: pJoint.screen, ra: rLower, b: pPaw.screen, rb: rPaw * 0.9, role: .limbSegment)
        ))
        depthItems.append(DepthRenderItem(
            viewDepth: pPaw.viewDepth,
            group: .limb(limbIndex),
            payload: .sphere(center: pPaw.screen, radius: rPaw, role: .paw(isFront: isFront))
        ))
    }

    private func appendEar(_ ear: CatEarPose, isLeft: Bool, projection: Projection3D) {
        let pOuter = projection.project(ear.baseOuter)
        let pInner = projection.project(ear.baseInner)
        let pTip = projection.project(ear.tip)
        let depth = (pOuter.viewDepth + pInner.viewDepth + pTip.viewDepth) / 3.0
        let showInner = projection.facingDot(ear.frontNormal) > 0.08

        depthItems.append(DepthRenderItem(
            viewDepth: depth,
            group: .ear(isLeft: isLeft),
            payload: .ear(
                baseOuter: pOuter.screen,
                baseInner: pInner.screen,
                tip: pTip.screen,
                showInner: showInner,
                isLeft: isLeft
            )
        ))
    }

    // MARK: - Layer 1: Ground Shadows

    private func drawGroundShadows(
        skeleton: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let center2D = projection.projectGroundShadow(skeleton.shadowCenter)
        let rx = CGFloat(skeleton.shadowRadiusX * scale)
        let ry = CGFloat(skeleton.shadowRadiusY * projection.sinElevation * scale * 1.35)
        let liftFactor = max(0.55, 1.0 - skeleton.elevationLift * 0.035)

        ctx.saveGState()
        ctx.translateBy(x: center2D.x, y: center2D.y)
        ctx.rotate(by: skeleton.bodyYaw)
        ctx.setFillColor(cgPalette.shadowOuter)
        ctx.fillEllipse(in: CGRect(
            x: -rx * liftFactor,
            y: -ry * liftFactor,
            width: rx * 2.0 * liftFactor,
            height: ry * 2.0 * liftFactor
        ))
        ctx.restoreGState()

        // Contact shadows beneath planted paws
        let paws = [
            skeleton.frontLeftLeg.paw,
            skeleton.frontRightLeg.paw,
            skeleton.backLeftLeg.paw,
            skeleton.backRightLeg.paw
        ]
        ctx.saveGState()
        ctx.setFillColor(cgPalette.shadowInner)
        for paw in paws {
            let heightFade = max(0.0, 1.0 - max(0.0, paw.z - 2.45) * 0.16)
            guard heightFade > 0.12 else { continue }
            let pt = projection.projectGroundShadow(paw)
            let prx = CGFloat(3.0 * scale * heightFade)
            let pry = CGFloat(1.7 * scale * heightFade)
            ctx.fillEllipse(in: CGRect(x: pt.x - prx, y: pt.y - pry, width: prx * 2, height: pry * 2))
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 2: Unified Sticker Border (Pass 1)

    private func drawStickerBackingPass(skeleton sk: CatSkeletonPose, projection: Projection3D, scale: Double, in ctx: CGContext) {
        let border = CGFloat(3.8 * scale)

        ctx.saveGState()
        ctx.setFillColor(cgPalette.stickerBorder)
        ctx.setStrokeColor(cgPalette.stickerBorder)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for item in depthItems {
            switch item.payload {
            case let .sphere(center, radius, _):
                let r = radius + border
                ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))

            case let .capsule(a, ra, b, rb, _):
                fillTaperedCapsule(a: a, ra: ra + border, b: b, rb: rb + border, in: ctx)

            case let .ear(baseOuter, baseInner, tip, _, _):
                drawEarTriangle(baseOuter: baseOuter, baseInner: baseInner, tip: tip, in: ctx)
                ctx.setLineWidth(border * 2.0)
                strokeEarTriangle(baseOuter: baseOuter, baseInner: baseInner, tip: tip, in: ctx)

            case .head:
                let pHead = projection.project(sk.head).screen
                let pLeftCheek = projection.project(sk.leftCheek).screen
                let pRightCheek = projection.project(sk.rightCheek).screen
                let pMuzzle = projection.project(sk.muzzle).screen

                let hr = CGFloat(sk.headRadius * scale) + border
                let cr = CGFloat(sk.cheekRadius * scale) + border
                let mr = CGFloat(sk.muzzleRadius * scale) + border

                ctx.fillEllipse(in: CGRect(x: pHead.x - hr, y: pHead.y - hr, width: hr * 2, height: hr * 2))
                ctx.fillEllipse(in: CGRect(x: pLeftCheek.x - cr, y: pLeftCheek.y - cr, width: cr * 2, height: cr * 2))
                ctx.fillEllipse(in: CGRect(x: pRightCheek.x - cr, y: pRightCheek.y - cr, width: cr * 2, height: cr * 2))
                ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr, y: pMuzzle.y - mr, width: mr * 2, height: mr * 2))

            case .orbitingStar:
                break
            }
        }

        ctx.restoreGState()
    }

    // MARK: - Layer 3: Depth-Sorted Volumetric Pass

    private func drawDepthSortedParts(
        skeleton: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let outlineWidth = CGFloat(1.65 * scale)
        var index = 0
        while index < depthItems.count {
            let currentGroup = depthItems[index].group
            var end = index + 1
            while end < depthItems.count && depthItems[end].group == currentGroup {
                end += 1
            }

            switch currentGroup {
            case .spine:
                drawContiguousSpine(range: index..<end, outlineWidth: outlineWidth, scale: scale, in: ctx)
            case .limb:
                drawContiguousLimb(range: index..<end, outlineWidth: outlineWidth, scale: scale, in: ctx)
            case .tail:
                drawContiguousTail(range: index..<end, outlineWidth: outlineWidth, in: ctx)
            case .ear:
                for i in index..<end {
                    if case let .ear(baseOuter, baseInner, tip, showInner, isLeft) = depthItems[i].payload {
                        drawSingleEar(
                            baseOuter: baseOuter,
                            baseInner: baseInner,
                            tip: tip,
                            showInner: showInner,
                            isLeft: isLeft,
                            outlineWidth: outlineWidth,
                            in: ctx
                        )
                    }
                }
            case .head:
                drawHeadAndFace(skeleton: skeleton, projection: projection, outlineWidth: outlineWidth, scale: scale, in: ctx)
            case .particle:
                for i in index..<end {
                    if case let .orbitingStar(center, starScale, alpha, rotation) = depthItems[i].payload {
                        drawVectorStar(at: center, radius: 4.8 * starScale, rotation: rotation, alpha: alpha, in: ctx)
                    }
                }
            }

            index = end
        }
    }

    private func drawContiguousSpine(range: Range<Int>, outlineWidth: CGFloat, scale: Double, in ctx: CGContext) {
        // Pass A: Unified outer outline
        ctx.saveGState()
        ctx.setFillColor(cgPalette.outline)
        for i in range {
            drawDepthItemGeometry(depthItems[i], inflation: outlineWidth, in: ctx)
        }
        ctx.restoreGState()

        // Pass B: Base coat fill
        ctx.saveGState()
        ctx.setFillColor(cgPalette.baseCoat)
        for i in range {
            drawDepthItemGeometry(depthItems[i], inflation: 0, in: ctx)
        }
        ctx.restoreGState()

        // Pass C: Volumetric shading & fur markings clipped cleanly inside each sphere
        for i in range {
            if case let .sphere(center, radius, role) = depthItems[i].payload {
                ctx.saveGState()
                ctx.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                ctx.clip()

                // Underbelly soft shadow
                ctx.setFillColor(cgPalette.underShade)
                ctx.fillEllipse(in: CGRect(
                    x: center.x - radius * 0.72,
                    y: center.y - radius * 0.92,
                    width: radius * 1.44,
                    height: radius * 0.90
                ))

                // Original fur markings on rump/torso
                if role == .rump {
                    ctx.setFillColor(cgPalette.primaryPatch)
                    ctx.fillEllipse(in: CGRect(
                        x: center.x - radius * 0.45,
                        y: center.y - radius * 0.15,
                        width: radius * 1.05,
                        height: radius * 0.95
                    ))
                } else if role == .torso && paletteID == .calicoRagdoll {
                    ctx.setFillColor(cgPalette.secondaryPatch)
                    ctx.fillEllipse(in: CGRect(
                        x: center.x - radius * 0.78,
                        y: center.y + radius * 0.05,
                        width: radius * 0.95,
                        height: radius * 0.80
                    ))
                } else if role == .chest {
                    ctx.setFillColor(cgPalette.bellyHighlight)
                    ctx.fillEllipse(in: CGRect(
                        x: center.x - radius * 0.55,
                        y: center.y - radius * 0.65,
                        width: radius * 1.10,
                        height: radius * 0.92
                    ))
                }

                // Upper-left rim highlight for 3D volume
                ctx.setFillColor(cgPalette.rimHighlight)
                ctx.fillEllipse(in: CGRect(
                    x: center.x - radius * 0.62,
                    y: center.y + radius * 0.18,
                    width: radius * 0.88,
                    height: radius * 0.56
                ))
                ctx.restoreGState()
            }
        }
        _ = scale
    }

    private func drawContiguousLimb(range: Range<Int>, outlineWidth: CGFloat, scale: Double, in ctx: CGContext) {
        // Pass A: Unified limb outline
        ctx.saveGState()
        ctx.setFillColor(cgPalette.outline)
        for i in range {
            drawDepthItemGeometry(depthItems[i], inflation: outlineWidth * 0.92, in: ctx)
        }
        ctx.restoreGState()

        // Pass B: Base coat fill
        ctx.saveGState()
        ctx.setFillColor(cgPalette.baseCoat)
        for i in range {
            drawDepthItemGeometry(depthItems[i], inflation: 0, in: ctx)
        }
        ctx.restoreGState()

        // Pass C: Cute paw sock / top highlight
        ctx.saveGState()
        for i in range {
            if case let .sphere(center, radius, role) = depthItems[i].payload, case .paw = role {
                ctx.setFillColor(cgPalette.bellyHighlight)
                ctx.fillEllipse(in: CGRect(
                    x: center.x - radius * 0.75,
                    y: center.y - radius * 0.75,
                    width: radius * 1.5,
                    height: radius * 1.35
                ))
                // Subtle toe beans / line accents
                ctx.setStrokeColor(cgPalette.outline)
                ctx.setLineWidth(CGFloat(0.95 * scale))
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: center.x - radius * 0.25, y: center.y - radius * 0.7))
                ctx.addLine(to: CGPoint(x: center.x - radius * 0.25, y: center.y - radius * 0.25))
                ctx.move(to: CGPoint(x: center.x + radius * 0.25, y: center.y - radius * 0.7))
                ctx.addLine(to: CGPoint(x: center.x + radius * 0.25, y: center.y - radius * 0.25))
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
    }

    private func drawContiguousTail(range: Range<Int>, outlineWidth: CGFloat, in ctx: CGContext) {
        // Pass A: Unified tail outline
        ctx.saveGState()
        ctx.setFillColor(cgPalette.outline)
        for i in range {
            drawDepthItemGeometry(depthItems[i], inflation: outlineWidth * 0.95, in: ctx)
        }
        ctx.restoreGState()

        // Pass B: Coat color + tip accent
        ctx.saveGState()
        for i in range {
            guard case let .capsule(a, ra, b, rb, role) = depthItems[i].payload,
                  case let .tailSegment(segIdx, total) = role else { continue }

            let isTip = segIdx >= max(0, total - 2)
            let fillColor = isTip ? cgPalette.primaryPatch : cgPalette.baseCoat
            ctx.setFillColor(fillColor)
            fillTaperedCapsule(a: a, ra: ra, b: b, rb: rb, in: ctx)

            // Subtle upper highlight along tail ridge
            ctx.setFillColor(cgPalette.rimHighlight)
            fillTaperedCapsule(
                a: CGPoint(x: a.x - ra * 0.2, y: a.y + ra * 0.25),
                ra: ra * 0.36,
                b: CGPoint(x: b.x - rb * 0.2, y: b.y + rb * 0.25),
                rb: rb * 0.36,
                in: ctx
            )
        }
        ctx.restoreGState()
    }

    private func drawSingleEar(
        baseOuter: CGPoint,
        baseInner: CGPoint,
        tip: CGPoint,
        showInner: Bool,
        isLeft: Bool,
        outlineWidth: CGFloat,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)

        // Outer border stroke + fill
        ctx.setStrokeColor(cgPalette.outline)
        ctx.setLineWidth(outlineWidth * 1.9)
        strokeEarTriangle(baseOuter: baseOuter, baseInner: baseInner, tip: tip, in: ctx)

        ctx.setFillColor(isLeft ? cgPalette.primaryPatch : (paletteID == .calicoRagdoll ? cgPalette.secondaryPatch : cgPalette.baseCoat))
        drawEarTriangle(baseOuter: baseOuter, baseInner: baseInner, tip: tip, in: ctx)

        // Pink inner ear only when front-facing
        if showInner {
            let centroid = CGPoint(
                x: (baseOuter.x + baseInner.x + tip.x) / 3.0,
                y: (baseOuter.y + baseInner.y + tip.y) / 3.0
            )
            let lerpToCentroid = { (p: CGPoint, t: CGFloat) -> CGPoint in
                CGPoint(x: p.x + (centroid.x - p.x) * t, y: p.y + (centroid.y - p.y) * t)
            }
            ctx.setFillColor(cgPalette.innerEar)
            drawEarTriangle(
                baseOuter: lerpToCentroid(baseOuter, 0.34),
                baseInner: lerpToCentroid(baseInner, 0.34),
                tip: lerpToCentroid(tip, 0.28),
                in: ctx
            )
        }
        ctx.restoreGState()
    }

    private func drawHeadAndFace(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        outlineWidth: CGFloat,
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

        // Pass A: Head + Cheeks + Muzzle unified outline
        ctx.saveGState()
        ctx.setFillColor(cgPalette.outline)
        let ol = outlineWidth * 1.02
        ctx.fillEllipse(in: CGRect(x: pHead.x - hr - ol, y: pHead.y - hr - ol, width: (hr + ol) * 2, height: (hr + ol) * 2))
        ctx.fillEllipse(in: CGRect(x: pLeftCheek.x - cr - ol, y: pLeftCheek.y - cr - ol, width: (cr + ol) * 2, height: (cr + ol) * 2))
        ctx.fillEllipse(in: CGRect(x: pRightCheek.x - cr - ol, y: pRightCheek.y - cr - ol, width: (cr + ol) * 2, height: (cr + ol) * 2))
        ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr - ol, y: pMuzzle.y - mr - ol, width: (mr + ol) * 2, height: (mr + ol) * 2))
        ctx.restoreGState()

        // Pass B: Base coat fill
        ctx.saveGState()
        ctx.setFillColor(cgPalette.baseCoat)
        ctx.fillEllipse(in: CGRect(x: pHead.x - hr, y: pHead.y - hr, width: hr * 2, height: hr * 2))
        ctx.fillEllipse(in: CGRect(x: pLeftCheek.x - cr, y: pLeftCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pRightCheek.x - cr, y: pRightCheek.y - cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr, y: pMuzzle.y - mr, width: mr * 2, height: mr * 2))
        ctx.restoreGState()

        // Pass C: Clipped fur patches, back-of-head markings, and 3D forehead stripes
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: pHead.x - hr, y: pHead.y - hr, width: hr * 2, height: hr * 2))
        ctx.clip()

        // Asymmetric left crown patch in 3D so it naturally wraps to the back when turned away!
        let crownPatch3D = sk.head + sk.headLeft * 5.8 + sk.headUp * 4.8 + sk.headForward * 1.2
        let crownPatch2D = projection.project(crownPatch3D).screen
        let patchR = CGFloat(6.8 * scale)
        ctx.setFillColor(cgPalette.primaryPatch)
        ctx.fillEllipse(in: CGRect(x: crownPatch2D.x - patchR, y: crownPatch2D.y - patchR, width: patchR * 2, height: patchR * 2))

        if paletteID == .calicoRagdoll {
            let rightPatch3D = sk.head - sk.headLeft * 6.0 + sk.headUp * 4.5 - sk.headForward * 1.0
            let rightPatch2D = projection.project(rightPatch3D).screen
            let r2 = CGFloat(5.8 * scale)
            ctx.setFillColor(cgPalette.secondaryPatch)
            ctx.fillEllipse(in: CGRect(x: rightPatch2D.x - r2, y: rightPatch2D.y - r2, width: r2 * 2, height: r2 * 2))
        }

        // Volumetric rim highlight on upper-left of cranium
        ctx.setFillColor(cgPalette.rimHighlight)
        ctx.fillEllipse(in: CGRect(x: pHead.x - hr * 0.72, y: pHead.y + hr * 0.22, width: hr * 0.95, height: hr * 0.56))

        // Forehead tabby stripes (only visible when top/front of forehead faces camera)
        let foreheadNormal = (sk.headForward * 0.65 + sk.headUp * 0.76).normalized()
        if projection.facingDot(foreheadNormal) > 0.05 {
            ctx.setStrokeColor(cgPalette.stripeAccent)
            ctx.setLineWidth(CGFloat(1.45 * scale))
            ctx.setLineCap(.round)
            for lat in [-2.2, 0.0, 2.2] {
                let top3D = sk.head + sk.headForward * 5.2 + sk.headUp * 7.6 + sk.headLeft * lat
                let bot3D = sk.head + sk.headForward * 7.6 + sk.headUp * (lat == 0 ? 4.2 : 5.0) + sk.headLeft * lat
                let pTop = projection.project(top3D).screen
                let pBot = projection.project(bot3D).screen
                ctx.move(to: pTop)
                ctx.addLine(to: pBot)
            }
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Muzzle cream/highlight pad (shown in front & profile views, hidden from behind)
        let muzzleVis = projection.facingDot(sk.headForward)
        if muzzleVis > -0.10 {
            ctx.saveGState()
            ctx.setFillColor(cgPalette.bellyHighlight)
            ctx.fillEllipse(in: CGRect(x: pMuzzle.x - mr * 0.85, y: pMuzzle.y - mr * 0.85, width: mr * 1.7, height: mr * 1.5))
            ctx.restoreGState()
        }

        // Pass D: Backface-culled 3D Facial Features
        draw3DFacialFeatures(skeleton: sk, projection: projection, scale: scale, in: ctx)
    }

    private func draw3DFacialFeatures(
        skeleton sk: CatSkeletonPose,
        projection: Projection3D,
        scale: Double,
        in ctx: CGContext
    ) {
        let f = sk.headForward
        let l = sk.headLeft
        let u = sk.headUp

        // 1. Rosy Cheeks
        for side in [1.0, -1.0] {
            let cheekPos = sk.head + f * 6.8 + l * (6.2 * side) - u * 2.2
            let cheekNormal = (f * 0.72 + l * (0.68 * side) - u * 0.08).normalized()
            let vis = projection.facingDot(cheekNormal)
            if vis > 0.08 {
                let pt = projection.project(cheekPos).screen
                let w = CGFloat(4.2 * scale * (0.45 + 0.55 * vis))
                let h = CGFloat(2.5 * scale)
                ctx.saveGState()
                ctx.setFillColor(cgPalette.cheekBlush)
                ctx.fillEllipse(in: CGRect(x: pt.x - w * 0.5, y: pt.y - h * 0.5, width: w, height: h))
                ctx.restoreGState()
            }
        }

        // 2. Eyes (left & right with foreshortening & backface culling)
        for side in [1.0, -1.0] {
            let eyePos = sk.head + f * 8.6 + l * (4.1 * side) + u * 0.9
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
        let nosePos = sk.head + f * 10.4 - u * 1.4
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

        // 4. Cute "w" Mouth
        let mouthPos = sk.head + f * 9.8 - u * 3.1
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

        // 5. Delicate 3D Whiskers (visible from front and profile!)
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
        let w = CGFloat(4.2 * scale) * foreshorten
        let h = CGFloat(4.9 * scale)

        ctx.saveGState()
        switch expression {
        case .happy:
            // Happy "^ ^" arcs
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
            // Peaceful closed downward/curved lash arc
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
            // Spiral swirl eye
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
            ctx.setFillColor(cgPalette.outline)
            ctx.fillEllipse(in: eyeRect)

            if eyeOpenness > 0.45 {
                let spR = CGFloat(0.85 * scale) * min(1.0, foreshorten + 0.25)
                let spCenter = CGPoint(
                    x: eyeRect.midX - w * 0.16 + pupilShift.x * 0.35,
                    y: eyeRect.midY + openH * 0.18 + pupilShift.y * 0.35
                )
                ctx.setFillColor(cgPalette.sparkleWhite)
                ctx.fillEllipse(in: CGRect(x: spCenter.x - spR, y: spCenter.y - spR, width: spR * 2, height: spR * 2))
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 4: Vector Particles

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

    // MARK: - Primitive Geometry Helpers

    private func drawDepthItemGeometry(_ item: DepthRenderItem, inflation: CGFloat, in ctx: CGContext) {
        switch item.payload {
        case let .sphere(center, radius, _):
            let r = radius + inflation
            ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        case let .capsule(a, ra, b, rb, _):
            fillTaperedCapsule(a: a, ra: ra + inflation, b: b, rb: rb + inflation, in: ctx)
        case .ear, .head, .orbitingStar:
            break
        }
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

    private func drawEarTriangle(baseOuter: CGPoint, baseInner: CGPoint, tip: CGPoint, in ctx: CGContext) {
        ctx.move(to: baseOuter)
        ctx.addLine(to: tip)
        ctx.addLine(to: baseInner)
        ctx.closePath()
        ctx.fillPath()
    }

    private func strokeEarTriangle(baseOuter: CGPoint, baseInner: CGPoint, tip: CGPoint, in ctx: CGContext) {
        ctx.move(to: baseOuter)
        ctx.addLine(to: tip)
        ctx.addLine(to: baseInner)
        ctx.closePath()
        ctx.strokePath()
    }
}
