import CoreGraphics
import Foundation

/// Frame-level drag-yarn visual state emitted by `MotionState` inside `CatPose`.
public struct DragYarnState: Sendable, Equatable {
    public var alpha: Double
    public var isPreview: Bool
    /// Cursor offset relative to `CatPose.position` in screen coordinates (`mouseLocation - position`).
    public var targetOffsetFromCat: CGPoint
    public var dragVelocity: CGPoint
    public var time: TimeInterval

    public static let hidden = DragYarnState(
        alpha: 0.0,
        isPreview: false,
        targetOffsetFromCat: .zero,
        dragVelocity: .zero,
        time: 0.0
    )

    public init(
        alpha: Double = 0.0,
        isPreview: Bool = false,
        targetOffsetFromCat: CGPoint = .zero,
        dragVelocity: CGPoint = .zero,
        time: TimeInterval = 0.0
    ) {
        self.alpha = AngleMath.clamp(alpha, min: 0.0, max: 1.0)
        self.isPreview = isPreview
        self.targetOffsetFromCat = CGPoint(
            x: targetOffsetFromCat.x.isFinite ? targetOffsetFromCat.x : 0.0,
            y: targetOffsetFromCat.y.isFinite ? targetOffsetFromCat.y : 0.0
        )
        self.dragVelocity = CGPoint(
            x: dragVelocity.x.isFinite ? dragVelocity.x : 0.0,
            y: dragVelocity.y.isFinite ? dragVelocity.y : 0.0
        )
        self.time = time.isFinite ? time : 0.0
    }
}

/// Pure, unit-testable quadratic Bezier drag-yarn geometry computed in `320×320pt` overlay panel space.
public struct DragYarnGeometry: Sendable, Equatable {
    public var start: CGPoint
    public var control: CGPoint
    public var end: CGPoint
    public var ballRadius: Double
    public var alpha: Double
    public var safeBounds: CGRect

    public init(
        start: CGPoint,
        control: CGPoint,
        end: CGPoint,
        ballRadius: Double,
        alpha: Double,
        safeBounds: CGRect
    ) {
        self.start = start
        self.control = control
        self.end = end
        self.ballRadius = ballRadius
        self.alpha = alpha
        self.safeBounds = safeBounds
    }

    /// Computes quadratic Bezier drag-yarn endpoints & sag control point clamped inside `panelSize.insetBy(safeInset)`.
    public static func compute(
        skeleton: CatSkeletonPose,
        yarnState: DragYarnState,
        scale: Double,
        panelSize: CGSize = CGSize(width: 320.0, height: 320.0),
        subpixelOffset: CGPoint = .zero,
        baselineHeightRatio: Double = 0.36,
        safeInset: Double = 16.0,
        hotspotRetreat: Double = 15.0
    ) -> DragYarnGeometry? {
        guard yarnState.alpha > 0.001,
              panelSize.width > safeInset * 2.0,
              panelSize.height > safeInset * 2.0
        else {
            return nil
        }

        let safeScale = (scale.isFinite && scale > 0.1) ? scale : 1.0
        let safeOffsetX = subpixelOffset.x.isFinite ? subpixelOffset.x : 0.0
        let safeOffsetY = subpixelOffset.y.isFinite ? subpixelOffset.y : 0.0
        let safeBounds = CGRect(origin: .zero, size: panelSize).insetBy(dx: safeInset, dy: safeInset)

        let centerX = panelSize.width * 0.5 + safeOffsetX
        let baselineY = panelSize.height * baselineHeightRatio + safeOffsetY
        let catMidY = panelSize.height * 0.5 + safeOffsetY

        let projection = Projection3D(elevationRadians: Projection3D.defaultElevationRadians, scale: safeScale)
        let leftPaw = projection.project(skeleton.frontLeftLeg.paw).screen
        let rightPaw = projection.project(skeleton.frontRightLeg.paw).screen
        let rawStart = CGPoint(
            x: centerX + (leftPaw.x + rightPaw.x) * 0.5,
            y: baselineY + (leftPaw.y + rightPaw.y) * 0.5
        )
        let start = clampPoint(rawStart, to: safeBounds)

        let forwardVec = projection.projectVector(skeleton.bodyForward)
        let forwardLen = hypot(forwardVec.x, forwardVec.y)
        let forwardDir = forwardLen > 1e-4
            ? CGPoint(x: forwardVec.x / forwardLen, y: forwardVec.y / forwardLen)
            : CGPoint(x: 1.0, y: 0.0)
        let forwardPerp = CGPoint(x: -forwardDir.y, y: forwardDir.x)

        let rawEnd: CGPoint
        if yarnState.isPreview {
            let reach = 62.0 + sin(yarnState.time * 3.6) * 5.5
            let sway = sin(yarnState.time * 2.7) * 7.5 + cos(yarnState.time * 5.4) * 2.0
            rawEnd = CGPoint(
                x: start.x + forwardDir.x * reach + forwardPerp.x * sway,
                y: start.y + forwardDir.y * reach + forwardPerp.y * sway
            )
        } else {
            let dx = yarnState.targetOffsetFromCat.x.isFinite ? yarnState.targetOffsetFromCat.x : 0.0
            let dy = yarnState.targetOffsetFromCat.y.isFinite ? yarnState.targetOffsetFromCat.y : 0.0
            let rawCursor = CGPoint(x: centerX + dx, y: catMidY + dy)
            let toCursorX = rawCursor.x - start.x
            let toCursorY = rawCursor.y - start.y
            let dist = hypot(toCursorX, toCursorY)
            let dir = dist > 1e-4
                ? CGPoint(x: toCursorX / dist, y: toCursorY / dist)
                : forwardDir

            let safeRetreat = AngleMath.clamp(hotspotRetreat, min: 0.0, max: 32.0)
            if dist > safeRetreat {
                rawEnd = CGPoint(
                    x: rawCursor.x - dir.x * safeRetreat,
                    y: rawCursor.y - dir.y * safeRetreat
                )
            } else {
                rawEnd = CGPoint(
                    x: start.x + dir.x * min(dist * 0.25, 4.0),
                    y: start.y + dir.y * min(dist * 0.25, 4.0)
                )
            }
        }
        let end = clampPoint(rawEnd, to: safeBounds)

        let chordX = end.x - start.x
        let chordY = end.y - start.y
        let chordLen = hypot(chordX, chordY)
        let mid = CGPoint(x: (start.x + end.x) * 0.5, y: (start.y + end.y) * 0.5)

        let tautness = AngleMath.clamp(chordLen / 115.0, min: 0.0, max: 1.0)
        let sagScale = AngleMath.clamp(chordLen / 18.0, min: 0.25, max: 1.0)
        let droop = AngleMath.lerp(24.0, 4.0, t: AngleMath.smoothstep(tautness)) * sagScale

        let perp = chordLen > 1e-4
            ? CGPoint(x: -chordY / chordLen, y: chordX / chordLen)
            : CGPoint(x: 0.0, y: 1.0)
        let vx = yarnState.dragVelocity.x.isFinite ? yarnState.dragVelocity.x : 0.0
        let vy = yarnState.dragVelocity.y.isFinite ? yarnState.dragVelocity.y : 0.0
        let speedNorm = AngleMath.clamp(hypot(vx, vy) / 650.0, min: 0.0, max: 1.0)
        let flutterAmp = (speedNorm * 9.0 + (yarnState.isPreview ? 2.8 : 0.0)) * (1.0 - 0.35 * tautness)
        let flutter = sin(yarnState.time * 16.0) * flutterAmp

        let rawControl = CGPoint(
            x: mid.x + perp.x * flutter,
            y: mid.y - droop + perp.y * flutter
        )
        let control = clampPoint(rawControl, to: safeBounds)
        let ballRadius = 5.4 * AngleMath.clamp(safeScale * 1.25, min: 0.85, max: 1.40)

        return DragYarnGeometry(
            start: start,
            control: control,
            end: end,
            ballRadius: ballRadius,
            alpha: AngleMath.clamp(yarnState.alpha, min: 0.0, max: 1.0),
            safeBounds: safeBounds
        )
    }

    private static func clampPoint(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        let px = point.x.isFinite ? point.x : rect.midX
        let py = point.y.isFinite ? point.y : rect.midY
        return CGPoint(
            x: AngleMath.clamp(px, min: Double(rect.minX), max: Double(rect.maxX)),
            y: AngleMath.clamp(py, min: Double(rect.minY), max: Double(rect.maxY))
        )
    }
}
