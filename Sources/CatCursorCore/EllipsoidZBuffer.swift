import CoreGraphics
import Foundation

/// Identifies distinct anatomical regions in the CPU 3D Z-buffer for surface shading and depth-crease detection.
public enum CatPartID: UInt8, Sendable, Equatable {
    case none = 0
    case body = 1
    case head = 2
    case leftEar = 3
    case rightEar = 4
    case frontLeftLeg = 5
    case frontRightLeg = 6
    case backLeftLeg = 7
    case backRightLeg = 8
    case frontLeftFoot = 9
    case frontRightFoot = 10
    case backLeftFoot = 11
    case backRightFoot = 12
    case tail = 13

    public var isEar: Bool {
        self == .leftEar || self == .rightEar
    }

    public var isFoot: Bool {
        self == .frontLeftFoot || self == .frontRightFoot || self == .backLeftFoot || self == .backRightFoot
    }

    public var isLeg: Bool {
        self == .frontLeftLeg || self == .frontRightLeg || self == .backLeftLeg || self == .backRightLeg
    }

    public func isSameLimbFootPair(as other: CatPartID) -> Bool {
        switch (self, other) {
        case (.frontLeftLeg, .frontLeftFoot), (.frontLeftFoot, .frontLeftLeg),
             (.frontRightLeg, .frontRightFoot), (.frontRightFoot, .frontRightLeg),
             (.backLeftLeg, .backLeftFoot), (.backLeftFoot, .backLeftLeg),
             (.backRightLeg, .backRightFoot), (.backRightFoot, .backRightLeg):
            return true
        default:
            return false
        }
    }
}

/// Logical & oversampled pixel geometry of the miniature offscreen CPU Z-buffer canvas.
public struct ZBufferCanvasConfig: Sendable, Equatable {
    public let logicalWidth: Double
    public let logicalHeight: Double
    public let baselineFromBottom: Double
    public let oversample: Double
    public let pixelWidth: Int
    public let pixelHeight: Int

    public var pixelCount: Int { pixelWidth * pixelHeight }

    /// Point-space rectangle centered at `(centerX, baselineY)` in `CatRendererView`.
    public var drawRect: CGRect {
        CGRect(
            x: -logicalWidth * 0.5,
            y: -baselineFromBottom,
            width: logicalWidth,
            height: logicalHeight
        )
    }

    public init(
        logicalWidth: Double = 204.0,
        logicalHeight: Double = 168.0,
        baselineFromBottom: Double = 36.0,
        oversample: Double = 2.0
    ) {
        let safeW = max(64.0, logicalWidth.isFinite ? logicalWidth : 204.0)
        let safeH = max(64.0, logicalHeight.isFinite ? logicalHeight : 168.0)
        let safeOS = max(1.0, oversample.isFinite ? oversample : 2.0)
        self.logicalWidth = safeW
        self.logicalHeight = safeH
        self.baselineFromBottom = baselineFromBottom.isFinite ? baselineFromBottom : 36.0
        self.oversample = safeOS
        self.pixelWidth = max(16, Int((safeW * safeOS).rounded()))
        self.pixelHeight = max(16, Int((safeH * safeOS).rounded()))
    }
}

/// Output image and point-space placement returned by `EllipsoidZBufferRenderer`.
public struct EllipsoidZBufferRenderResult {
    public let image: CGImage
    public let drawRect: CGRect
    public let pixelWidth: Int
    public let pixelHeight: Int
}

/// Pure Swift CPU 3D orthogonal analytic sphere/ellipsoid Z-buffer renderer.
/// Uses pre-allocated contiguous 1D arrays reused across frames with zero per-frame large allocations.
public final class EllipsoidZBufferRenderer {
    public let config: ZBufferCanvasConfig

    // Pre-allocated contiguous frame buffers (zero per-frame heap allocation)
    public private(set) var depth: [Float]
    public private(set) var parts: [UInt8]
    public private(set) var pixels: [UInt32]

    // Compact per-pixel metadata: bits 0..3 = quantized farFactor (0..15), bit 4 = ear front face, bit 5 = protected facial feature
    private var flags: [UInt8]

    // Reusable 2-pass O(W*H) Euclidean Distance Transform buffers for sticker border dilation
    private var edtColDist: [Int32]
    private var edtGridSq: [Float]
    private var edtV: [Int]
    private var edtZ: [Float]

    // Orthographic 23-deg camera basis
    private let camRight = Vec3(x: 1, y: 0, z: 0)
    private let camUp: Vec3
    private let camFront: Vec3

    // Current frame projection mapping (unscaled 3D space -> pixel centers)
    private var currentScale: Double = 1.0
    private var step3D: Double = 0.5
    private var invStep3D: Double = 2.0
    private var uOrigin3D: Double = 0.0
    private var vTop3D: Double = 0.0

    // Dirty foreground pixel bounds for localized post-passes
    private var dirtyMinX: Int
    private var dirtyMaxX: Int
    private var dirtyMinY: Int
    private var dirtyMaxY: Int

    private var bodyMinX: Int
    private var bodyMaxX: Int
    private var bodyMinY: Int
    private var bodyMaxY: Int

    private var headMinX: Int
    private var headMaxX: Int
    private var headMinY: Int
    private var headMaxY: Int

    private var earMinX: Int
    private var earMaxX: Int
    private var earMinY: Int
    private var earMaxY: Int

    private var footMinX: Int
    private var footMaxX: Int
    private var footMinY: Int
    private var footMaxY: Int

    private var tailMinX: Int
    private var tailMaxX: Int
    private var tailMinY: Int
    private var tailMaxY: Int

    // Native macOS hardware fast-path BGRA8888 premultiplied pixel format
    private static let bgraColorSpace = CGColorSpaceCreateDeviceRGB()
    private static let bgraBitmapInfo = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )

    private static let farFactorMask: UInt8 = 0x0F
    private static let earFrontFaceBit: UInt8 = 0x10
    private static let protectedFeatureBit: UInt8 = 0x20

    public init(config: ZBufferCanvasConfig = ZBufferCanvasConfig(), elevationDegrees: Double = 23.0) {
        self.config = config
        let proj = Projection3D(elevationDegrees: elevationDegrees, scale: 1.0)
        self.camUp = Vec3(x: 0.0, y: proj.sinElevation, z: proj.cosElevation)
        self.camFront = proj.cameraDirection

        let count = config.pixelCount
        self.depth = [Float](repeating: -.greatestFiniteMagnitude, count: count)
        self.parts = [UInt8](repeating: 0, count: count)
        self.pixels = [UInt32](repeating: 0, count: count)
        self.flags = [UInt8](repeating: 0, count: count)

        self.edtColDist = [Int32](repeating: 0, count: count)
        self.edtGridSq = [Float](repeating: 0, count: count)
        let maxDim = max(config.pixelWidth, config.pixelHeight) + 4
        self.edtV = [Int](repeating: 0, count: maxDim)
        self.edtZ = [Float](repeating: 0, count: maxDim)

        self.dirtyMinX = config.pixelWidth
        self.dirtyMaxX = -1
        self.dirtyMinY = config.pixelHeight
        self.dirtyMaxY = -1
        self.bodyMinX = config.pixelWidth
        self.bodyMaxX = -1
        self.bodyMinY = config.pixelHeight
        self.bodyMaxY = -1
        self.headMinX = config.pixelWidth
        self.headMaxX = -1
        self.headMinY = config.pixelHeight
        self.headMaxY = -1
        self.earMinX = config.pixelWidth
        self.earMaxX = -1
        self.earMinY = config.pixelHeight
        self.earMaxY = -1
        self.footMinX = config.pixelWidth
        self.footMaxX = -1
        self.footMinY = config.pixelHeight
        self.footMaxY = -1
        self.tailMinX = config.pixelWidth
        self.tailMaxX = -1
        self.tailMinY = config.pixelHeight
        self.tailMaxY = -1

        beginFrame(scale: 1.0)
    }

    // MARK: - Frame Lifecycle & Camera Projection Helpers

    /// Clears Z-buffer arrays and configures camera-to-pixel mapping for `scale`.
    public func beginFrame(scale: Double) {
        let safeScale = (scale.isFinite && scale > 0.1) ? scale : 1.0
        currentScale = safeScale
        let invScale = 1.0 / safeScale
        let ptPerPx = config.logicalWidth / Double(config.pixelWidth)
        step3D = ptPerPx * invScale
        invStep3D = 1.0 / step3D
        uOrigin3D = (-config.logicalWidth * 0.5) * invScale + 0.5 * step3D
        vTop3D = (-config.baselineFromBottom + config.logicalHeight) * invScale - 0.5 * step3D

        parts.withUnsafeMutableBytes { buf in
            if let base = buf.baseAddress { memset(base, 0, buf.count) }
        }
        pixels.withUnsafeMutableBytes { buf in
            if let base = buf.baseAddress { memset(base, 0, buf.count) }
        }
        flags.withUnsafeMutableBytes { buf in
            if let base = buf.baseAddress { memset(base, 0, buf.count) }
        }
        depth.withUnsafeMutableBufferPointer { buf in
            guard let base = buf.baseAddress else { return }
            for i in 0..<buf.count {
                base[i] = -.greatestFiniteMagnitude
            }
        }

        let w = config.pixelWidth
        let h = config.pixelHeight
        dirtyMinX = w; dirtyMaxX = -1; dirtyMinY = h; dirtyMaxY = -1
        bodyMinX = w; bodyMaxX = -1; bodyMinY = h; bodyMaxY = -1
        headMinX = w; headMaxX = -1; headMinY = h; headMaxY = -1
        earMinX = w; earMaxX = -1; earMinY = h; earMaxY = -1
        footMinX = w; footMaxX = -1; footMinY = h; footMaxY = -1
        tailMinX = w; tailMaxX = -1; tailMinY = h; tailMaxY = -1
    }

    @inline(__always)
    public func projectToCamera(_ world: Vec3) -> (u: Double, v: Double, d: Double) {
        let u = world.x
        let v = world.y * camUp.y + world.z * camUp.z
        let d = world.y * camFront.y + world.z * camFront.z
        return (u, v, d)
    }

    @inline(__always)
    public func pixelCenter3D(px: Int, py: Int) -> (u: Double, v: Double) {
        let u = uOrigin3D + Double(px) * step3D
        let v = vTop3D - Double(py) * step3D
        return (u, v)
    }

    @inline(__always)
    public func worldPointAt(px: Int, py: Int) -> Vec3? {
        guard px >= 0, px < config.pixelWidth, py >= 0, py < config.pixelHeight else { return nil }
        let idx = py * config.pixelWidth + px
        guard parts[idx] != 0 else { return nil }
        let (u, v) = pixelCenter3D(px: px, py: py)
        let d = Double(depth[idx])
        return camRight * u + camUp * v + camFront * d
    }

    /// Exports the current `pixels` buffer as an immutable premultiplied BGRA8888 `CGImage`.
    public func makeCGImage() -> CGImage? {
        let w = config.pixelWidth
        let h = config.pixelHeight
        let rowBytes = w * 4
        return pixels.withUnsafeMutableBytes { rawBuf -> CGImage? in
            guard let ptr = rawBuf.baseAddress else { return nil }
            guard let ctx = CGContext(
                data: ptr,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: rowBytes,
                space: Self.bgraColorSpace,
                bitmapInfo: Self.bgraBitmapInfo.rawValue
            ) else {
                return nil
            }
            return ctx.makeImage()
        }
    }

    // MARK: - Complete Cat Frame Render Pipeline

    /// Executes the full CPU 3D Z-buffer render pipeline for one cat pose:
    /// quadratic Bezier sweeps -> 3D head/body/ear/foot/tail shading -> crease depth contours -> EDT sticker border.
    public func render(
        skeleton sk: CatSkeletonPose,
        paletteID: CatPaletteID,
        sizePreset: CatSizePreset
    ) -> EllipsoidZBufferRenderResult? {
        let scale = sizePreset.scaleFactor
        beginFrame(scale: scale)
        let palette = paletteID.colors

        // 1. Sweep all 3D anatomical parts into the Z-buffer
        sweepTorsoAndNeck(skeleton: sk, palette: palette, paletteID: paletteID)
        sweepHeadAndCheeks(skeleton: sk, palette: palette)
        sweepEars(skeleton: sk, palette: palette, paletteID: paletteID)
        sweepLimbsAndFeet(skeleton: sk, palette: palette)
        sweepTail(skeleton: sk, palette: palette)

        // 2. Shade 3D body patterns, paws, tail tip, and 3D skull surface facial features
        shadeBodyPixels(skeleton: sk, palette: palette, paletteID: paletteID)
        shadeFootPixels(skeleton: sk, palette: palette)
        shadeTailPixels(skeleton: sk, palette: palette, paletteID: paletteID)
        shadeHeadPixels(skeleton: sk, palette: palette, paletteID: paletteID)

        // 3. Apply depth-difference 3D crease lines on non-ear foreground overlaps
        applyCreasePass(palette: palette, paletteID: paletteID)

        // 4. Single-pass exact EDT warm-white (#F6F6F3) sticker border around overall foreground union
        let borderBGRA = Self.packBGRA(CatPaletteID.warmStickerWhite)
        applyStickerOutlinePass(borderWidthPt: sizePreset.stickerBorderWidth, borderColorBGRA: borderBGRA)

        guard let image = makeCGImage() else { return nil }
        return EllipsoidZBufferRenderResult(
            image: image,
            drawRect: config.drawRect,
            pixelWidth: config.pixelWidth,
            pixelHeight: config.pixelHeight
        )
    }

    // MARK: - Analytic Sphere & Oriented Ellipsoid Primitives

    /// Fast analytic ray-sphere intersection in orthographic camera coordinates.
    public func rasterizeSphere(
        center: Vec3,
        radius: Double,
        partID: CatPartID,
        colorBGRA: UInt32,
        shadeFlags: UInt8 = 0
    ) {
        guard center.isFinite, radius.isFinite, radius > 0.02 else { return }
        let (cu, cv, cd) = projectToCamera(center)
        let w = config.pixelWidth
        let h = config.pixelHeight

        let pxMin = max(0, Int(floor((cu - radius - uOrigin3D) * invStep3D)))
        let pxMax = min(w - 1, Int(ceil((cu + radius - uOrigin3D) * invStep3D)))
        let pyMin = max(0, Int(floor((vTop3D - (cv + radius)) * invStep3D)))
        let pyMax = min(h - 1, Int(ceil((vTop3D - (cv - radius)) * invStep3D)))
        guard pxMin <= pxMax, pyMin <= pyMax else { return }

        let r2 = Float(radius * radius)
        let cuF = Float(cu)
        let cvF = Float(cv)
        let cdF = Float(cd)
        let u0 = Float(uOrigin3D)
        let vTop = Float(vTop3D)
        let stepF = Float(step3D)
        let partRaw = partID.rawValue

        var hitMinX = w
        var hitMaxX = -1
        var hitMinY = h
        var hitMaxY = -1

        depth.withUnsafeMutableBufferPointer { depthBuf in
            parts.withUnsafeMutableBufferPointer { partsBuf in
                pixels.withUnsafeMutableBufferPointer { pxBuf in
                    flags.withUnsafeMutableBufferPointer { flagBuf in
                        guard let dPtr = depthBuf.baseAddress,
                              let pPtr = partsBuf.baseAddress,
                              let cPtr = pxBuf.baseAddress,
                              let fPtr = flagBuf.baseAddress
                        else { return }

                        for py in pyMin...pyMax {
                            let v = vTop - Float(py) * stepF
                            let dv = v - cvF
                            let dv2 = dv * dv
                            if dv2 > r2 { continue }
                            let rowBase = py * w
                            for px in pxMin...pxMax {
                                let u = u0 + Float(px) * stepF
                                let du = u - cuF
                                let dist2 = du * du + dv2
                                if dist2 <= r2 {
                                    let dHit = cdF + sqrtf(r2 - dist2)
                                    let idx = rowBase + px
                                    if pPtr[idx] == 0 || dHit > dPtr[idx] {
                                        dPtr[idx] = dHit
                                        pPtr[idx] = partRaw
                                        cPtr[idx] = colorBGRA
                                        fPtr[idx] = shadeFlags
                                    }
                                    if px < hitMinX { hitMinX = px }
                                    if px > hitMaxX { hitMaxX = px }
                                    if py < hitMinY { hitMinY = py }
                                    if py > hitMaxY { hitMaxY = py }
                                }
                            }
                        }
                    }
                }
            }
        }

        if hitMaxX >= hitMinX && hitMaxY >= hitMinY {
            expandBounds(partID: partID, minX: hitMinX, maxX: hitMaxX, minY: hitMinY, maxY: hitMaxY)
        }
    }

    /// General analytic ray-ellipsoid intersection using once-per-ellipsoid inverse-scaled basis `(mU, mV, mD)`
    /// and exact tight 2D axis-aligned bounding box.
    public func rasterizeEllipsoid(
        center: Vec3,
        axisU: Vec3,
        axisV: Vec3,
        axisW: Vec3,
        radii: Vec3,
        partID: CatPartID,
        colorBGRA: UInt32,
        shadeFlags: UInt8 = 0,
        earFrontNormal: Vec3? = nil
    ) {
        guard center.isFinite, radii.isFinite,
              radii.x > 0.02, radii.y > 0.02, radii.z > 0.02
        else { return }

        let uAx = axisU.normalized(fallback: .unitX)
        let vAx = axisV.normalized(fallback: .unitY)
        let wAx = axisW.normalized(fallback: .unitZ)

        let invRx = 1.0 / radii.x
        let invRy = 1.0 / radii.y
        let invRz = 1.0 / radii.z

        // Precompute inverse-scaled camera basis columns (mU, mV, mD) once per ellipsoid
        let mU = Vec3(x: camRight.dot(uAx) * invRx, y: camRight.dot(vAx) * invRy, z: camRight.dot(wAx) * invRz)
        let mV = Vec3(x: camUp.dot(uAx) * invRx,    y: camUp.dot(vAx) * invRy,    z: camUp.dot(wAx) * invRz)
        let mD = Vec3(x: camFront.dot(uAx) * invRx, y: camFront.dot(vAx) * invRy, z: camFront.dot(wAx) * invRz)

        let A = mD.dot(mD)
        guard A > 1e-8, A.isFinite else { return }
        let invA = 1.0 / A

        let cUU = mU.dot(mU)
        let cUV = mU.dot(mV)
        let cVV = mV.dot(mV)
        let cUD = mU.dot(mD)
        let cVD = mV.dot(mD)

        // Exact tight 2D orthographic support extents along camRight (u) and camUp (v)
        let maxDu = sqrt(
            pow(camRight.dot(uAx) * radii.x, 2.0) +
            pow(camRight.dot(vAx) * radii.y, 2.0) +
            pow(camRight.dot(wAx) * radii.z, 2.0)
        )
        let maxDv = sqrt(
            pow(camUp.dot(uAx) * radii.x, 2.0) +
            pow(camUp.dot(vAx) * radii.y, 2.0) +
            pow(camUp.dot(wAx) * radii.z, 2.0)
        )

        let (cu, cv, cd) = projectToCamera(center)
        let w = config.pixelWidth
        let h = config.pixelHeight

        let pxMin = max(0, Int(floor((cu - maxDu - uOrigin3D) * invStep3D)))
        let pxMax = min(w - 1, Int(ceil((cu + maxDu - uOrigin3D) * invStep3D)))
        let pyMin = max(0, Int(floor((vTop3D - (cv + maxDv)) * invStep3D)))
        let pyMax = min(h - 1, Int(ceil((vTop3D - (cv - maxDv)) * invStep3D)))
        guard pxMin <= pxMax, pyMin <= pyMax else { return }

        let aF = Float(A)
        let invAF = Float(invA)
        let cUUF = Float(cUU)
        let twoCUVF = Float(2.0 * cUV)
        let cVVF = Float(cVV)
        let cUDF = Float(cUD)
        let cVDF = Float(cVD)

        let cuF = Float(cu)
        let cvF = Float(cv)
        let cdF = Float(cd)
        let u0 = Float(uOrigin3D)
        let vTop = Float(vTop3D)
        let stepF = Float(step3D)
        let partRaw = partID.rawValue

        // Precompute dot(cam*, earFrontNormal) for O(1) front-concave-ear test on hit pixels
        let trackEarFront = earFrontNormal != nil
        let efU = Float(earFrontNormal.map { camRight.dot($0) } ?? 0.0)
        let efV = Float(earFrontNormal.map { camUp.dot($0) } ?? 0.0)
        let efD = Float(earFrontNormal.map { camFront.dot($0) } ?? 0.0)

        var hitMinX = w
        var hitMaxX = -1
        var hitMinY = h
        var hitMaxY = -1

        depth.withUnsafeMutableBufferPointer { depthBuf in
            parts.withUnsafeMutableBufferPointer { partsBuf in
                pixels.withUnsafeMutableBufferPointer { pxBuf in
                    flags.withUnsafeMutableBufferPointer { flagBuf in
                        guard let dPtr = depthBuf.baseAddress,
                              let pPtr = partsBuf.baseAddress,
                              let cPtr = pxBuf.baseAddress,
                              let fPtr = flagBuf.baseAddress
                        else { return }

                        for py in pyMin...pyMax {
                            let v = vTop - Float(py) * stepF
                            let dv = v - cvF
                            let dv2 = dv * dv
                            let dvCVV = dv2 * cVVF
                            let dvCVD = dv * cVDF
                            let rowBase = py * w

                            for px in pxMin...pxMax {
                                let u = u0 + Float(px) * stepF
                                let du = u - cuF
                                let B = du * cUDF + dvCVD
                                let W2 = du * du * cUUF + du * dv * twoCUVF + dvCVV
                                let disc = B * B - aF * (W2 - 1.0)
                                if disc >= 0.0 {
                                    let dd = (-B + sqrtf(disc)) * invAF
                                    let dHit = cdF + dd
                                    let idx = rowBase + px
                                    if pPtr[idx] == 0 || dHit > dPtr[idx] {
                                        dPtr[idx] = dHit
                                        pPtr[idx] = partRaw
                                        cPtr[idx] = colorBGRA
                                        var outFlags = shadeFlags
                                        if trackEarFront {
                                            let frontDot = du * efU + dv * efV + dd * efD
                                            if frontDot > 0.12 {
                                                outFlags |= Self.earFrontFaceBit
                                            }
                                        }
                                        fPtr[idx] = outFlags
                                    }
                                    if px < hitMinX { hitMinX = px }
                                    if px > hitMaxX { hitMaxX = px }
                                    if py < hitMinY { hitMinY = py }
                                    if py > hitMaxY { hitMaxY = py }
                                }
                            }
                        }
                    }
                }
            }
        }

        if hitMaxX >= hitMinX && hitMaxY >= hitMinY {
            expandBounds(partID: partID, minX: hitMinX, maxX: hitMaxX, minY: hitMinY, maxY: hitMaxY)
        }
    }

    @inline(__always)
    private func expandBounds(partID: CatPartID, minX: Int, maxX: Int, minY: Int, maxY: Int) {
        if minX < dirtyMinX { dirtyMinX = minX }
        if maxX > dirtyMaxX { dirtyMaxX = maxX }
        if minY < dirtyMinY { dirtyMinY = minY }
        if maxY > dirtyMaxY { dirtyMaxY = maxY }

        switch partID {
        case .body:
            if minX < bodyMinX { bodyMinX = minX }
            if maxX > bodyMaxX { bodyMaxX = maxX }
            if minY < bodyMinY { bodyMinY = minY }
            if maxY > bodyMaxY { bodyMaxY = maxY }
        case .head:
            if minX < headMinX { headMinX = minX }
            if maxX > headMaxX { headMaxX = maxX }
            if minY < headMinY { headMinY = minY }
            if maxY > headMaxY { headMaxY = maxY }
        case .leftEar, .rightEar:
            if minX < earMinX { earMinX = minX }
            if maxX > earMaxX { earMaxX = maxX }
            if minY < earMinY { earMinY = minY }
            if maxY > earMaxY { earMaxY = maxY }
        case .frontLeftFoot, .frontRightFoot, .backLeftFoot, .backRightFoot:
            if minX < footMinX { footMinX = minX }
            if maxX > footMaxX { footMaxX = maxX }
            if minY < footMinY { footMinY = minY }
            if maxY > footMaxY { footMaxY = maxY }
        case .tail:
            if minX < tailMinX { tailMinX = minX }
            if maxX > tailMaxX { tailMaxX = maxX }
            if minY < tailMinY { tailMinY = minY }
            if maxY > tailMaxY { tailMaxY = maxY }
        default:
            break
        }
    }

    // MARK: - Continuous Quadratic Bezier Anatomical Sweeps

    private func sweepTorsoAndNeck(
        skeleton sk: CatSkeletonPose,
        palette: CatColorPalette,
        paletteID: CatPaletteID
    ) {
        let baseBGRA = Self.packBGRA(palette.baseCoat)
        let plumpBonus: Double
        switch sk.behaviorState {
        case .sit, .waitThinking, .pawBoth:
            plumpBonus = 1.045
        default:
            plumpBonus = 1.0
        }

        // Quadratic Bezier 1: rump -> torso -> chest (9 spheres)
        // Choose control point so B(0.5) passes through `sk.torso`.
        let bodyCtrl = sk.torso * 2.0 - (sk.rump + sk.chest) * 0.5
        let rRump = sk.rumpRadius * plumpBonus
        let rTorso = sk.torsoRadius * plumpBonus
        let rChest = sk.chestRadius * plumpBonus

        let bodySteps = 9
        for i in 0..<bodySteps {
            let t = Double(i) / Double(bodySteps - 1)
            let pos = Self.quadBezier(sk.rump, bodyCtrl, sk.chest, t: t)
            let r: Double
            if t < 0.5 {
                r = AngleMath.lerp(rRump, rTorso, t: t * 2.0)
            } else {
                r = AngleMath.lerp(rTorso, rChest, t: (t - 0.5) * 2.0)
            }
            rasterizeSphere(center: pos, radius: r, partID: .body, colorBGRA: baseBGRA)
        }

        // Quadratic Bezier 2: chest -> neck -> embedded head root (5 spheres) -> total 14 torso/neck segments
        let headRoot = Vec3.lerp(sk.neck, sk.head, t: 0.72)
        let rNeck = 5.3 / sqrt(sk.squashStretch)
        let rHeadRoot = sk.headRadius * 0.62
        let neckSteps = 5
        for i in 1...neckSteps {
            let t = Double(i) / Double(neckSteps)
            let pos = Self.quadBezier(sk.chest, sk.neck, headRoot, t: t)
            let r: Double
            if t < 0.5 {
                r = AngleMath.lerp(rChest * 0.96, rNeck, t: t * 2.0)
            } else {
                r = AngleMath.lerp(rNeck, rHeadRoot, t: (t - 0.5) * 2.0)
            }
            rasterizeSphere(center: pos, radius: r, partID: .body, colorBGRA: baseBGRA)
        }

        _ = paletteID
    }

    private func sweepHeadAndCheeks(skeleton sk: CatSkeletonPose, palette: CatColorPalette) {
        let baseBGRA = Self.packBGRA(palette.baseCoat)

        // Plump oriented cranium ellipsoid slightly wider across cheeks for endearing toy silhouette
        rasterizeEllipsoid(
            center: sk.head,
            axisU: sk.headForward,
            axisV: sk.headLeft,
            axisW: sk.headUp,
            radii: Vec3(x: sk.headRadius * 0.96, y: sk.headRadius * 1.05, z: sk.headRadius * 0.96),
            partID: .head,
            colorBGRA: baseBGRA
        )

        // Soft cheek ellipsoids blending into lower sides of face
        let cheekRadii = Vec3(x: sk.cheekRadius * 0.94, y: sk.cheekRadius * 1.04, z: sk.cheekRadius * 0.94)
        rasterizeEllipsoid(
            center: sk.leftCheek,
            axisU: sk.headForward,
            axisV: sk.headLeft,
            axisW: sk.headUp,
            radii: cheekRadii,
            partID: .head,
            colorBGRA: baseBGRA
        )
        rasterizeEllipsoid(
            center: sk.rightCheek,
            axisU: sk.headForward,
            axisV: sk.headLeft,
            axisW: sk.headUp,
            radii: cheekRadii,
            partID: .head,
            colorBGRA: baseBGRA
        )

        // Plump muzzle ellipsoid
        rasterizeEllipsoid(
            center: sk.muzzle,
            axisU: sk.headForward,
            axisV: sk.headLeft,
            axisW: sk.headUp,
            radii: Vec3(x: sk.muzzleRadius * 1.06, y: sk.muzzleRadius * 1.15, z: sk.muzzleRadius * 0.92),
            partID: .head,
            colorBGRA: baseBGRA
        )
    }

    private func sweepEars(
        skeleton sk: CatSkeletonPose,
        palette: CatColorPalette,
        paletteID: CatPaletteID
    ) {
        let headDepth = projectToCamera(sk.head).d
        let ears: [(ear: CatEarPose, isLeft: Bool, partID: CatPartID)] = [
            (sk.leftEar, true, .leftEar),
            (sk.rightEar, false, .rightEar)
        ]

        for entry in ears {
            let ear = entry.ear
            let baseMid = (ear.baseOuter + ear.baseInner) * 0.5
            let earDepth = projectToCamera(baseMid).d
            // `earDepth` smaller means farther from camera
            let farFactor = AngleMath.clamp((headDepth - earDepth - 0.5) / 4.2, min: 0.0, max: 1.0)
            let farQuant = UInt8(min(15, max(0, Int((farFactor * 15.0).rounded()))))

            let baseCoat: CatRGBA
            if entry.isLeft && (paletteID == .apricotCream || paletteID == .calicoRagdoll) {
                baseCoat = palette.primaryPatch
            } else if !entry.isLeft && paletteID == .calicoRagdoll {
                baseCoat = palette.secondaryPatch
            } else {
                baseCoat = palette.baseCoat
            }
            let shadedCoat = Self.lerpRGBA(baseCoat, palette.depthShade, t: farFactor * 0.85)
            let coatBGRA = Self.packBGRA(shadedCoat)

            // Embed ear base slightly inside skull for seamless fusion without notches
            let rootCenter = Vec3.lerp(baseMid, sk.head, t: 0.18)
            let softTip = Vec3.lerp(rootCenter, ear.tip, t: 0.93)
            let earAxis = (softTip - rootCenter).normalized(fallback: sk.headUp)
            let rawWidthDir = (ear.baseOuter - ear.baseInner)
            let rWidthBase = max(3.2, rawWidthDir.length * 0.52)
            let widthOrtho = (rawWidthDir - earAxis * rawWidthDir.dot(earAxis)).normalized(fallback: sk.headLeft)
            let frontOrtho = (ear.frontNormal - earAxis * ear.frontNormal.dot(earAxis) - widthOrtho * ear.frontNormal.dot(widthOrtho)).normalized(fallback: sk.headForward)

            let ctrl = Vec3.lerp(rootCenter, softTip, t: 0.45) + widthOrtho * 0.42
            let rThickBase = 2.35

            let earSteps = 16
            let showInnerFace = camFront.dot(ear.frontNormal) > 0.06

            for i in 0..<earSteps {
                let t = Double(i) / Double(earSteps - 1)
                let pos = Self.quadBezier(rootCenter, ctrl, softTip, t: t)
                // Power taper with fuller triangular feline ear flanks and soft rounded tip
                let rW = max(1.05, rWidthBase * pow(1.0 - t * 0.86, 0.62))
                let rT = max(0.85, rThickBase * pow(1.0 - t * 0.84, 0.58))
                let rH = max(1.15, rW * 0.82)

                rasterizeEllipsoid(
                    center: pos,
                    axisU: widthOrtho,
                    axisV: frontOrtho,
                    axisW: earAxis,
                    radii: Vec3(x: rW, y: rT, z: rH),
                    partID: entry.partID,
                    colorBGRA: coatBGRA,
                    shadeFlags: farQuant,
                    earFrontNormal: showInnerFace ? frontOrtho : nil
                )
            }

            // Shade front-facing inner ear pocket strictly inside ear pixels
            if showInnerFace && earMaxX >= earMinX && earMaxY >= earMinY {
                shadeInnerEar(
                    ear: ear,
                    partID: entry.partID,
                    rootCenter: rootCenter,
                    earAxis: earAxis,
                    widthDir: widthOrtho,
                    earLength: max(1.0, (softTip - rootCenter).length),
                    rWidthBase: rWidthBase,
                    innerEarColor: palette.innerEar,
                    baseColor: shadedCoat
                )
            }
        }
    }

    private func shadeInnerEar(
        ear: CatEarPose,
        partID: CatPartID,
        rootCenter: Vec3,
        earAxis: Vec3,
        widthDir: Vec3,
        earLength: Double,
        rWidthBase: Double,
        innerEarColor: CatRGBA,
        baseColor: CatRGBA
    ) {
        let partRaw = partID.rawValue
        let w = config.pixelWidth
        let minX = max(0, earMinX)
        let maxX = min(w - 1, earMaxX)
        let minY = max(0, earMinY)
        let maxY = min(config.pixelHeight - 1, earMaxY)
        guard minX <= maxX, minY <= maxY else { return }

        let invLen = 1.0 / earLength
        let invWidth = 1.0 / rWidthBase
        let innerBGRA = Self.packBGRA(Self.lerpRGBA(baseColor, innerEarColor, t: innerEarColor.a))
        let midBGRA = Self.packBGRA(Self.lerpRGBA(baseColor, innerEarColor, t: innerEarColor.a * 0.55))

        for py in minY...maxY {
            let rowBase = py * w
            for px in minX...maxX {
                let idx = rowBase + px
                guard parts[idx] == partRaw, (flags[idx] & Self.earFrontFaceBit) != 0 else { continue }
                let (u, v) = pixelCenter3D(px: px, py: py)
                let d = Double(depth[idx])
                let world = camRight * u + camUp * v + camFront * d
                let rel = world - rootCenter
                let h = rel.dot(earAxis) * invLen
                if h <= 0.16 || h >= 0.78 { continue }
                let lat = abs(rel.dot(widthDir) * invWidth)
                let halfMaxW = 0.54 * (1.0 - (h - 0.16) / 0.66)
                if lat < halfMaxW {
                    let edgeDist = halfMaxW - lat
                    pixels[idx] = edgeDist > 0.08 ? innerBGRA : midBGRA
                }
            }
        }
        _ = ear
    }

    private func sweepLimbsAndFeet(skeleton sk: CatSkeletonPose, palette: CatColorPalette) {
        let rumpD = projectToCamera(sk.rump).d
        let chestD = projectToCamera(sk.chest).d

        let limbs: [(
            limb: CatLimbPose,
            legPart: CatPartID,
            footPart: CatPartID,
            refDepth: Double,
            forwardAxis: Vec3,
            leftAxis: Vec3
        )] = [
            (sk.frontLeftLeg, .frontLeftLeg, .frontLeftFoot, chestD, sk.bodyForward, sk.bodyLeft),
            (sk.frontRightLeg, .frontRightLeg, .frontRightFoot, chestD, sk.bodyForward, sk.bodyLeft),
            (sk.backLeftLeg, .backLeftLeg, .backLeftFoot, rumpD, sk.bodyForward, sk.bodyLeft),
            (sk.backRightLeg, .backRightLeg, .backRightFoot, rumpD, sk.bodyForward, sk.bodyLeft)
        ]

        for entry in limbs {
            let l = entry.limb
            let meanD = (
                projectToCamera(l.root).d +
                projectToCamera(l.joint).d +
                projectToCamera(l.ankle).d +
                projectToCamera(l.paw).d
            ) * 0.25
            let depthDelta = entry.refDepth - meanD
            let farFactor = AngleMath.clamp((depthDelta - 0.35) / 4.8, min: 0.0, max: 1.0)
            let farQuant = UInt8(min(15, max(0, Int((farFactor * 15.0).rounded()))))

            let limbCoat = Self.lerpRGBA(palette.baseCoat, palette.depthShade, t: farFactor)
            let limbBGRA = Self.packBGRA(limbCoat)

            // 11-sphere sweep along 3-segment feline Z-fold: 4 on upper, 4 on mid, 3 on lower
            let seg1Count = 4
            for i in 0..<seg1Count {
                let t = Double(i) / Double(seg1Count)
                let pos = Vec3.lerp(l.root, l.joint, t: t)
                let r = AngleMath.lerp(l.upperRadius, l.midRadius, t: t)
                rasterizeSphere(center: pos, radius: r, partID: entry.legPart, colorBGRA: limbBGRA, shadeFlags: farQuant)
            }

            let seg2Count = 4
            for i in 0..<seg2Count {
                let t = Double(i) / Double(seg2Count)
                let pos = Vec3.lerp(l.joint, l.ankle, t: t)
                let r = AngleMath.lerp(l.midRadius, l.lowerRadius, t: t)
                rasterizeSphere(center: pos, radius: r, partID: entry.legPart, colorBGRA: limbBGRA, shadeFlags: farQuant)
            }

            let seg3Count = 3
            for i in 0..<seg3Count {
                let t = Double(i) / Double(seg3Count)
                let pos = Vec3.lerp(l.ankle, l.paw, t: t)
                let r = AngleMath.lerp(l.lowerRadius, l.pawRadius * 0.90, t: t)
                rasterizeSphere(center: pos, radius: r, partID: entry.legPart, colorBGRA: limbBGRA, shadeFlags: farQuant)
            }

            // Independent rounded forward-reaching paw ellipsoid
            let pawStepDir = (l.paw - l.ankle)
            let horizDir = Vec3(x: pawStepDir.x, y: pawStepDir.y, z: 0.0)
            let pawFwd = horizDir.lengthSquared > 0.04
                ? horizDir.normalized(fallback: entry.forwardAxis)
                : Vec3(x: entry.forwardAxis.x, y: entry.forwardAxis.y, z: 0.0).normalized(fallback: .unitX)
            let pawUp = Vec3.unitZ
            let pawLeft = pawUp.cross(pawFwd).normalized(fallback: entry.leftAxis)
            let pawCenter = l.paw + pawFwd * (l.pawRadius * 0.16)
            let pr = l.pawRadius

            rasterizeEllipsoid(
                center: pawCenter,
                axisU: pawFwd,
                axisV: pawLeft,
                axisW: pawUp,
                radii: Vec3(x: pr * 1.20, y: pr * 1.03, z: pr * 0.88),
                partID: entry.footPart,
                colorBGRA: limbBGRA,
                shadeFlags: farQuant
            )
        }
    }

    private func sweepTail(skeleton sk: CatSkeletonPose, palette: CatColorPalette) {
        let pts = sk.tailPoints
        let rads = sk.tailRadii
        let count = min(pts.count, rads.count)
        guard count >= 2 else { return }

        let sampleCount = 25

        // Build C1 midpoint quadratic Bezier spline spans for 10-node tail (zero array allocations)
        if count >= 4 {
            let spanCount = count - 2 // 8 spans for 10 nodes
            for s in 0..<sampleCount {
                let uGlobal = Double(s) / Double(sampleCount - 1)
                let scaled = uGlobal * Double(spanCount)
                let span = min(spanCount - 1, max(0, Int(floor(scaled))))
                let localT = AngleMath.clamp(scaled - Double(span), min: 0.0, max: 1.0)

                let a: Vec3 = (span == 0) ? pts[0] : (pts[span] + pts[span + 1]) * 0.5
                let ctrl: Vec3 = pts[span + 1]
                let b: Vec3 = (span == spanCount - 1) ? pts[count - 1] : (pts[span + 1] + pts[span + 2]) * 0.5

                var pos = Self.quadBezier(a, ctrl, b, t: localT)

                // Smoothly interpolate radius along the 10-node radii array
                let radScaled = uGlobal * Double(count - 1)
                let rIdx = min(count - 2, max(0, Int(floor(radScaled))))
                let rFrac = radScaled - Double(rIdx)
                let r = AngleMath.lerp(rads[rIdx], rads[rIdx + 1], t: rFrac)

                // Enforce floor clearance strictly (z >= r)
                pos.z = max(pos.z, r)

                // Encode smooth longitudinal parameter uGlobal (0..255) in shadeFlags for band-free pixel shading
                let uByte = UInt8(min(255, max(0, Int((uGlobal * 255.0).rounded()))))
                rasterizeSphere(
                    center: pos,
                    radius: r,
                    partID: .tail,
                    colorBGRA: Self.packBGRA(palette.baseCoat),
                    shadeFlags: uByte
                )
            }
        } else {
            for i in 0..<count {
                var pos = pts[i]
                let r = rads[i]
                pos.z = max(pos.z, r)
                rasterizeSphere(center: pos, radius: r, partID: .tail, colorBGRA: Self.packBGRA(palette.baseCoat))
            }
        }
    }

    // MARK: - 3D Surface Shading Passes

    private func shadeBodyPixels(
        skeleton sk: CatSkeletonPose,
        palette: CatColorPalette,
        paletteID: CatPaletteID
    ) {
        guard bodyMaxX >= bodyMinX, bodyMaxY >= bodyMinY else { return }
        let w = config.pixelWidth
        let minX = max(0, bodyMinX)
        let maxX = min(w - 1, bodyMaxX)
        let minY = max(0, bodyMinY)
        let maxY = min(config.pixelHeight - 1, bodyMaxY)
        let bodyRaw = CatPartID.body.rawValue

        let f = sk.bodyForward
        let l = sk.bodyLeft
        let u = sk.bodyUp

        let stripeColor = Self.lerpRGBA(palette.baseCoat, palette.stripeAccent, t: palette.stripeAccent.a)
        let isDizzyFlipped = sk.behaviorState == .dizzy && abs(sk.bodyRoll) > 1.5
        let orangePatchCenter = sk.torso - l * 2.6 + u * 2.8 + f * 2.8
        let cocoaPatchCenter = sk.rump + l * 2.7 + u * 2.4 - f * 1.2
        let bibCenter = sk.chest + f * 4.4 - u * 1.0
        let aaUnit = max(0.32, step3D * 1.1)

        // Four dorsal stripe X-offsets along spine for apricot tabby
        let stripeOffsets: [Double] = [-7.8, -2.8, 2.2, 7.0]

        for py in minY...maxY {
            let rowBase = py * w
            for px in minX...maxX {
                let idx = rowBase + px
                guard parts[idx] == bodyRaw else { continue }
                let (cu, cv) = pixelCenter3D(px: px, py: py)
                let d = Double(depth[idx])
                let world = camRight * cu + camUp * cv + camFront * d
                let rel = world - sk.torso

                let fwd = rel.dot(f)
                let lat = rel.dot(l)
                let upVal = rel.dot(u)

                var col = palette.baseCoat

                switch paletteID {
                case .obsidian:
                    // Smooth ellipsoidal neutral charcoal velvet dorsal & chest accent
                    if upVal > 1.6 {
                        let saddleDist = hypot(fwd / 9.8, lat / 4.4)
                        let upT = AngleMath.smoothstep((upVal - 2.0) / 1.4)
                        let radT = AngleMath.smoothstep((1.05 - saddleDist) / 0.20)
                        let t = upT * radT
                        if t > 0.01 { col = Self.lerpRGBA(col, palette.primaryPatch, t: t) }
                    }
                    let bibDist = (world - bibCenter).length
                    if bibDist < 4.9 {
                        let t = AngleMath.smoothstep((4.7 - bibDist) / aaUnit)
                        col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                    }

                case .apricotCream:
                    // Crisp dorsal tabby stripes wrapping cleanly around upper spine
                    if upVal > 1.2 && abs(lat) < 5.8 {
                        let latFade = AngleMath.smoothstep((5.6 - abs(lat)) / 1.0) * AngleMath.smoothstep((upVal - 1.4) / 0.8)
                        for sx in stripeOffsets {
                            let dx = abs(fwd - sx)
                            if dx < 1.05 + aaUnit {
                                let t = AngleMath.smoothstep((1.02 - dx) / aaUnit) * latFade
                                if t > 0.01 {
                                    col = Self.lerpRGBA(col, stripeColor, t: t)
                                }
                                break
                            }
                        }
                    }
                    // Cream chest bib & warm underside
                    let bibDist = (world - bibCenter).length
                    if bibDist < 5.1 {
                        let t = AngleMath.smoothstep((4.8 - bibDist) / aaUnit)
                        col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                    } else if upVal < -2.2 {
                        let t = AngleMath.smoothstep((-2.2 - upVal) / 1.0)
                        col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                    }

                case .calicoRagdoll:
                    let dOrange = (world - orangePatchCenter).length
                    if dOrange < 7.0 {
                        let t = AngleMath.smoothstep((6.8 - dOrange) / aaUnit)
                        col = Self.lerpRGBA(col, palette.primaryPatch, t: t)
                    }
                    let dCocoa = (world - cocoaPatchCenter).length
                    if dCocoa < 6.6 {
                        let t = AngleMath.smoothstep((6.4 - dCocoa) / aaUnit)
                        col = Self.lerpRGBA(col, palette.secondaryPatch, t: t)
                    }
                    let bibDist = (world - bibCenter).length
                    if bibDist < 4.9 {
                        let t = AngleMath.smoothstep((4.6 - bibDist) / aaUnit)
                        col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                    }

                case .smokyBlue:
                    if upVal > 1.5 {
                        let saddleDist = hypot(fwd / 10.4, lat / 5.2)
                        let upT = AngleMath.smoothstep((upVal - 1.8) / 1.2)
                        let radT = AngleMath.smoothstep((1.05 - saddleDist) / 0.18)
                        let t = upT * radT
                        if t > 0.01 { col = Self.lerpRGBA(col, palette.primaryPatch, t: t) }
                    }
                    let bibDist = (world - bibCenter).length
                    if bibDist < 5.1 {
                        let t = AngleMath.smoothstep((4.8 - bibDist) / aaUnit)
                        col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                    }
                }

                // Belly patch revealed in dizzy Stage 2 flip
                if isDizzyFlipped && upVal < -2.0 && abs(lat) < 5.4 {
                    let t = AngleMath.smoothstep((-2.0 - upVal) / 0.8) * AngleMath.smoothstep((5.4 - abs(lat)) / 0.8)
                    col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                }

                pixels[idx] = Self.packBGRA(col)
            }
        }
    }

    private func shadeFootPixels(skeleton sk: CatSkeletonPose, palette: CatColorPalette) {
        guard footMaxX >= footMinX, footMaxY >= footMinY else { return }
        let w = config.pixelWidth
        let minX = max(0, footMinX)
        let maxX = min(w - 1, footMaxX)
        let minY = max(0, footMinY)
        let maxY = min(config.pixelHeight - 1, footMaxY)

        let paws: [(part: CatPartID, limb: CatLimbPose)] = [
            (.frontLeftFoot, sk.frontLeftLeg),
            (.frontRightFoot, sk.frontRightLeg),
            (.backLeftFoot, sk.backLeftLeg),
            (.backRightFoot, sk.backRightLeg)
        ]

        for py in minY...maxY {
            let rowBase = py * w
            for px in minX...maxX {
                let idx = rowBase + px
                let pRaw = parts[idx]
                guard pRaw >= CatPartID.frontLeftFoot.rawValue && pRaw <= CatPartID.backRightFoot.rawValue else {
                    continue
                }
                let entry = paws[Int(pRaw - CatPartID.frontLeftFoot.rawValue)]
                let farFactor = Double(flags[idx] & Self.farFactorMask) / 15.0
                let (u, v) = pixelCenter3D(px: px, py: py)
                let d = Double(depth[idx])
                let world = camRight * u + camUp * v + camFront * d

                // Distal forward/lower region of paw gets clean paw sock highlight
                let toPaw = world - entry.limb.ankle
                let alongPaw = toPaw.dot((entry.limb.paw - entry.limb.ankle).normalized(fallback: .unitX))
                let distFromAnkle = (entry.limb.paw - entry.limb.ankle).length
                if alongPaw > distFromAnkle * 0.52 {
                    let sockTarget = CatRGBA(
                        r: palette.bellyHighlight.r * (1.0 - 0.13 * farFactor),
                        g: palette.bellyHighlight.g * (1.0 - 0.13 * farFactor),
                        b: palette.bellyHighlight.b * (1.0 - 0.12 * farFactor),
                        a: palette.bellyHighlight.a
                    )
                    pixels[idx] = Self.packBGRA(sockTarget)
                }
            }
        }
    }

    private func shadeTailPixels(skeleton sk: CatSkeletonPose, palette: CatColorPalette, paletteID: CatPaletteID) {
        guard tailMaxX >= tailMinX, tailMaxY >= tailMinY else { return }
        let w = config.pixelWidth
        let minX = max(0, tailMinX)
        let maxX = min(w - 1, tailMaxX)
        let minY = max(0, tailMinY)
        let maxY = min(config.pixelHeight - 1, tailMaxY)
        let tailRaw = CatPartID.tail.rawValue
        let rumpD = projectToCamera(sk.rump).d
        let tipTarget = paletteID == .calicoRagdoll ? palette.secondaryPatch : palette.primaryPatch

        let pts = sk.tailPoints
        let hasTipSpan = pts.count >= 8
        let tipStart = hasTipSpan ? pts[pts.count - 4] : .zero
        let tipEnd = hasTipSpan ? pts[pts.count - 1] : .zero
        let tipVec = tipEnd - tipStart
        let tipLen = max(1.0, tipVec.length)
        let tipDir = tipVec * (1.0 / tipLen)

        for py in minY...maxY {
            let rowBase = py * w
            for px in minX...maxX {
                let idx = rowBase + px
                guard parts[idx] == tailRaw else { continue }
                let farFactor = AngleMath.clamp((rumpD - Double(depth[idx]) - 0.8) / 5.5, min: 0.0, max: 1.0)
                let tipBlend: Double
                if hasTipSpan {
                    let (u, v) = pixelCenter3D(px: px, py: py)
                    let world = camRight * u + camUp * v + camFront * Double(depth[idx])
                    let proj = (world - tipStart).dot(tipDir) / tipLen
                    tipBlend = AngleMath.smoothstep(proj / 0.85)
                } else {
                    let uGlobal = Double(flags[idx]) / 255.0
                    tipBlend = AngleMath.smoothstep((uGlobal - 0.66) / 0.16)
                }
                let baseCol = Self.lerpRGBA(palette.baseCoat, tipTarget, t: tipBlend)
                let finalCol = Self.lerpRGBA(baseCol, palette.depthShade, t: farFactor * 0.82)
                pixels[idx] = Self.packBGRA(finalCol)
            }
        }
    }

    private func shadeHeadPixels(
        skeleton sk: CatSkeletonPose,
        palette: CatColorPalette,
        paletteID: CatPaletteID
    ) {
        guard headMaxX >= headMinX, headMaxY >= headMinY else { return }
        let w = config.pixelWidth
        let minX = max(0, headMinX)
        let maxX = min(w - 1, headMaxX)
        let minY = max(0, headMinY)
        let maxY = min(config.pixelHeight - 1, headMaxY)
        let headRaw = CatPartID.head.rawValue

        let f = sk.headForward
        let l = sk.headLeft
        let u = sk.headUp

        let leftEyeFacing = camFront.dot(sk.leftEye.normal) > 0.04
        let rightEyeFacing = camFront.dot(sk.rightEye.normal) > 0.04
        let leftCheekFacing = camFront.dot((f * 0.72 + l * 0.68 - u * 0.08).normalized()) > 0.08
        let rightCheekFacing = camFront.dot((f * 0.72 - l * 0.68 - u * 0.08).normalized()) > 0.08
        let noseFacing = camFront.dot((f * 0.98 - u * 0.15).normalized()) > 0.05
        let mouthFacing = camFront.dot((f * 0.92 - u * 0.25).normalized()) > 0.08
        let muzzleFacing = camFront.dot(f) > -0.10
        let foreheadFacing = camFront.dot((f * 0.65 + u * 0.76).normalized()) > 0.05

        let crownLeftCenter = sk.head + l * 5.2 + u * 4.8 + f * 1.0
        let crownRightCenter = sk.head - l * 5.2 + u * 4.4 - f * 0.9

        let sparkleCol = CatRGBA(r: 1.0, g: 0.995, b: 0.97, a: 1.0)
        let amberRingCol = CatRGBA(r: 0.76, g: 0.47, b: 0.05, a: 1.0)
        let meowMouthPink = CatRGBA(r: 0.93, g: 0.44, b: 0.53, a: 1.0)
        let meowTonguePink = CatRGBA(r: 0.99, g: 0.69, b: 0.75, a: 1.0)
        let aaUnit = max(0.30, step3D * 1.1)

        for py in minY...maxY {
            let rowBase = py * w
            for px in minX...maxX {
                let idx = rowBase + px
                guard parts[idx] == headRaw else { continue }

                let (cu, cv) = pixelCenter3D(px: px, py: py)
                let d = Double(depth[idx])
                let world = camRight * cu + camUp * cv + camFront * d
                let rel = world - sk.head

                let fwd = rel.dot(f)
                let lat = rel.dot(l)
                let upVal = rel.dot(u)
                let relLen = max(1e-4, rel.length)
                let fwdNorm = fwd / relLen
                let dirNorm = rel * (1.0 / relLen)

                var col = palette.baseCoat

                // 1. 3D Head Coat Patches (Calico / Apricot)
                if paletteID == .calicoRagdoll {
                    let dLeft = (world - crownLeftCenter).length
                    if dLeft < 6.6 {
                        let t = AngleMath.smoothstep((6.6 - dLeft) / aaUnit)
                        col = Self.lerpRGBA(col, palette.primaryPatch, t: t)
                    }
                    let dRight = (world - crownRightCenter).length
                    if dRight < 5.4 {
                        let t = AngleMath.smoothstep((5.4 - dRight) / aaUnit)
                        col = Self.lerpRGBA(col, palette.secondaryPatch, t: t)
                    }
                } else if paletteID == .apricotCream {
                    let dCrown = (world - crownLeftCenter).length
                    if dCrown < 5.8 {
                        let t = AngleMath.smoothstep((5.8 - dCrown) / aaUnit)
                        col = Self.lerpRGBA(col, palette.primaryPatch, t: t)
                    }
                }

                // 2. 3D Forehead Tabby Stripes
                if foreheadFacing && (paletteID == .apricotCream || paletteID == .smokyBlue) && fwd > 2.2 && upVal > 3.6 && upVal < 8.4 {
                    let stripeAlpha = (paletteID == .smokyBlue ? 0.50 : 0.90) * palette.stripeAccent.a
                    for latTarget in [-2.2, 0.0, 2.2] {
                        let minU = (latTarget == 0.0) ? 4.2 : 4.8
                        if upVal >= minU && upVal <= 8.0 {
                            let dx = abs(lat - latTarget)
                            if dx < 0.72 + aaUnit {
                                let t = AngleMath.smoothstep((0.72 + aaUnit * 0.5 - dx) / aaUnit) * stripeAlpha
                                col = Self.lerpRGBA(col, palette.stripeAccent, t: t)
                            }
                        }
                    }
                }

                // 3. Muzzle Pad (3D ellipsoid region around front lower face)
                if muzzleFacing && fwd > 4.0 {
                    let mf = (fwd - 7.0) / 4.8
                    let ml = lat / 4.4
                    let mu = (upVal + 2.5) / 3.3
                    let mDist = sqrt(mf * mf + ml * ml + mu * mu)
                    if mDist < 1.08 {
                        let t = AngleMath.smoothstep((1.05 - mDist) / 0.14)
                        col = Self.lerpRGBA(col, palette.bellyHighlight, t: t)
                    }
                }

                // Backface culling for all front-face expression features
                if fwdNorm > 0.05 {
                    var protectedFeature = false

                    // 4. Rosy Cheeks (subtler on Obsidian so carbon black stays crisp)
                    let blushScale = (paletteID == .obsidian) ? 0.55 : 1.0
                    if leftCheekFacing && lat > 2.5 {
                        let cl = (lat - 5.9) / 2.2
                        let cuVal = (upVal + 2.0) / 1.35
                        let cDist = sqrt(cl * cl + cuVal * cuVal)
                        if cDist < 1.15 && fwd > 3.5 {
                            let t = AngleMath.smoothstep((1.10 - cDist) / 0.25) * palette.cheekBlush.a * blushScale
                            col = Self.lerpRGBA(col, palette.cheekBlush, t: t)
                        }
                    }
                    if rightCheekFacing && lat < -2.5 {
                        let cl = (lat + 5.9) / 2.2
                        let cuVal = (upVal + 2.0) / 1.35
                        let cDist = sqrt(cl * cl + cuVal * cuVal)
                        if cDist < 1.15 && fwd > 3.5 {
                            let t = AngleMath.smoothstep((1.10 - cDist) / 0.25) * palette.cheekBlush.a * blushScale
                            col = Self.lerpRGBA(col, palette.cheekBlush, t: t)
                        }
                    }

                    // 5. 3D Spherical Surface Eyes (natural 360-deg perspective & 90-deg side-view visibility)
                    if leftEyeFacing && dirNorm.dot(sk.leftEye.normal) > 0.28 {
                        if let shaded = shadeEyeOnHead(
                            rel: rel,
                            eye: sk.leftEye,
                            palette: palette,
                            expression: sk.expression,
                            eyeOpenness: sk.eyeOpenness,
                            gazeOffset: sk.gazeOffset,
                            aaUnit: aaUnit,
                            sparkleCol: sparkleCol,
                            amberRingCol: amberRingCol,
                            baseColor: col
                        ) {
                            col = shaded.color
                            if shaded.isProtected { protectedFeature = true }
                        }
                    }
                    if rightEyeFacing && dirNorm.dot(sk.rightEye.normal) > 0.28 {
                        if let shaded = shadeEyeOnHead(
                            rel: rel,
                            eye: sk.rightEye,
                            palette: palette,
                            expression: sk.expression,
                            eyeOpenness: sk.eyeOpenness,
                            gazeOffset: sk.gazeOffset,
                            aaUnit: aaUnit,
                            sparkleCol: sparkleCol,
                            amberRingCol: amberRingCol,
                            baseColor: col
                        ) {
                            col = shaded.color
                            if shaded.isProtected { protectedFeature = true }
                        }
                    }

                    // 6. Cute Coral Triangle Nose
                    if noseFacing && fwd > 5.0 && abs(lat) < 1.8 && upVal > -3.0 && upVal < -0.4 {
                        let nx = lat
                        let ny = upVal + 1.65 // top at +0.55, tip at -0.85
                        if ny <= 0.65 && ny >= -0.95 {
                            let tNorm = AngleMath.clamp((ny + 0.85) / 1.40, min: 0.0, max: 1.0)
                            let halfW = 1.25 * tNorm
                            let dEdge = max(abs(nx) - halfW, max(ny - 0.55, -0.85 - ny))
                            if dEdge < aaUnit {
                                let t = AngleMath.smoothstep((aaUnit * 0.45 - dEdge) / aaUnit)
                                col = Self.lerpRGBA(col, palette.nose, t: t)
                                if t > 0.4 { protectedFeature = true }
                            }
                        }
                    }

                    // 7. Crisp "w" Mouth OR Open Pink MEOW! Mouth with little tongue
                    if mouthFacing && fwd > 5.0 && abs(lat) < 2.9 && upVal > -5.5 && upVal < -1.8 {
                        if sk.expression == .meow {
                            let mx = lat / 1.55
                            let my = (upVal + 3.65) / 1.65
                            let mDist = sqrt(mx * mx + my * my)
                            if mDist < 1.38 {
                                let fillT = AngleMath.smoothstep((1.02 - mDist) / 0.16)
                                if fillT > 0.01 {
                                    var interior = meowMouthPink
                                    // Little pink tongue tip at bottom of open mouth
                                    let tx = lat / 0.96
                                    let ty = (upVal + 4.35) / 0.72
                                    let tDist = sqrt(tx * tx + ty * ty)
                                    if tDist < 1.05 {
                                        let tongueT = AngleMath.smoothstep((1.0 - tDist) / 0.22)
                                        interior = Self.lerpRGBA(interior, meowTonguePink, t: tongueT)
                                    }
                                    col = Self.lerpRGBA(col, interior, t: fillT)
                                    protectedFeature = true
                                }
                                let rimDist = abs(mDist - 1.0)
                                if rimDist < 0.28 {
                                    let rimT = AngleMath.smoothstep((0.28 - rimDist) / 0.14)
                                    col = Self.lerpRGBA(col, palette.facialStroke, t: rimT)
                                    protectedFeature = true
                                }
                            }
                        } else {
                            // Classic "w" double-U curve centered at (lat = 0, up = -3.3)
                            let halfSpan = 2.20
                            if abs(lat) <= halfSpan + 0.65 {
                                let uCenter = lat >= 0.0 ? 1.10 : -1.10
                                let uNorm = AngleMath.clamp((lat - uCenter) / 1.10, min: -1.0, max: 1.0)
                                let yCurve = -3.30 - 0.72 * (1.0 - uNorm * uNorm)
                                let slope = -0.72 * (-2.0 * uNorm / 1.10)
                                let perpDist = abs(upVal - yCurve) / sqrt(1.0 + slope * slope)
                                let clampedLat = AngleMath.clamp(lat, min: -halfSpan, max: halfSpan)
                                let endDist = abs(lat - clampedLat)
                                let dist = hypot(perpDist, endDist)
                                let halfThick = 0.44
                                if dist < halfThick + aaUnit * 0.6 {
                                    let t = AngleMath.smoothstep((halfThick + aaUnit * 0.4 - dist) / aaUnit)
                                    col = Self.lerpRGBA(col, palette.facialStroke, t: t)
                                    if t > 0.4 { protectedFeature = true }
                                }
                            }
                        }
                    }

                    if protectedFeature {
                        flags[idx] |= Self.protectedFeatureBit
                    }
                }

                pixels[idx] = Self.packBGRA(col)
            }
        }
    }

    private func shadeEyeOnHead(
        rel: Vec3,
        eye: CatEyeSurfacePose,
        palette: CatColorPalette,
        expression: CatFacialExpression,
        eyeOpenness: Double,
        gazeOffset: CGPoint,
        aaUnit: Double,
        sparkleCol: CatRGBA,
        amberRingCol: CatRGBA,
        baseColor: CatRGBA
    ) -> (color: CatRGBA, isProtected: Bool)? {
        let eu = rel.dot(eye.tangentU)
        let ev = rel.dot(eye.tangentV)
        if abs(eu) > 3.5 || abs(ev) > 3.7 { return nil }

        let rx = 2.60
        let ry = 2.85

        switch expression {
        case .happy:
            // Upward smile arc ^ ^
            let halfW = rx * 0.96
            let uClamped = AngleMath.clamp(eu, min: -halfW, max: halfW)
            let uNorm = uClamped / halfW
            let yArc = ry * (0.44 - 0.72 * uNorm * uNorm)
            let slope = ry * (-1.44 * uNorm / halfW)
            let dPerp = abs(ev - yArc) / sqrt(1.0 + slope * slope)
            let dist = hypot(dPerp, abs(eu - uClamped))
            let halfThick = 0.60
            if dist >= halfThick + aaUnit { return nil }
            let t = AngleMath.smoothstep((halfThick + aaUnit * 0.4 - dist) / aaUnit)
            return (Self.lerpRGBA(baseColor, palette.facialStroke, t: t), t > 0.4)

        case .blink, .sleepy:
            // Downward sleeping arc u u
            let halfW = rx * 0.92
            let uClamped = AngleMath.clamp(eu, min: -halfW, max: halfW)
            let uNorm = uClamped / halfW
            let yArc = ry * (-0.36 + 0.56 * uNorm * uNorm)
            let slope = ry * (1.12 * uNorm / halfW)
            let dPerp = abs(ev - yArc) / sqrt(1.0 + slope * slope)
            let dist = hypot(dPerp, abs(eu - uClamped))
            let halfThick = 0.56
            if dist >= halfThick + aaUnit { return nil }
            let t = AngleMath.smoothstep((halfThick + aaUnit * 0.4 - dist) / aaUnit)
            return (Self.lerpRGBA(baseColor, palette.facialStroke, t: t), t > 0.4)

        case .dizzy:
            // Archimedean spiral @ @
            let r = hypot(eu, ev)
            let maxR = min(rx, ry) * 0.94
            if r > maxR + 0.7 { return nil }
            var theta = atan2(ev, eu)
            if theta < 0 { theta += .pi * 2.0 }
            let turns = 2.0
            let k = maxR / (turns * .pi * 2.0)
            var minDist = Double.greatestFiniteMagnitude
            for turn in 0..<3 {
                let targetR = k * (theta + Double(turn) * .pi * 2.0)
                if targetR <= maxR + 0.35 {
                    minDist = min(minDist, abs(r - targetR))
                }
            }
            let halfThick = 0.44
            if minDist >= halfThick + aaUnit { return nil }
            let t = AngleMath.smoothstep((halfThick + aaUnit * 0.4 - minDist) / aaUnit)
            return (Self.lerpRGBA(baseColor, palette.facialStroke, t: t), t > 0.4)

        case .normal, .meow:
            let openRy = ry * max(0.24, eyeOpenness)
            let shiftX = Double(gazeOffset.x) * 0.52
            let shiftY = Double(gazeOffset.y) * 0.40
            let cx = shiftX * 0.35
            let cy = shiftY * 0.35

            let nx = (eu - cx) / rx
            let ny = (ev - cy) / openRy
            let ellDist = sqrt(nx * nx + ny * ny)
            let pixelEdgeMargin = aaUnit / min(rx, openRy)

            var result = baseColor
            var hit = false

            if ellDist < 1.0 + pixelEdgeMargin {
                let eyeAlpha = AngleMath.smoothstep((1.0 + pixelEdgeMargin * 0.5 - ellDist) / pixelEdgeMargin)
                if eyeAlpha > 0.01 {
                    hit = true
                    switch palette.eyeStyle {
                    case .cleanAmberOrb:
                        if let iris = palette.eyeIris {
                            var orbCol = iris
                            // Subtle warm inner iris ring
                            let ringDist = abs(ellDist - 0.62)
                            if ringDist < 0.14 {
                                let ringT = AngleMath.smoothstep((0.14 - ringDist) / 0.06) * 0.45
                                orbCol = Self.lerpRGBA(orbCol, amberRingCol, t: ringT)
                            }
                            // Crisp upper-left sparkle highlight
                            if eyeOpenness > 0.45 {
                                let spX = cx - rx * 0.34 + shiftX * 0.20
                                let spY = cy + openRy * 0.34 + shiftY * 0.20
                                let spDist = hypot(eu - spX, ev - spY)
                                let spR = 0.76
                                if spDist < spR + aaUnit * 0.5 {
                                    let spT = AngleMath.smoothstep((spR + aaUnit * 0.3 - spDist) / aaUnit)
                                    orbCol = Self.lerpRGBA(orbCol, sparkleCol, t: spT)
                                }
                            }
                            result = Self.lerpRGBA(result, orbCol, t: eyeAlpha)
                        }

                    case .pupilWithEyelid:
                        var eyeCol = palette.outline
                        if let iris = palette.eyeIris {
                            eyeCol = iris
                            let pxNorm = (eu - (cx + shiftX * 0.18)) / (rx * 0.62)
                            let pyNorm = (ev - (cy + shiftY * 0.18)) / (openRy * 0.74)
                            let pDist = sqrt(pxNorm * pxNorm + pyNorm * pyNorm)
                            if pDist < 1.15 {
                                let pT = AngleMath.smoothstep((1.05 - pDist) / 0.18)
                                eyeCol = Self.lerpRGBA(eyeCol, palette.outline, t: pT)
                            }
                        }
                        if eyeOpenness > 0.45 {
                            let spX = cx - rx * 0.30 + shiftX * 0.24
                            let spY = cy + openRy * 0.32 + shiftY * 0.24
                            let spDist = hypot(eu - spX, ev - spY)
                            let spR = 0.82
                            if spDist < spR + aaUnit * 0.5 {
                                let spT = AngleMath.smoothstep((spR + aaUnit * 0.3 - spDist) / aaUnit)
                                eyeCol = Self.lerpRGBA(eyeCol, sparkleCol, t: spT)
                            }
                        }
                        result = Self.lerpRGBA(result, eyeCol, t: eyeAlpha)
                    }
                }
            }

            // Crisp upper eyelid arc for light coats
            if palette.eyeStyle == .pupilWithEyelid {
                let halfW = rx * 1.06
                if abs(eu - cx) <= halfW + aaUnit {
                    let uClamped = AngleMath.clamp(eu - cx, min: -halfW, max: halfW)
                    let uNorm = uClamped / halfW
                    let yLid = cy + openRy * (0.24 + 0.90 * (1.0 - uNorm * uNorm))
                    let dPerp = abs(ev - yLid)
                    let dist = hypot(dPerp, abs((eu - cx) - uClamped))
                    let halfThick = 0.46
                    if dist < halfThick + aaUnit * 0.5 {
                        let lidT = AngleMath.smoothstep((halfThick + aaUnit * 0.3 - dist) / aaUnit)
                        result = Self.lerpRGBA(result, palette.outline, t: lidT)
                        if lidT > 0.3 { hit = true }
                    }
                }
            }

            return hit ? (result, true) : nil
        }
    }

    // MARK: - Crease Depth-Difference 3D Contour Pass

    /// Draws crisp restrained depth-step separation lines where a foreground part (`head`, `foot`, `leg`, `tail`, `body`)
    /// overlaps a deeper background part, while keeping ears fused smoothly to head and continuous spines/tails seamless.
    public func applyCreasePass(
        palette: CatColorPalette,
        paletteID: CatPaletteID,
        depthThreshold: Float = 1.35
    ) {
        guard dirtyMaxX >= dirtyMinX, dirtyMaxY >= dirtyMinY else { return }
        let w = config.pixelWidth
        let h = config.pixelHeight
        let minX = max(0, dirtyMinX)
        let maxX = min(w - 1, dirtyMaxX)
        let minY = max(0, dirtyMinY)
        let maxY = min(h - 1, dirtyMaxY)

        let creaseBGRA = Self.packBGRA(Self.creaseColor(for: paletteID, palette: palette))
        let midCreaseBGRA = Self.packBGRA(Self.lerpRGBA(palette.baseCoat, Self.creaseColor(for: paletteID, palette: palette), t: 0.62))

        // Evaluate read-only from `parts` & `depth`, then write into `pixels` only on foreground silhouette edges.
        // We check 1px neighbors (full crease) and 2px neighbors (soft ~1pt AA taper in 2x oversampling).
        for py in minY...maxY {
            let rowBase = py * w
            for px in minX...maxX {
                let idx = rowBase + px
                let rawA = parts[idx]
                if rawA == 0 { continue }
                // Protected facial pixels (eyes, nose, mouth) are never overwritten by crease lines
                if (flags[idx] & Self.protectedFeatureBit) != 0 { continue }

                guard let partA = CatPartID(rawValue: rawA), !partA.isEar else { continue }
                let depthA = depth[idx]

                var hitDist1 = false
                var hitDist2 = false

                // 4-directional neighbor checks at step 1px and 2px
                let offsets: [(dx: Int, dy: Int, isStep1: Bool)] = [
                    (-1, 0, true), (1, 0, true), (0, -1, true), (0, 1, true),
                    (-2, 0, false), (2, 0, false), (0, -2, false), (0, 2, false)
                ]

                for off in offsets {
                    let nx = px + off.dx
                    let ny = py + off.dy
                    if nx < 0 || nx >= w || ny < 0 || ny >= h { continue }
                    let nIdx = ny * w + nx
                    let rawB = parts[nIdx]
                    if rawB == 0 || rawB == rawA { continue }
                    guard let partB = CatPartID(rawValue: rawB), !partB.isEar else { continue }

                    // Avoid ankle ring between a leg and its own foot, and let shoulders emerge smoothly from chest/rump
                    let thresh: Float
                    if partA.isSameLimbFootPair(as: partB) {
                        thresh = max(depthThreshold, 2.6)
                    } else if partA.isLeg && partB == .body {
                        thresh = max(depthThreshold, 3.2)
                    } else {
                        thresh = depthThreshold
                    }
                    if depthA > depth[nIdx] + thresh {
                        if off.isStep1 {
                            hitDist1 = true
                            break
                        } else {
                            hitDist2 = true
                        }
                    }
                }

                if hitDist1 {
                    pixels[idx] = creaseBGRA
                } else if hitDist2 {
                    pixels[idx] = Self.blendOverBGRA(existing: pixels[idx], tint: midCreaseBGRA, alpha: 0.55)
                }
            }
        }
    }

    public static func creaseColor(for paletteID: CatPaletteID, palette: CatColorPalette) -> CatRGBA {
        switch paletteID {
        case .obsidian:
            // Restrained neutral charcoal gray (#3A3A3F, within #38383B–#3F3F44)
            return CatRGBA(r: 58.0 / 255.0, g: 58.0 / 255.0, b: 63.0 / 255.0, a: 1.0)
        case .apricotCream:
            // Clean deep orange-amber (#A94E12)
            return CatRGBA(r: 169.0 / 255.0, g: 78.0 / 255.0, b: 18.0 / 255.0, a: 1.0)
        case .calicoRagdoll:
            // Soft warm cocoa (#704D3B)
            return CatRGBA(r: 112.0 / 255.0, g: 77.0 / 255.0, b: 59.0 / 255.0, a: 1.0)
        case .smokyBlue:
            // Low-contrast deep slate-blue (#3E4A5E)
            return CatRGBA(r: 62.0 / 255.0, g: 74.0 / 255.0, b: 94.0 / 255.0, a: 1.0)
        }
    }

    // MARK: - Single-Pass Exact O(W*H) Euclidean Distance Transform Sticker Border

    /// Expands a unified warm-white (`#F6F6F3`) die-cut sticker outline strictly into empty (`parts == 0`)
    /// exterior pixels using an exact 2-pass O(W×H) Euclidean Distance Transform with 1px smoothstep AA.
    public func applyStickerOutlinePass(
        borderWidthPt: Double,
        borderColorBGRA: UInt32
    ) {
        guard dirtyMaxX >= dirtyMinX, dirtyMaxY >= dirtyMinY else { return }
        let borderPx = AngleMath.clamp(borderWidthPt, min: 0.5, max: 12.0) * config.oversample
        let maxRadiusPx = Int(ceil(borderPx + 1.0))
        let w = config.pixelWidth
        let h = config.pixelHeight

        let minX = max(0, dirtyMinX - maxRadiusPx)
        let maxX = min(w - 1, dirtyMaxX + maxRadiusPx)
        let minY = max(0, dirtyMinY - maxRadiusPx)
        let maxY = min(h - 1, dirtyMaxY + maxRadiusPx)
        guard minX <= maxX, minY <= maxY else { return }

        let aaHalf = 0.60
        let outerR = borderPx + aaHalf
        let innerR = max(0.0, borderPx - aaHalf)
        let outerRSq = Float(outerR * outerR)
        let infDist: Int32 = Int32(w + h + 16)
        let infSq: Float = 1e12

        let bR = Double((borderColorBGRA >> 16) & 0xFF)
        let bG = Double((borderColorBGRA >> 8) & 0xFF)
        let bB = Double(borderColorBGRA & 0xFF)

        parts.withUnsafeBufferPointer { partsBuf in
            pixels.withUnsafeMutableBufferPointer { pxBuf in
                edtColDist.withUnsafeMutableBufferPointer { colBuf in
                    edtGridSq.withUnsafeMutableBufferPointer { gridBuf in
                        edtV.withUnsafeMutableBufferPointer { vBuf in
                            edtZ.withUnsafeMutableBufferPointer { zBuf in
                                guard let pPtr = partsBuf.baseAddress,
                                      let cPtr = pxBuf.baseAddress,
                                      let colPtr = colBuf.baseAddress,
                                      let gPtr = gridBuf.baseAddress,
                                      let vPtr = vBuf.baseAddress,
                                      let zPtr = zBuf.baseAddress
                                else { return }

                                // Pass 1: Exact 1D vertical distance per column inside expanded ROI
                                for x in minX...maxX {
                                    var dist = infDist
                                    for y in minY...maxY {
                                        let idx = y * w + x
                                        dist = (pPtr[idx] != 0) ? 0 : (dist + 1)
                                        colPtr[idx] = dist
                                    }
                                    dist = infDist
                                    for y in stride(from: maxY, through: minY, by: -1) {
                                        let idx = y * w + x
                                        if pPtr[idx] != 0 {
                                            dist = 0
                                        } else {
                                            dist = min(colPtr[idx], dist + 1)
                                        }
                                        colPtr[idx] = dist
                                        let df = Float(dist)
                                        gPtr[idx] = df * df
                                    }
                                }

                                // Pass 2: Exact 1D horizontal lower-envelope parabolic EDT per row
                                for y in minY...maxY {
                                    let rowBase = y * w
                                    var k = -1

                                    for q in minX...maxX {
                                        let gq = gPtr[rowBase + q]
                                        // Any column with vertical squared distance > outerRSq cannot contribute within outerR
                                        if gq > outerRSq { continue }
                                        let qf = Float(q)
                                        let qTerm = gq + qf * qf

                                        if k < 0 {
                                            k = 0
                                            vPtr[0] = q
                                            zPtr[0] = -infSq
                                            zPtr[1] = infSq
                                            continue
                                        }

                                        while k >= 0 {
                                            let vk = vPtr[k]
                                            let vkf = Float(vk)
                                            let s = (qTerm - (gPtr[rowBase + vk] + vkf * vkf)) / (2.0 * (qf - vkf))
                                            if s > zPtr[k] {
                                                k += 1
                                                vPtr[k] = q
                                                zPtr[k] = s
                                                zPtr[k + 1] = infSq
                                                break
                                            }
                                            k -= 1
                                            if k < 0 {
                                                k = 0
                                                vPtr[0] = q
                                                zPtr[0] = -infSq
                                                zPtr[1] = infSq
                                                break
                                            }
                                        }
                                    }

                                    if k < 0 { continue }

                                    var sweepK = 0
                                    for x in minX...maxX {
                                        let xf = Float(x)
                                        while zPtr[sweepK + 1] < xf {
                                            sweepK += 1
                                        }
                                        let idx = rowBase + x
                                        // Strictly fill ONLY exterior pixels (parts[idx] == 0)
                                        if pPtr[idx] != 0 { continue }

                                        let vx = vPtr[sweepK]
                                        let dx = xf - Float(vx)
                                        let sqDist = dx * dx + gPtr[rowBase + vx]
                                        if sqDist <= outerRSq {
                                            let dist = Double(sqrtf(sqDist))
                                            if dist <= innerR {
                                                cPtr[idx] = borderColorBGRA
                                            } else {
                                                let t = AngleMath.smoothstep((outerR - dist) / (outerR - innerR))
                                                if t > 0.005 {
                                                    let aByte = UInt32(min(255, max(0, Int((t * 255.0).rounded()))))
                                                    let rByte = UInt32(min(255, max(0, Int((bR * t).rounded()))))
                                                    let gByte = UInt32(min(255, max(0, Int((bG * t).rounded()))))
                                                    let bByte = UInt32(min(255, max(0, Int((bB * t).rounded()))))
                                                    cPtr[idx] = (aByte << 24) | (rByte << 16) | (gByte << 8) | bByte
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Math & Color Utilities

    @inline(__always)
    private static func quadBezier(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, t: Double) -> Vec3 {
        let u = 1.0 - t
        return p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)
    }

    @inline(__always)
    public static func lerpRGBA(_ a: CatRGBA, _ b: CatRGBA, t: Double) -> CatRGBA {
        let u = AngleMath.clamp(t, min: 0.0, max: 1.0)
        return CatRGBA(
            r: a.r + (b.r - a.r) * u,
            g: a.g + (b.g - a.g) * u,
            b: a.b + (b.b - a.b) * u,
            a: a.a + (b.a - a.a) * u
        )
    }

    @inline(__always)
    public static func packBGRA(_ c: CatRGBA) -> UInt32 {
        let a = AngleMath.clamp(c.a, min: 0.0, max: 1.0)
        let aByte = UInt32(min(255, max(0, Int((a * 255.0).rounded()))))
        let rByte = UInt32(min(255, max(0, Int((AngleMath.clamp(c.r, min: 0.0, max: 1.0) * a * 255.0).rounded()))))
        let gByte = UInt32(min(255, max(0, Int((AngleMath.clamp(c.g, min: 0.0, max: 1.0) * a * 255.0).rounded()))))
        let bByte = UInt32(min(255, max(0, Int((AngleMath.clamp(c.b, min: 0.0, max: 1.0) * a * 255.0).rounded()))))
        return (aByte << 24) | (rByte << 16) | (gByte << 8) | bByte
    }

    @inline(__always)
    private static func blendOverBGRA(existing: UInt32, tint: UInt32, alpha: Double) -> UInt32 {
        let u = AngleMath.clamp(alpha, min: 0.0, max: 1.0)
        let inv = 1.0 - u
        let ea = Double((existing >> 24) & 0xFF)
        let er = Double((existing >> 16) & 0xFF)
        let eg = Double((existing >> 8) & 0xFF)
        let eb = Double(existing & 0xFF)

        let tr = Double((tint >> 16) & 0xFF)
        let tg = Double((tint >> 8) & 0xFF)
        let tb = Double(tint & 0xFF)

        let outA = UInt32(min(255, max(0, Int(ea.rounded()))))
        let outR = UInt32(min(255, max(0, Int((er * inv + tr * u).rounded()))))
        let outG = UInt32(min(255, max(0, Int((eg * inv + tg * u).rounded()))))
        let outB = UInt32(min(255, max(0, Int((eb * inv + tb * u).rounded()))))
        return (outA << 24) | (outR << 16) | (outG << 8) | outB
    }
}
