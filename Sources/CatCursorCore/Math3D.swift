import CoreGraphics
import Foundation

/// Safe scalar math and angle helpers used across 3D projection, IK, and smoothing.
public enum AngleMath {
    public static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        guard value.isFinite else { return lower }
        if lower > upper { return lower }
        return Swift.max(lower, Swift.min(upper, value))
    }

    public static func lerp(_ a: Double, _ b: Double, t: Double) -> Double {
        let clampedT = clamp(t, min: 0.0, max: 1.0)
        return a + (b - a) * clampedT
    }

    public static func smoothstep(_ t: Double) -> Double {
        let x = clamp(t, min: 0.0, max: 1.0)
        return x * x * (3.0 - 2.0 * x)
    }

    public static func safeAcos(_ value: Double) -> Double {
        acos(clamp(value, min: -1.0, max: 1.0))
    }

    /// Normalizes an angle in radians to `(-pi, pi]`.
    public static func normalizeAngle(_ angle: Double) -> Double {
        guard angle.isFinite else { return 0.0 }
        var wrapped = angle.truncatingRemainder(dividingBy: .pi * 2.0)
        if wrapped <= -.pi {
            wrapped += .pi * 2.0
        } else if wrapped > .pi {
            wrapped -= .pi * 2.0
        }
        return wrapped
    }

    /// Returns the shortest signed angular difference from `from` to `to` in `[-pi, pi]`.
    public static func shortestAngleDelta(from: Double, to: Double) -> Double {
        guard from.isFinite, to.isFinite else { return 0.0 }
        return normalizeAngle(to - from)
    }

    /// Interpolates between two angles along the shortest circular arc.
    public static func lerpAngle(from: Double, to: Double, t: Double) -> Double {
        let delta = shortestAngleDelta(from: from, to: to)
        return normalizeAngle(from + delta * clamp(t, min: 0.0, max: 1.0))
    }
}

/// Right-handed 3D vector where `+X` is right, `+Y` is up on the ground plane,
/// and `+Z` is vertical elevation above the ground (`z = 0`).
public struct Vec3: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var z: Double

    public static let zero = Vec3(x: 0, y: 0, z: 0)
    public static let unitX = Vec3(x: 1, y: 0, z: 0)
    public static let unitY = Vec3(x: 0, y: 1, z: 0)
    public static let unitZ = Vec3(x: 0, y: 0, z: 1)

    public init(x: Double, y: Double, z: Double) {
        self.x = x.isFinite ? x : 0
        self.y = y.isFinite ? y : 0
        self.z = z.isFinite ? z : 0
    }

    public var isFinite: Bool {
        x.isFinite && y.isFinite && z.isFinite
    }

    public var lengthSquared: Double {
        x * x + y * y + z * z
    }

    public var length: Double {
        sqrt(max(0.0, lengthSquared))
    }

    public func dot(_ other: Vec3) -> Double {
        x * other.x + y * other.y + z * other.z
    }

    public func cross(_ other: Vec3) -> Vec3 {
        Vec3(
            x: y * other.z - z * other.y,
            y: z * other.x - x * other.z,
            z: x * other.y - y * other.x
        )
    }

    public func normalized(fallback: Vec3 = .unitX) -> Vec3 {
        let len = length
        guard len > 1e-8, len.isFinite else {
            return fallback
        }
        let inv = 1.0 / len
        return Vec3(x: x * inv, y: y * inv, z: z * inv)
    }

    public static func lerp(_ a: Vec3, _ b: Vec3, t: Double) -> Vec3 {
        let u = AngleMath.clamp(t, min: 0.0, max: 1.0)
        return Vec3(
            x: a.x + (b.x - a.x) * u,
            y: a.y + (b.y - a.y) * u,
            z: a.z + (b.z - a.z) * u
        )
    }

    public static func + (lhs: Vec3, rhs: Vec3) -> Vec3 {
        Vec3(x: lhs.x + rhs.x, y: lhs.y + rhs.y, z: lhs.z + rhs.z)
    }

    public static func - (lhs: Vec3, rhs: Vec3) -> Vec3 {
        Vec3(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
    }

    public static func * (lhs: Vec3, rhs: Double) -> Vec3 {
        Vec3(x: lhs.x * rhs, y: lhs.y * rhs, z: lhs.z * rhs)
    }

    public static func * (lhs: Double, rhs: Vec3) -> Vec3 {
        Vec3(x: lhs * rhs.x, y: lhs * rhs.y, z: lhs * rhs.z)
    }

    public static prefix func - (value: Vec3) -> Vec3 {
        Vec3(x: -value.x, y: -value.y, z: -value.z)
    }
}

/// 2D screen point paired with orthographic depth for painter's algorithm sorting.
public struct ProjectedPoint: Sendable, Equatable {
    public var screen: CGPoint
    /// Higher values are farther from the camera (drawn first); lower values are nearer (drawn last).
    public var viewDepth: Double

    public init(screen: CGPoint, viewDepth: Double) {
        self.screen = screen
        self.viewDepth = viewDepth
    }
}

/// Top-down orthographic 3D projection tilted at 0.36 rad (~20.6°) elevation.
public struct Projection3D: Sendable, Equatable {
    public static let defaultElevationRadians: Double = 0.36

    public let elevationRadians: Double
    public let scale: Double
    public let sinElevation: Double
    public let cosElevation: Double

    /// Unit vector pointing from the origin toward the camera.
    public let cameraDirection: Vec3

    public init(elevationRadians: Double = Projection3D.defaultElevationRadians, scale: Double = 1.0) {
        let clampedRad = AngleMath.clamp(elevationRadians, min: 0.02, max: 1.55)
        self.elevationRadians = clampedRad
        self.scale = scale.isFinite && scale > 0.01 ? scale : 1.0
        self.sinElevation = sin(clampedRad)
        self.cosElevation = cos(clampedRad)
        self.cameraDirection = Vec3(x: 0.0, y: -self.cosElevation, z: self.sinElevation)
    }

    public init(elevationDegrees: Double, scale: Double = 1.0) {
        let clampedDeg = AngleMath.clamp(elevationDegrees, min: 1.0, max: 89.0)
        self.init(elevationRadians: clampedDeg * .pi / 180.0, scale: scale)
    }

    public func project(_ point: Vec3) -> ProjectedPoint {
        let safe = point.isFinite ? point : .zero
        let sx = safe.x * scale
        let sy = (safe.y * sinElevation + safe.z * cosElevation) * scale
        let depth = safe.y * cosElevation - safe.z * sinElevation
        return ProjectedPoint(
            screen: CGPoint(x: sx.isFinite ? sx : 0, y: sy.isFinite ? sy : 0),
            viewDepth: depth.isFinite ? depth : 0
        )
    }

    public func projectGroundShadow(_ point: Vec3) -> CGPoint {
        let safe = point.isFinite ? point : .zero
        let sx = safe.x * scale
        let sy = safe.y * sinElevation * scale
        return CGPoint(x: sx.isFinite ? sx : 0, y: sy.isFinite ? sy : 0)
    }

    /// Returns `dot(normal, cameraDirection)` for backface culling (`> threshold` means front-facing).
    public func facingDot(_ normal: Vec3) -> Double {
        normal.normalized(fallback: .zero).dot(cameraDirection)
    }

    /// Projects a 3D direction/tangent offset vector (without translation) into 2D screen delta.
    public func projectVector(_ vector: Vec3) -> CGPoint {
        let safe = vector.isFinite ? vector : .zero
        let dx = safe.x * scale
        let dy = (safe.y * sinElevation + safe.z * cosElevation) * scale
        return CGPoint(x: dx.isFinite ? dx : 0, y: dy.isFinite ? dy : 0)
    }
}

/// Projected 2D tangent-plane frame for a facial feature on the 3D skull sphere.
public struct ProjectedTangentFrame: Sendable, Equatable {
    public var center: CGPoint
    public var vecU: CGPoint
    public var vecV: CGPoint
    public var facing: Double
    public var alpha: Double

    public init(center: CGPoint, vecU: CGPoint, vecV: CGPoint, facing: Double, alpha: Double) {
        self.center = center
        self.vecU = vecU
        self.vecV = vecV
        self.facing = facing
        self.alpha = alpha
    }

    /// 2D affine transform mapping local feature coordinates `(u, v)` onto the projected skull tangent plane.
    public var affineTransform: CGAffineTransform {
        CGAffineTransform(
            a: vecU.x,
            b: vecU.y,
            c: vecV.x,
            d: vecV.y,
            tx: center.x,
            ty: center.y
        )
    }
}

/// Result of a 2-bone analytic IK solve.
public struct TwoBoneIKSolution: Sendable, Equatable {
    public var joint: Vec3
    public var endEffector: Vec3

    public init(joint: Vec3, endEffector: Vec3) {
        self.joint = joint
        self.endEffector = endEffector
    }
}

/// Law-of-cosines 2-bone analytic inverse kinematics solver with full boundary safety.
public enum AnalyticIK {
    public static func solveTwoBone(
        root: Vec3,
        target: Vec3,
        upperLength: Double,
        lowerLength: Double,
        poleDirection: Vec3
    ) -> TwoBoneIKSolution {
        let l1 = max(0.01, upperLength.isFinite ? upperLength : 1.0)
        let l2 = max(0.01, lowerLength.isFinite ? lowerLength : 1.0)

        let toTarget = target - root
        let rawDist = toTarget.length

        let minReach = abs(l1 - l2) + 0.02
        let maxReach = l1 + l2 - 0.01
        let clampedDist = AngleMath.clamp(rawDist, min: minReach, max: max(minReach, maxReach))

        let axis: Vec3
        if rawDist > 1e-6 {
            axis = toTarget * (1.0 / rawDist)
        } else {
            axis = poleDirection.normalized(fallback: Vec3(x: 0, y: 0, z: -1))
        }

        // Build an orthogonal bend direction in the plane spanned by `axis` and `poleDirection`.
        let poleProj = poleDirection - axis * poleDirection.dot(axis)
        let bendDir: Vec3
        if poleProj.lengthSquared > 1e-8 {
            bendDir = poleProj.normalized()
        } else {
            let fallbackSeed = abs(axis.z) < 0.9 ? Vec3.unitZ : Vec3.unitX
            bendDir = axis.cross(fallbackSeed).normalized(fallback: Vec3.unitY)
        }

        // Law of cosines for angle at `root`
        let cosAlpha = (l1 * l1 + clampedDist * clampedDist - l2 * l2) / (2.0 * l1 * clampedDist)
        let alpha = AngleMath.safeAcos(cosAlpha)

        let joint = root + axis * (l1 * cos(alpha)) + bendDir * (l1 * sin(alpha))
        let endEffector = root + axis * clampedDist

        return TwoBoneIKSolution(joint: joint, endEffector: endEffector)
    }
}
