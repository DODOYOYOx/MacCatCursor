import Accelerate
import CoreGraphics
import Foundation

/// Configuration for the offscreen `Accelerate.vImage` metaball soft-union and dual-threshold AA reconstruction pipeline.
public struct MetaballConfiguration: Sendable, Equatable {
    /// Soft-union blur radius in points (`3.2–4.2pt` recommended for smooth concave fillets without closing air gaps).
    public var bodyBlurRadiusPt: Double
    /// Midpoint alpha (`0...255`) for reconstructing the crisp anti-aliased `bodyMask`.
    public var bodyThresholdCenter: UInt8
    /// Half-width of the smoothstep anti-aliasing band around `bodyThresholdCenter`.
    public var bodyAABandHalfWidth: UInt8

    /// Target die-cut sticker border width in points (`2.50pt / 2.90pt / 3.30pt`).
    public var stickerBorderWidthPt: Double
    /// Low alpha threshold (`0...255`) for reconstructing the expanded `stickerMask`.
    public var stickerThresholdCenter: UInt8
    /// Half-width of the smoothstep anti-aliasing band around `stickerThresholdCenter`.
    public var stickerAABandHalfWidth: UInt8

    public init(
        bodyBlurRadiusPt: Double = 3.5,
        bodyThresholdCenter: UInt8 = 126,
        bodyAABandHalfWidth: UInt8 = 14,
        stickerBorderWidthPt: Double = 2.90,
        stickerThresholdCenter: UInt8 = 24,
        stickerAABandHalfWidth: UInt8 = 8
    ) {
        self.bodyBlurRadiusPt = AngleMath.clamp(bodyBlurRadiusPt, min: 1.5, max: 6.0)
        self.bodyThresholdCenter = bodyThresholdCenter
        self.bodyAABandHalfWidth = max(2, bodyAABandHalfWidth)
        self.stickerBorderWidthPt = AngleMath.clamp(stickerBorderWidthPt, min: 1.0, max: 8.0)
        self.stickerThresholdCenter = stickerThresholdCenter
        self.stickerAABandHalfWidth = max(2, stickerAABandHalfWidth)
    }
}

/// Precomputed 256-entry lookup tables and odd convolution kernel sizing helpers.
public enum MetaballKernels {
    /// Builds a 256-byte monotonic smoothstep LUT mapping `[center - halfBand, center + halfBand]` -> `[0, 255]`.
    public static func makeSmoothstepLUT(center: UInt8, halfBand: UInt8) -> [UInt8] {
        let c = Int(center)
        let h = max(1, Int(halfBand))
        let low = max(0, c - h)
        let high = min(255, c + h)
        let span = max(1, high - low)

        var lut = [UInt8](repeating: 0, count: 256)
        for i in 0..<256 {
            if i <= low {
                lut[i] = 0
            } else if i >= high {
                lut[i] = 255
            } else {
                let t = Double(i - low) / Double(span)
                let s = t * t * (3.0 - 2.0 * t)
                lut[i] = UInt8(min(255, max(0, Int((s * 255.0).rounded()))))
            }
        }
        return lut
    }

    /// Splits a point-space blur radius into two odd `vImageBoxConvolve_Planar8` kernel widths
    /// whose combined triangular (Tent) support radius matches `radiusPt * backingScale`
    /// (e.g. `3.5pt` at 2x Retina yields `7px` and `9px` odd kernels -> `3+4 = 7px = 3.5pt`).
    public static func boxKernelPair(radiusPt: Double, backingScale: Double) -> (UInt32, UInt32) {
        let scale = backingScale.isFinite && backingScale > 0.25 ? backingScale : 1.0
        let totalRadiusPx = max(2, Int((AngleMath.clamp(radiusPt, min: 1.0, max: 8.0) * scale).rounded()))
        let h1 = max(1, totalRadiusPx / 2)
        let h2 = max(1, totalRadiusPx - h1)
        return (UInt32(2 * h1 + 1), UInt32(2 * h2 + 1))
    }

    /// Computes three odd `vImageBoxConvolve_Planar8` kernel widths whose 3-pass quasi-Gaussian
    /// (`sigma = sqrt(sum((k^2 - 1)/12))`) places the `alpha ≈ 24/255` contour at `borderWidthPt * backingScale`.
    public static func stickerGaussianKernelTriplet(
        borderWidthPt: Double,
        backingScale: Double,
        thresholdCenter: UInt8 = 24
    ) -> (UInt32, UInt32, UInt32) {
        let scale = backingScale.isFinite && backingScale > 0.25 ? backingScale : 1.0
        let borderPx = AngleMath.clamp(borderWidthPt, min: 0.5, max: 12.0) * scale
        // Inverse complementary error calibration for 0.5 * erfc(z) = thresholdCenter / 255
        let frac = Double(max(4, min(120, Int(thresholdCenter)))) / 255.0
        let z = sqrt(max(0.15, -log(2.0 * frac))) * 0.985
        let targetSigma = max(1.0, borderPx / max(0.5, sqrt(2.0) * z))
        let targetVar = targetSigma * targetSigma
        let perPassVar = targetVar / 3.0

        func nearestOddKernel(variance: Double) -> Int {
            let raw = sqrt(max(1.0, 12.0 * variance + 1.0))
            let odd = max(3, Int(raw.rounded()))
            return (odd % 2 == 0) ? odd + 1 : odd
        }

        let kBase = nearestOddKernel(variance: perPassVar)
        let candidates = [max(3, kBase - 2), kBase, kBase + 2]
        var best = (kBase, kBase, kBase)
        var bestErr = Double.greatestFiniteMagnitude

        for a in candidates {
            for b in candidates where b >= a {
                for c in candidates where c >= b {
                    let v = Double((a * a - 1) + (b * b - 1) + (c * c - 1)) / 12.0
                    let err = abs(v - targetVar)
                    if err < bestErr {
                        bestErr = err
                        best = (a, b, c)
                    }
                }
            }
        }
        return (UInt32(best.0), UInt32(best.1), UInt32(best.2))
    }
}

/// Output masks and point-space ROI rect produced by `MetaballSilhouetteFilter`.
public struct MetaballMaskResult {
    public let roiRect: CGRect
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let bodyMask: CGImage
    public let stickerMask: CGImage
    public let rimMask: CGImage?
}

/// Reusable, pre-allocated offscreen `Accelerate.vImage` metaball smoothing & dual-threshold AA reconstruction engine.
/// Buffers grow only when ROI dimensions or backing scale increase; steady-state frames incur zero buffer allocations.
public final class MetaballSilhouetteFilter {
    private static let grayColorSpace = CGColorSpaceCreateDeviceGray()
    private static let maskDecode: [CGFloat] = [1.0, 0.0]

    private var capacityBytes: Int = 0
    private var rawAlphaPtr: UnsafeMutablePointer<UInt8>?
    private var blurScratchPtr: UnsafeMutablePointer<UInt8>?
    private var smoothedAlphaPtr: UnsafeMutablePointer<UInt8>?
    private var bodyMaskPtr: UnsafeMutablePointer<UInt8>?
    private var stickerMaskPtr: UnsafeMutablePointer<UInt8>?
    private var rimMaskPtr: UnsafeMutablePointer<UInt8>?

    private var tempBuffer: UnsafeMutableRawPointer?
    private var tempBufferCapacity: Int = 0

    // Cached LUTs (256 bytes each, rebuilt only when configuration thresholds change)
    private var cachedConfig: MetaballConfiguration?
    private var bodyLUT: [UInt8] = []
    private var stickerLUT: [UInt8] = []
    private var rimLUT: [UInt8] = []

    // Exposed for allocation regression tests
    public private(set) var bufferReallocationCount: Int = 0

    public init() {
        updateLUTsIfNeeded(MetaballConfiguration())
    }

    deinit {
        rawAlphaPtr?.deallocate()
        blurScratchPtr?.deallocate()
        smoothedAlphaPtr?.deallocate()
        bodyMaskPtr?.deallocate()
        stickerMaskPtr?.deallocate()
        rimMaskPtr?.deallocate()
        tempBuffer?.deallocate()
    }

    /// Rasterizes the cat silhouette inside `roiRect` (points) using `rasterizeSilhouette`,
    /// runs `vImage` soft-union smoothing and dual-threshold AA LUT reconstruction,
    /// and returns crisp Retina-resolution `bodyMask`, `stickerMask`, and optional `rimMask` `CGImage`s.
    public func process(
        roiRect: CGRect,
        backingScale: CGFloat,
        configuration: MetaballConfiguration,
        includeRimMask: Bool = false,
        rasterizeSilhouette: (CGContext) -> Void
    ) -> MetaballMaskResult? {
        guard roiRect.width.isFinite, roiRect.height.isFinite,
              roiRect.origin.x.isFinite, roiRect.origin.y.isFinite,
              roiRect.width > 1.0, roiRect.height > 1.0
        else {
            return nil
        }

        let scale = backingScale.isFinite && backingScale >= 0.5 ? Double(backingScale) : 1.0
        // Snap ROI to integer pixels on the active backing scale for pixel-locked sharpness
        let minPxX = floor(Double(roiRect.minX) * scale)
        let minPxY = floor(Double(roiRect.minY) * scale)
        let maxPxX = ceil(Double(roiRect.maxX) * scale)
        let maxPxY = ceil(Double(roiRect.maxY) * scale)

        let pixelWidth = max(4, min(2048, Int(maxPxX - minPxX)))
        let pixelHeight = max(4, min(2048, Int(maxPxY - minPxY)))
        let alignedRoi = CGRect(
            x: minPxX / scale,
            y: minPxY / scale,
            width: Double(pixelWidth) / scale,
            height: Double(pixelHeight) / scale
        )

        let rowBytes = (pixelWidth + 63) & ~63
        let neededBytes = rowBytes * pixelHeight
        ensureBufferCapacity(bytes: neededBytes)
        updateLUTsIfNeeded(configuration)

        guard let rawPtr = rawAlphaPtr,
              let scratchPtr = blurScratchPtr,
              let smoothPtr = smoothedAlphaPtr,
              let bodyPtr = bodyMaskPtr,
              let stickerPtr = stickerMaskPtr,
              let rimPtr = rimMaskPtr
        else {
            return nil
        }

        // Step A: Clear tight ROI rawAlpha buffer and rasterize solid cat silhouette (255 = inside)
        memset(rawPtr, 0, neededBytes)
        guard let bitmapCtx = CGContext(
            data: rawPtr,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: rowBytes,
            space: Self.grayColorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }

        bitmapCtx.saveGState()
        bitmapCtx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        bitmapCtx.translateBy(x: -alignedRoi.minX, y: -alignedRoi.minY)
        bitmapCtx.setAllowsAntialiasing(true)
        bitmapCtx.setShouldAntialias(true)
        let solidWhite = CGColor(gray: 1.0, alpha: 1.0)
        bitmapCtx.setFillColor(solidWhite)
        bitmapCtx.setStrokeColor(solidWhite)
        rasterizeSilhouette(bitmapCtx)
        bitmapCtx.restoreGState()

        // Step B: Soft Union metaball smoothing via 2-pass small odd vImageBoxConvolve_Planar8 (Tent kernel)
        var rawBuf = vImage_Buffer(data: rawPtr, height: vImagePixelCount(pixelHeight), width: vImagePixelCount(pixelWidth), rowBytes: rowBytes)
        var scratchBuf = vImage_Buffer(data: scratchPtr, height: vImagePixelCount(pixelHeight), width: vImagePixelCount(pixelWidth), rowBytes: rowBytes)
        var smoothBuf = vImage_Buffer(data: smoothPtr, height: vImagePixelCount(pixelHeight), width: vImagePixelCount(pixelWidth), rowBytes: rowBytes)
        var bodyBuf = vImage_Buffer(data: bodyPtr, height: vImagePixelCount(pixelHeight), width: vImagePixelCount(pixelWidth), rowBytes: rowBytes)
        var stickerBuf = vImage_Buffer(data: stickerPtr, height: vImagePixelCount(pixelHeight), width: vImagePixelCount(pixelWidth), rowBytes: rowBytes)
        var rimBuf = vImage_Buffer(data: rimPtr, height: vImagePixelCount(pixelHeight), width: vImagePixelCount(pixelWidth), rowBytes: rowBytes)

        let (bk1, bk2) = MetaballKernels.boxKernelPair(radiusPt: configuration.bodyBlurRadiusPt, backingScale: scale)
        let (sk1, sk2, sk3) = MetaballKernels.stickerGaussianKernelTriplet(
            borderWidthPt: configuration.stickerBorderWidthPt,
            backingScale: scale,
            thresholdCenter: configuration.stickerThresholdCenter
        )
        let maxKernel = max(bk1, max(bk2, max(sk1, max(sk2, sk3))))
        ensureTempBufferCapacity(src: &rawBuf, dest: &smoothBuf, maxKernel: maxKernel)

        let convolveFlags = vImage_Flags(kvImageBackgroundColorFill)
        vImageBoxConvolve_Planar8(&rawBuf, &scratchBuf, tempBuffer, 0, 0, bk1, bk1, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&scratchBuf, &smoothBuf, tempBuffer, 0, 0, bk2, bk2, 0, convolveFlags)

        // Step C1: Reconstruct razor-sharp anti-aliased bodyMask via precomputed smoothstep LUT
        bodyLUT.withUnsafeBufferPointer { lut in
            guard let base = lut.baseAddress else { return }
            _ = vImageTableLookUp_Planar8(&smoothBuf, &bodyBuf, base, vImage_Flags(kvImageNoFlags))
        }

        // Optional crisp ~0.4pt rim mask for light coats (reuses smoothedAlpha without extra blur pass)
        var rimImage: CGImage?
        if includeRimMask {
            rimLUT.withUnsafeBufferPointer { lut in
                guard let base = lut.baseAddress else { return }
                _ = vImageTableLookUp_Planar8(&smoothBuf, &rimBuf, base, vImage_Flags(kvImageNoFlags))
            }
            rimImage = makeMaskCGImage(pointer: rimPtr, width: pixelWidth, height: pixelHeight, rowBytes: rowBytes, byteCount: neededBytes)
        }

        // Step C2: Expand smooth metaball bodyMask via 3-pass quasi-Gaussian box convolve -> low-threshold AA stickerMask
        vImageBoxConvolve_Planar8(&bodyBuf, &scratchBuf, tempBuffer, 0, 0, sk1, sk1, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&scratchBuf, &smoothBuf, tempBuffer, 0, 0, sk2, sk2, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&smoothBuf, &scratchBuf, tempBuffer, 0, 0, sk3, sk3, 0, convolveFlags)

        stickerLUT.withUnsafeBufferPointer { lut in
            guard let base = lut.baseAddress else { return }
            _ = vImageTableLookUp_Planar8(&scratchBuf, &stickerBuf, base, vImage_Flags(kvImageNoFlags))
        }

        guard let bodyImage = makeMaskCGImage(pointer: bodyPtr, width: pixelWidth, height: pixelHeight, rowBytes: rowBytes, byteCount: neededBytes),
              let stickerImage = makeMaskCGImage(pointer: stickerPtr, width: pixelWidth, height: pixelHeight, rowBytes: rowBytes, byteCount: neededBytes)
        else {
            return nil
        }

        return MetaballMaskResult(
            roiRect: alignedRoi,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            bodyMask: bodyImage,
            stickerMask: stickerImage,
            rimMask: rimImage
        )
    }

    /// Direct low-level planar processing helper for deterministic unit tests (no CoreGraphics rasterization required).
    public func processRawPlanar(
        rawAlpha: [UInt8],
        width: Int,
        height: Int,
        backingScale: Double,
        configuration: MetaballConfiguration
    ) -> (smoothedAlpha: [UInt8], bodyMask: [UInt8], stickerMask: [UInt8])? {
        guard width > 0, height > 0, rawAlpha.count == width * height else { return nil }
        let rowBytes = width
        let neededBytes = rowBytes * height
        ensureBufferCapacity(bytes: neededBytes)
        updateLUTsIfNeeded(configuration)

        guard let rawPtr = rawAlphaPtr,
              let scratchPtr = blurScratchPtr,
              let smoothPtr = smoothedAlphaPtr,
              let bodyPtr = bodyMaskPtr,
              let stickerPtr = stickerMaskPtr
        else {
            return nil
        }

        rawAlpha.withUnsafeBytes { srcBytes in
            if let base = srcBytes.baseAddress {
                memcpy(rawPtr, base, neededBytes)
            }
        }

        var rawBuf = vImage_Buffer(data: rawPtr, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
        var scratchBuf = vImage_Buffer(data: scratchPtr, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
        var smoothBuf = vImage_Buffer(data: smoothPtr, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
        var bodyBuf = vImage_Buffer(data: bodyPtr, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
        var stickerBuf = vImage_Buffer(data: stickerPtr, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)

        let (bk1, bk2) = MetaballKernels.boxKernelPair(radiusPt: configuration.bodyBlurRadiusPt, backingScale: backingScale)
        let (sk1, sk2, sk3) = MetaballKernels.stickerGaussianKernelTriplet(
            borderWidthPt: configuration.stickerBorderWidthPt,
            backingScale: backingScale,
            thresholdCenter: configuration.stickerThresholdCenter
        )
        let maxKernel = max(bk1, max(bk2, max(sk1, max(sk2, sk3))))
        ensureTempBufferCapacity(src: &rawBuf, dest: &smoothBuf, maxKernel: maxKernel)

        let convolveFlags = vImage_Flags(kvImageBackgroundColorFill)
        vImageBoxConvolve_Planar8(&rawBuf, &scratchBuf, tempBuffer, 0, 0, bk1, bk1, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&scratchBuf, &smoothBuf, tempBuffer, 0, 0, bk2, bk2, 0, convolveFlags)

        bodyLUT.withUnsafeBufferPointer { lut in
            guard let base = lut.baseAddress else { return }
            _ = vImageTableLookUp_Planar8(&smoothBuf, &bodyBuf, base, vImage_Flags(kvImageNoFlags))
        }

        vImageBoxConvolve_Planar8(&bodyBuf, &scratchBuf, tempBuffer, 0, 0, sk1, sk1, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&scratchBuf, &smoothBuf, tempBuffer, 0, 0, sk2, sk2, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&smoothBuf, &stickerBuf, tempBuffer, 0, 0, sk3, sk3, 0, convolveFlags)

        stickerLUT.withUnsafeBufferPointer { lut in
            guard let base = lut.baseAddress else { return }
            _ = vImageTableLookUp_Planar8(&stickerBuf, &stickerBuf, base, vImage_Flags(kvImageNoFlags))
        }

        // Note: re-run body smoothing into smoothPtr only for returning smoothedAlpha accurately
        vImageBoxConvolve_Planar8(&rawBuf, &scratchBuf, tempBuffer, 0, 0, bk1, bk1, 0, convolveFlags)
        vImageBoxConvolve_Planar8(&scratchBuf, &smoothBuf, tempBuffer, 0, 0, bk2, bk2, 0, convolveFlags)

        let smoothedOut = Array(UnsafeBufferPointer(start: smoothPtr, count: neededBytes))
        let bodyOut = Array(UnsafeBufferPointer(start: bodyPtr, count: neededBytes))
        let stickerOut = Array(UnsafeBufferPointer(start: stickerPtr, count: neededBytes))
        return (smoothedOut, bodyOut, stickerOut)
    }

    // MARK: - Pre-allocated Buffer & LUT Management

    private func ensureBufferCapacity(bytes: Int) {
        guard bytes > capacityBytes else { return }
        let newCapacity = max(bytes, max(64 * 1024, (bytes * 5) / 4))
        rawAlphaPtr?.deallocate()
        blurScratchPtr?.deallocate()
        smoothedAlphaPtr?.deallocate()
        bodyMaskPtr?.deallocate()
        stickerMaskPtr?.deallocate()
        rimMaskPtr?.deallocate()

        rawAlphaPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCapacity)
        blurScratchPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCapacity)
        smoothedAlphaPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCapacity)
        bodyMaskPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCapacity)
        stickerMaskPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCapacity)
        rimMaskPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCapacity)
        capacityBytes = newCapacity
        bufferReallocationCount += 1
    }

    private func ensureTempBufferCapacity(
        src: inout vImage_Buffer,
        dest: inout vImage_Buffer,
        maxKernel: UInt32
    ) {
        let needed = vImageBoxConvolve_Planar8(
            &src,
            &dest,
            nil,
            0,
            0,
            maxKernel,
            maxKernel,
            0,
            vImage_Flags(kvImageGetTempBufferSize | kvImageBackgroundColorFill)
        )
        guard needed > tempBufferCapacity else { return }
        tempBuffer?.deallocate()
        tempBuffer = UnsafeMutableRawPointer.allocate(byteCount: needed, alignment: 64)
        tempBufferCapacity = needed
    }

    private func updateLUTsIfNeeded(_ config: MetaballConfiguration) {
        guard cachedConfig != config else { return }
        cachedConfig = config
        bodyLUT = MetaballKernels.makeSmoothstepLUT(
            center: config.bodyThresholdCenter,
            halfBand: config.bodyAABandHalfWidth
        )
        stickerLUT = MetaballKernels.makeSmoothstepLUT(
            center: config.stickerThresholdCenter,
            halfBand: config.stickerAABandHalfWidth
        )
        let rimCenter = UInt8(max(24, Int(config.bodyThresholdCenter) - 18))
        rimLUT = MetaballKernels.makeSmoothstepLUT(center: rimCenter, halfBand: 10)
    }

    private func makeMaskCGImage(
        pointer: UnsafePointer<UInt8>,
        width: Int,
        height: Int,
        rowBytes: Int,
        byteCount: Int
    ) -> CGImage? {
        guard let provider = CGDataProvider(
            dataInfo: nil,
            data: pointer,
            size: byteCount,
            releaseData: { _, _, _ in }
        ) else {
            return nil
        }
        return CGImage(
            maskWidth: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: rowBytes,
            provider: provider,
            decode: Self.maskDecode,
            shouldInterpolate: true
        )
    }
}
