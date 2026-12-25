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

/// Transparent CoreGraphics view that renders the original sticker-style cat
/// and drives frame updates through a macOS 14+ `CADisplayLink`.
@MainActor
final class CatRendererView: NSView {
    var onDisplayLinkTick: ((_ timestamp: CFTimeInterval) -> Void)?

    private var pose: CatPose = CatPose(position: .zero)
    private var subpixelOffset: CGPoint = .zero
    private var displayLink: CADisplayLink?
    private var proxy: DisplayLinkProxy?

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

    func update(pose: CatPose, subpixelOffset: CGPoint) {
        self.pose = pose
        self.subpixelOffset = subpixelOffset
        needsDisplay = true
    }

    func startDisplayLink() {
        guard displayLink == nil else {
            displayLink?.isPaused = false
            return
        }
        let proxy = DisplayLinkProxy(owner: self)
        let link = self.displayLink(target: proxy, selector: #selector(DisplayLinkProxy.handleDisplayLink(_:)))
        link.add(to: .main, forMode: .common)
        self.proxy = proxy
        self.displayLink = link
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
        stopDisplayLink()
        if wasRunning {
            startDisplayLink()
        }
    }

    fileprivate func handleDisplayLinkTick(_ displayLink: CADisplayLink) {
        onDisplayLinkTick?(displayLink.timestamp)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        drawStickerCat(in: context)
    }

    // MARK: - Procedural CoreGraphics Sticker Cat

    private func drawStickerCat(in ctx: CGContext) {
        let centerX = bounds.midX + subpixelOffset.x
        let centerY = bounds.midY + subpixelOffset.y

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: centerY)

        // Subtle movement squash/lift
        let bobY = sin(pose.tailPhase * 2.0) * (0.4 + pose.movementSpeed * 0.9)
        let tailSway = sin(pose.tailPhase) * (3.2 + pose.movementSpeed * 5.0)
        let headCenter = CGPoint(
            x: pose.lookOffset.x * 2.4,
            y: 8.5 + pose.lookOffset.y * 1.8 + bobY
        )

        // 1. Ground shadow underneath the sticker
        drawGroundShadow(in: ctx)

        // 2. Unified die-cut white sticker silhouette (Pass 1)
        drawStickerBacking(
            in: ctx,
            headCenter: headCenter,
            headTilt: pose.headTilt,
            bobY: bobY,
            tailSway: tailSway
        )

        // 3. Cat body, tail, head, ears, and expressive face (Pass 2)
        drawTail(in: ctx, bobY: bobY, tailSway: tailSway)
        drawBody(in: ctx, bobY: bobY)
        drawHeadAndFace(in: ctx, headCenter: headCenter, headTilt: pose.headTilt)

        ctx.restoreGState()
    }

    private func drawGroundShadow(in ctx: CGContext) {
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.08, green: 0.06, blue: 0.05, alpha: 0.14))
        ctx.fillEllipse(in: CGRect(x: -19, y: -25.5, width: 38, height: 10))
        ctx.setFillColor(CGColor(red: 0.08, green: 0.06, blue: 0.05, alpha: 0.10))
        ctx.fillEllipse(in: CGRect(x: -13, y: -24.0, width: 26, height: 6.5))
        ctx.restoreGState()
    }

    private func drawStickerBacking(
        in ctx: CGContext,
        headCenter: CGPoint,
        headTilt: Double,
        bobY: CGFloat,
        tailSway: CGFloat
    ) {
        let stickerBorderWidth: CGFloat = 8.0
        let white = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98)

        ctx.saveGState()
        ctx.setFillColor(white)
        ctx.setStrokeColor(white)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Tail silhouette
        let tailPath = makeTailPath(bobY: bobY, tailSway: tailSway)
        ctx.setLineWidth(7.2 + stickerBorderWidth)
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Body silhouette
        let bodyRect = makeBodyRect(bobY: bobY)
        ctx.setLineWidth(stickerBorderWidth)
        ctx.addPath(CGPath(ellipseIn: bodyRect, transform: nil))
        ctx.drawPath(using: .fillStroke)

        // Paws silhouette
        for pawRect in makePawRects(bobY: bobY) {
            ctx.addPath(CGPath(ellipseIn: pawRect, transform: nil))
            ctx.drawPath(using: .fillStroke)
        }

        // Head + ears silhouette
        ctx.saveGState()
        ctx.translateBy(x: headCenter.x, y: headCenter.y)
        ctx.rotate(by: headTilt)

        for earPath in [makeLeftEarPath(), makeRightEarPath()] {
            ctx.addPath(earPath)
            ctx.drawPath(using: .fillStroke)
        }

        let headRect = makeHeadRect()
        ctx.addPath(CGPath(ellipseIn: headRect, transform: nil))
        ctx.drawPath(using: .fillStroke)
        ctx.restoreGState()

        ctx.restoreGState()
    }

    private func drawTail(in ctx: CGContext, bobY: CGFloat, tailSway: CGFloat) {
        let espresso = Palette.espresso
        let tailPath = makeTailPath(bobY: bobY, tailSway: tailSway)

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Outer espresso outline
        ctx.setStrokeColor(espresso)
        ctx.setLineWidth(9.8)
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Warm cream tail core
        ctx.setStrokeColor(Palette.cream)
        ctx.setLineWidth(6.6)
        ctx.addPath(tailPath)
        ctx.strokePath()

        // Apricot-ginger tail tip accent
        let tipCenter = CGPoint(x: 24.5 + tailSway, y: -1.5 + bobY + tailSway * 0.28)
        ctx.setFillColor(Palette.apricot)
        ctx.fillEllipse(in: CGRect(x: tipCenter.x - 3.3, y: tipCenter.y - 3.3, width: 6.6, height: 6.6))

        ctx.restoreGState()
    }

    private func drawBody(in ctx: CGContext, bobY: CGFloat) {
        let bodyRect = makeBodyRect(bobY: bobY)

        ctx.saveGState()

        // Body fill
        ctx.setFillColor(Palette.cream)
        ctx.fillEllipse(in: bodyRect)

        // Clip to body for subtle apricot hip/back patch & warm belly shading
        ctx.saveGState()
        ctx.addEllipse(in: bodyRect)
        ctx.clip()

        ctx.setFillColor(Palette.apricotSoft)
        ctx.fillEllipse(in: CGRect(x: 4.5, y: -16.0 + bobY, width: 14, height: 15))

        ctx.setFillColor(Palette.bellyHighlight)
        ctx.fillEllipse(in: CGRect(x: -8.0, y: -18.0 + bobY, width: 16, height: 14))
        ctx.restoreGState()

        // Body outline
        ctx.setStrokeColor(Palette.espresso)
        ctx.setLineWidth(1.7)
        ctx.strokeEllipse(in: bodyRect)

        // Front paws
        for pawRect in makePawRects(bobY: bobY) {
            ctx.setFillColor(Palette.cream)
            ctx.fillEllipse(in: pawRect)
            ctx.setStrokeColor(Palette.espresso)
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: pawRect)
        }

        ctx.restoreGState()
    }

    private func drawHeadAndFace(in ctx: CGContext, headCenter: CGPoint, headTilt: Double) {
        ctx.saveGState()
        ctx.translateBy(x: headCenter.x, y: headCenter.y)
        ctx.rotate(by: headTilt)

        // Ears (behind head contour)
        drawEar(in: ctx, path: makeLeftEarPath(), innerPath: makeLeftInnerEarPath(), patchRect: CGRect(x: -17, y: 12, width: 13, height: 13))
        drawEar(in: ctx, path: makeRightEarPath(), innerPath: makeRightInnerEarPath(), patchRect: CGRect(x: 4, y: 12, width: 13, height: 13))

        // Head base
        let headRect = makeHeadRect()
        ctx.setFillColor(Palette.cream)
        ctx.fillEllipse(in: headRect)

        // Subtle ginger calico forehead patch + tabby stripes clipped inside head
        ctx.saveGState()
        ctx.addEllipse(in: headRect)
        ctx.clip()

        ctx.setFillColor(Palette.apricot)
        ctx.fillEllipse(in: CGRect(x: -19, y: 5.5, width: 18, height: 14))

        // Forehead stripes
        ctx.setStrokeColor(Palette.apricotDeep)
        ctx.setLineCap(.round)
        ctx.setLineWidth(1.9)
        for xOffset in [-2.6, 0.0, 2.6] {
            let topY: CGFloat = 14.2
            let botY: CGFloat = xOffset == 0 ? 9.6 : 10.6
            ctx.move(to: CGPoint(x: xOffset, y: topY))
            ctx.addLine(to: CGPoint(x: xOffset, y: botY))
        }
        ctx.strokePath()
        ctx.restoreGState()

        // Head outline
        ctx.setStrokeColor(Palette.espresso)
        ctx.setLineWidth(1.75)
        ctx.strokeEllipse(in: headRect)

        // Facial features shift slightly with gaze for 2.5D sticker depth
        let faceOffset = CGPoint(x: pose.lookOffset.x * 2.1, y: pose.lookOffset.y * 1.5)
        drawFaceFeatures(in: ctx, offset: faceOffset)

        ctx.restoreGState()
    }

    private func drawEar(in ctx: CGContext, path: CGPath, innerPath: CGPath, patchRect: CGRect) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(Palette.cream)
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.setFillColor(Palette.apricot)
        ctx.fillEllipse(in: patchRect)
        ctx.restoreGState()

        ctx.addPath(innerPath)
        ctx.setFillColor(Palette.blush)
        ctx.fillPath()

        ctx.addPath(path)
        ctx.setStrokeColor(Palette.espresso)
        ctx.setLineWidth(1.7)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawFaceFeatures(in ctx: CGContext, offset: CGPoint) {
        ctx.saveGState()
        ctx.translateBy(x: offset.x, y: offset.y)

        // Rosy cheeks
        ctx.setFillColor(Palette.cheekBlush)
        ctx.fillEllipse(in: CGRect(x: -13.6, y: -4.8, width: 5.4, height: 3.3))
        ctx.fillEllipse(in: CGRect(x: 8.2, y: -4.8, width: 5.4, height: 3.3))

        // Eyes
        let eyePositions = [CGPoint(x: -7.2, y: 1.2), CGPoint(x: 7.2, y: 1.2)]
        for eyeCenter in eyePositions {
            drawEye(in: ctx, at: eyeCenter)
        }

        // Cute coral-pink nose
        let nosePath = CGMutablePath()
        nosePath.move(to: CGPoint(x: -2.0, y: -1.1))
        nosePath.addLine(to: CGPoint(x: 2.0, y: -1.1))
        nosePath.addQuadCurve(to: CGPoint(x: 0.0, y: -3.0), control: CGPoint(x: 1.3, y: -2.6))
        nosePath.addQuadCurve(to: CGPoint(x: -2.0, y: -1.1), control: CGPoint(x: -1.3, y: -2.6))
        nosePath.closeSubpath()
        ctx.setFillColor(Palette.blushDeep)
        ctx.addPath(nosePath)
        ctx.fillPath()

        // Cute "w" mouth
        ctx.setStrokeColor(Palette.espresso)
        ctx.setLineWidth(1.45)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let mouthPath = CGMutablePath()
        mouthPath.move(to: CGPoint(x: -3.3, y: -4.2))
        mouthPath.addQuadCurve(to: CGPoint(x: 0.0, y: -3.6), control: CGPoint(x: -1.6, y: -5.6))
        mouthPath.addQuadCurve(to: CGPoint(x: 3.3, y: -4.2), control: CGPoint(x: 1.6, y: -5.6))
        ctx.addPath(mouthPath)
        ctx.strokePath()

        // Delicate whiskers
        ctx.setStrokeColor(Palette.whisker)
        ctx.setLineWidth(0.95)
        let whiskerPairs: [(CGPoint, CGPoint)] = [
            (CGPoint(x: -12.0, y: -0.6), CGPoint(x: -21.0, y: 0.7)),
            (CGPoint(x: -12.2, y: -2.9), CGPoint(x: -20.5, y: -4.2)),
            (CGPoint(x: 12.0, y: -0.6), CGPoint(x: 21.0, y: 0.7)),
            (CGPoint(x: 12.2, y: -2.9), CGPoint(x: 20.5, y: -4.2))
        ]
        for (start, end) in whiskerPairs {
            ctx.move(to: start)
            ctx.addLine(to: end)
        }
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawEye(in ctx: CGContext, at center: CGPoint) {
        let openness = pose.eyeOpenness

        if openness <= 0.18 {
            // Happy / sleepy closed eyelid arc
            ctx.saveGState()
            ctx.setStrokeColor(Palette.espresso)
            ctx.setLineWidth(1.8)
            ctx.setLineCap(.round)
            let arc = CGMutablePath()
            arc.move(to: CGPoint(x: center.x - 3.3, y: center.y - 0.3))
            arc.addQuadCurve(
                to: CGPoint(x: center.x + 3.3, y: center.y - 0.3),
                control: CGPoint(x: center.x, y: center.y + 1.5)
            )
            ctx.addPath(arc)
            ctx.strokePath()
            ctx.restoreGState()
            return
        }

        let eyeHeight = 7.2 * max(0.22, openness)
        let eyeWidth: CGFloat = 6.2
        let pupilOffset = CGPoint(
            x: pose.lookOffset.x * 1.15,
            y: pose.lookOffset.y * 0.9 * max(0.25, openness)
        )

        let eyeRect = CGRect(
            x: center.x - eyeWidth * 0.5 + pupilOffset.x * 0.35,
            y: center.y - eyeHeight * 0.5 + pupilOffset.y * 0.35,
            width: eyeWidth,
            height: eyeHeight
        )

        ctx.saveGState()
        ctx.setFillColor(Palette.espresso)
        ctx.fillEllipse(in: eyeRect)

        // Specular sparkle dot when eye is open enough
        if openness > 0.45 {
            let sparkleRadius: CGFloat = 1.15
            let sparkleCenter = CGPoint(
                x: eyeRect.midX - 0.9 + pupilOffset.x * 0.45,
                y: eyeRect.midY + eyeHeight * 0.18 + pupilOffset.y * 0.45
            )
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.96))
            ctx.fillEllipse(
                in: CGRect(
                    x: sparkleCenter.x - sparkleRadius,
                    y: sparkleCenter.y - sparkleRadius,
                    width: sparkleRadius * 2,
                    height: sparkleRadius * 2
                )
            )
        }
        ctx.restoreGState()
    }

    // MARK: - Shape Builders

    private func makeBodyRect(bobY: CGFloat) -> CGRect {
        CGRect(x: -14.5, y: -21.0 + bobY, width: 29.0, height: 24.5)
    }

    private func makePawRects(bobY: CGFloat) -> [CGRect] {
        [
            CGRect(x: -10.2, y: -22.2 + bobY, width: 7.6, height: 5.5),
            CGRect(x: 2.6, y: -22.2 + bobY, width: 7.6, height: 5.5)
        ]
    }

    private func makeHeadRect() -> CGRect {
        CGRect(x: -18.0, y: -14.5, width: 36.0, height: 29.5)
    }

    private func makeTailPath(bobY: CGFloat, tailSway: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 10.5, y: -15.5 + bobY))
        path.addCurve(
            to: CGPoint(x: 24.5 + tailSway, y: -1.5 + bobY + tailSway * 0.28),
            control1: CGPoint(x: 21.0 + tailSway * 0.35, y: -17.5 + bobY),
            control2: CGPoint(x: 26.5 + tailSway * 0.8, y: -10.0 + bobY)
        )
        return path
    }

    private func makeLeftEarPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -15.2, y: 6.5))
        path.addQuadCurve(to: CGPoint(x: -14.8, y: 22.8), control: CGPoint(x: -17.0, y: 15.8))
        path.addQuadCurve(to: CGPoint(x: -4.2, y: 13.0), control: CGPoint(x: -9.8, y: 21.8))
        path.closeSubpath()
        return path
    }

    private func makeLeftInnerEarPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -13.0, y: 9.2))
        path.addQuadCurve(to: CGPoint(x: -13.0, y: 18.6), control: CGPoint(x: -14.2, y: 14.5))
        path.addQuadCurve(to: CGPoint(x: -6.8, y: 12.6), control: CGPoint(x: -9.8, y: 17.8))
        path.closeSubpath()
        return path
    }

    private func makeRightEarPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 15.2, y: 6.5))
        path.addQuadCurve(to: CGPoint(x: 14.8, y: 22.8), control: CGPoint(x: 17.0, y: 15.8))
        path.addQuadCurve(to: CGPoint(x: 4.2, y: 13.0), control: CGPoint(x: 9.8, y: 21.8))
        path.closeSubpath()
        return path
    }

    private func makeRightInnerEarPath() -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 13.0, y: 9.2))
        path.addQuadCurve(to: CGPoint(x: 13.0, y: 18.6), control: CGPoint(x: 14.2, y: 14.5))
        path.addQuadCurve(to: CGPoint(x: 6.8, y: 12.6), control: CGPoint(x: 9.8, y: 17.8))
        path.closeSubpath()
        return path
    }
}

private enum Palette {
    static let cream = CGColor(red: 0.99, green: 0.96, blue: 0.91, alpha: 1.0)
    static let bellyHighlight = CGColor(red: 1.0, green: 0.99, blue: 0.97, alpha: 0.95)
    static let apricot = CGColor(red: 0.94, green: 0.65, blue: 0.41, alpha: 1.0)
    static let apricotSoft = CGColor(red: 0.95, green: 0.72, blue: 0.50, alpha: 0.75)
    static let apricotDeep = CGColor(red: 0.85, green: 0.53, blue: 0.30, alpha: 0.85)
    static let blush = CGColor(red: 0.96, green: 0.68, blue: 0.70, alpha: 0.9)
    static let blushDeep = CGColor(red: 0.93, green: 0.53, blue: 0.56, alpha: 1.0)
    static let cheekBlush = CGColor(red: 0.96, green: 0.63, blue: 0.65, alpha: 0.45)
    static let espresso = CGColor(red: 0.23, green: 0.17, blue: 0.15, alpha: 1.0)
    static let whisker = CGColor(red: 0.23, green: 0.17, blue: 0.15, alpha: 0.68)
}
