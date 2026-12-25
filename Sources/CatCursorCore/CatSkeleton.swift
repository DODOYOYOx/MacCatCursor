import CoreGraphics
import Foundation

/// High-level posture / interaction behavior state of the 3D cat.
public enum CatBehaviorState: String, CaseIterable, Identifiable, Sendable, Equatable {
    case idle
    case walk
    case run
    case sit
    case waitThinking
    case lieDown
    case sleep
    case pawLeft
    case pawRight
    case pawBoth
    case roll
    case dragPounce
    case purr
    case dizzy
    case meow

    public var id: String { rawValue }

    public var isOneShotAction: Bool {
        switch self {
        case .pawLeft, .pawRight, .pawBoth, .roll, .purr, .dizzy, .meow:
            return true
        case .idle, .walk, .run, .sit, .waitThinking, .lieDown, .sleep, .dragPounce:
            return false
        }
    }

    public var isStationaryPosture: Bool {
        switch self {
        case .idle, .sit, .waitThinking, .lieDown, .sleep:
            return true
        default:
            return false
        }
    }
}

/// Facial expression projected onto the 3D head surface.
public enum CatFacialExpression: String, Sendable, Equatable {
    case normal
    case blink
    case happy
    case sleepy
    case dizzy
    case meow
}

/// Interactive particle effects emitted in 3D space around the cat.
public enum CatParticleKind: String, Sendable, Equatable {
    case sleepZ
    case heart
    case star
    case pawSpark
}

public struct CatParticle: Sendable, Equatable {
    public var kind: CatParticleKind
    public var position: Vec3
    /// Normalized lifetime in `[0, 1]`.
    public var progress: Double
    public var scale: Double
    public var alpha: Double
    public var rotation: Double

    public init(
        kind: CatParticleKind,
        position: Vec3,
        progress: Double,
        scale: Double = 1.0,
        alpha: Double = 1.0,
        rotation: Double = 0.0
    ) {
        self.kind = kind
        self.position = position
        self.progress = progress
        self.scale = scale
        self.alpha = alpha
        self.rotation = rotation
    }
}

/// Solved 3-segment feline limb joint chain (`shoulder/hip -> elbow/knee -> wrist/hock -> paw`) in cat-local 3D space.
public struct CatLimbPose: Sendable, Equatable {
    public var root: Vec3
    public var joint: Vec3
    public var ankle: Vec3
    public var paw: Vec3
    public var upperRadius: Double
    public var midRadius: Double
    public var lowerRadius: Double
    public var pawRadius: Double

    public init(
        root: Vec3,
        joint: Vec3,
        ankle: Vec3? = nil,
        paw: Vec3,
        upperRadius: Double = 2.55,
        midRadius: Double = 2.05,
        lowerRadius: Double = 1.80,
        pawRadius: Double = 2.30
    ) {
        self.root = root
        self.joint = joint
        self.ankle = ankle ?? Vec3.lerp(joint, paw, t: 0.55)
        self.paw = paw
        self.upperRadius = upperRadius
        self.midRadius = midRadius
        self.lowerRadius = lowerRadius
        self.pawRadius = pawRadius
    }
}

/// 3D eye anchor on the front-lateral skull sphere with surface outward normal and orthogonal tangent frame.
public struct CatEyeSurfacePose: Sendable, Equatable {
    public var position: Vec3
    public var normal: Vec3
    public var tangentU: Vec3
    public var tangentV: Vec3

    public init(position: Vec3, normal: Vec3, tangentU: Vec3, tangentV: Vec3) {
        self.position = position
        self.normal = normal
        self.tangentU = tangentU
        self.tangentV = tangentV
    }
}

public extension Projection3D {
    /// Projects a 3D skull-surface eye tangent frame into 2D screen affine axes,
    /// naturally foreshortening into a slender vertical oval in 90-degree profile views
    /// and fading smoothly only as the cat turns away (`facing` from `0.18` down to `0.04`).
    func project(
        eye: CatEyeSurfacePose,
        fadeOutLow: Double = 0.04,
        fadeOutHigh: Double = 0.18
    ) -> ProjectedTangentFrame {
        let center = project(eye.position).screen
        let vecU = projectVector(eye.tangentU)
        let vecV = projectVector(eye.tangentV)
        let facing = facingDot(eye.normal)
        let span = max(1e-4, fadeOutHigh - fadeOutLow)
        let alpha = AngleMath.smoothstep((facing - fadeOutLow) / span)
        return ProjectedTangentFrame(
            center: center,
            vecU: vecU,
            vecV: vecV,
            facing: facing,
            alpha: alpha
        )
    }
}

/// 3D ear geometry with front-facing surface normal for back-view inner-ear culling.
public struct CatEarPose: Sendable, Equatable {
    public var baseOuter: Vec3
    public var baseInner: Vec3
    public var tip: Vec3
    public var frontNormal: Vec3

    public init(baseOuter: Vec3, baseInner: Vec3, tip: Vec3, frontNormal: Vec3) {
        self.baseOuter = baseOuter
        self.baseInner = baseInner
        self.tip = tip
        self.frontNormal = frontNormal
    }
}

/// Complete procedural 3D skeleton snapshot passed from `CatCursorCore` to the renderer.
public struct CatSkeletonPose: Sendable, Equatable {
    public var behaviorState: CatBehaviorState
    public var expression: CatFacialExpression
    public var bodyYaw: Double
    public var headYaw: Double
    public var bodyRoll: Double
    public var elevationLift: Double

    // Core spine & head joints (in cat-centered 3D space, z = 0 is floor)
    public var rump: Vec3
    public var torso: Vec3
    public var chest: Vec3
    public var neck: Vec3
    public var head: Vec3
    public var muzzle: Vec3
    public var leftCheek: Vec3
    public var rightCheek: Vec3

    // High-density interpolated spine stations (rump -> lowerBack -> midBack -> chest -> neck)
    public var spinePoints: [Vec3]
    public var spineRadii: [Double]

    // Body orthonormal frame
    public var bodyForward: Vec3
    public var bodyLeft: Vec3
    public var bodyUp: Vec3

    // Head orthonormal frame
    public var headForward: Vec3
    public var headLeft: Vec3
    public var headUp: Vec3

    // 3D ears & spherical tangent-plane eyes
    public var leftEar: CatEarPose
    public var rightEar: CatEarPose
    public var leftEye: CatEyeSurfacePose
    public var rightEye: CatEyeSurfacePose

    // 4 articulated 3-segment feline limbs
    public var frontLeftLeg: CatLimbPose
    public var frontRightLeg: CatLimbPose
    public var backLeftLeg: CatLimbPose
    public var backRightLeg: CatLimbPose

    // 10-node continuous physics tail
    public var tailPoints: [Vec3]
    public var tailRadii: [Double]

    // Facial modulation
    public var eyeOpenness: Double
    public var gazeOffset: CGPoint

    // Body dimensions (can widen slightly when sitting or compact into a ball when rolling)
    public var rumpRadius: Double
    public var torsoRadius: Double
    public var chestRadius: Double
    public var headRadius: Double
    public var cheekRadius: Double
    public var muzzleRadius: Double
    public var headWidth: Double
    public var frontLegLength: Double
    public var backLegLength: Double
    public var actionProgress: Double

    // Shadow sizing
    public var shadowCenter: Vec3
    public var shadowRadiusX: Double
    public var shadowRadiusY: Double

    public init(
        behaviorState: CatBehaviorState,
        expression: CatFacialExpression,
        bodyYaw: Double,
        headYaw: Double,
        bodyRoll: Double,
        elevationLift: Double,
        rump: Vec3,
        torso: Vec3,
        chest: Vec3,
        neck: Vec3,
        head: Vec3,
        muzzle: Vec3,
        leftCheek: Vec3,
        rightCheek: Vec3,
        spinePoints: [Vec3] = [],
        spineRadii: [Double] = [],
        bodyForward: Vec3 = .unitX,
        bodyLeft: Vec3 = .unitY,
        bodyUp: Vec3 = .unitZ,
        headForward: Vec3,
        headLeft: Vec3,
        headUp: Vec3,
        leftEar: CatEarPose,
        rightEar: CatEarPose,
        leftEye: CatEyeSurfacePose? = nil,
        rightEye: CatEyeSurfacePose? = nil,
        frontLeftLeg: CatLimbPose,
        frontRightLeg: CatLimbPose,
        backLeftLeg: CatLimbPose,
        backRightLeg: CatLimbPose,
        tailPoints: [Vec3],
        tailRadii: [Double],
        eyeOpenness: Double,
        gazeOffset: CGPoint,
        rumpRadius: Double,
        torsoRadius: Double,
        chestRadius: Double,
        headRadius: Double,
        cheekRadius: Double,
        muzzleRadius: Double,
        headWidth: Double = 22.2,
        frontLegLength: Double = 14.2,
        backLegLength: Double = 16.0,
        actionProgress: Double = 0.0,
        shadowCenter: Vec3,
        shadowRadiusX: Double,
        shadowRadiusY: Double
    ) {
        self.behaviorState = behaviorState
        self.expression = expression
        self.bodyYaw = bodyYaw
        self.headYaw = headYaw
        self.bodyRoll = bodyRoll
        self.elevationLift = elevationLift
        self.rump = rump
        self.torso = torso
        self.chest = chest
        self.neck = neck
        self.head = head
        self.muzzle = muzzle
        self.leftCheek = leftCheek
        self.rightCheek = rightCheek
        self.spinePoints = spinePoints
        self.spineRadii = spineRadii
        self.bodyForward = bodyForward
        self.bodyLeft = bodyLeft
        self.bodyUp = bodyUp
        self.headForward = headForward
        self.headLeft = headLeft
        self.headUp = headUp
        self.leftEar = leftEar
        self.rightEar = rightEar
        self.leftEye = leftEye ?? CatSkeletonBuilder.makeEyeSurface(
            headCenter: head,
            headRadius: headRadius,
            headForward: headForward,
            headLeft: headLeft,
            headUp: headUp,
            sideSign: 1.0
        )
        self.rightEye = rightEye ?? CatSkeletonBuilder.makeEyeSurface(
            headCenter: head,
            headRadius: headRadius,
            headForward: headForward,
            headLeft: headLeft,
            headUp: headUp,
            sideSign: -1.0
        )
        self.frontLeftLeg = frontLeftLeg
        self.frontRightLeg = frontRightLeg
        self.backLeftLeg = backLeftLeg
        self.backRightLeg = backRightLeg
        self.tailPoints = tailPoints
        self.tailRadii = tailRadii
        self.eyeOpenness = eyeOpenness
        self.gazeOffset = gazeOffset
        self.rumpRadius = rumpRadius
        self.torsoRadius = torsoRadius
        self.chestRadius = chestRadius
        self.headRadius = headRadius
        self.cheekRadius = cheekRadius
        self.muzzleRadius = muzzleRadius
        self.headWidth = headWidth
        self.frontLegLength = frontLegLength
        self.backLegLength = backLegLength
        self.actionProgress = actionProgress
        self.shadowCenter = shadowCenter
        self.shadowRadiusX = shadowRadiusX
        self.shadowRadiusY = shadowRadiusY
    }
}

/// 10-node continuous 3D tail physics simulation with inertia, posture target curve,
/// segment-length constraint relaxation, and floor collision (`z >= radius`).
public struct TailSimulation: Sendable, Equatable {
    public static let defaultNodeCount = 10

    public let nodeCount: Int
    public let segmentLength: Double
    public private(set) var nodes: [Vec3]
    public private(set) var velocities: [Vec3]
    public let radii: [Double]

    public init(nodeCount: Int = TailSimulation.defaultNodeCount, segmentLength: Double = 3.65) {
        let count = max(8, nodeCount)
        let segLen = max(1.0, segmentLength)
        let computedRadii: [Double] = (0..<count).map { index in
            let t = Double(index) / Double(max(1, count - 1))
            // Sleek 2.5:1 tapered feline tail (4.0 root -> 1.6 rounded tip)
            return max(1.6, 4.0 - 2.4 * pow(t, 0.92) + max(0.0, sin(t * .pi)) * 0.22)
        }
        self.nodeCount = count
        self.segmentLength = segLen
        self.radii = computedRadii
        self.nodes = (0..<count).map { index in
            let r = computedRadii[index]
            return Vec3(x: -15.6 - Double(index) * segLen, y: 0, z: max(r, 17.3))
        }
        self.velocities = Array(repeating: .zero, count: count)
    }

    public mutating func reset(
        root: Vec3,
        bodyForward: Vec3,
        bodyLeft: Vec3,
        bodyUp: Vec3,
        tailPhase: Double,
        behavior: CatBehaviorState
    ) {
        let targets = computeTargetPositions(
            root: root,
            bodyForward: bodyForward,
            bodyLeft: bodyLeft,
            bodyUp: bodyUp,
            tailPhase: tailPhase,
            behavior: behavior
        )
        for i in 0..<nodeCount {
            nodes[i] = targets[i]
            velocities[i] = .zero
        }
        enforceConstraints(root: root)
    }

    public mutating func step(
        root: Vec3,
        bodyForward: Vec3,
        bodyLeft: Vec3,
        bodyUp: Vec3,
        worldDelta: CGPoint,
        tailPhase: Double,
        behavior: CatBehaviorState,
        deltaTime: Double
    ) {
        let dt = AngleMath.clamp(deltaTime, min: 0.0, max: 0.05)
        let dx = worldDelta.x.isFinite ? worldDelta.x : 0.0
        let dy = worldDelta.y.isFinite ? worldDelta.y : 0.0

        // Guard against teleports (e.g. screen switch or snap)
        if hypot(dx, dy) > 140.0 || !root.isFinite {
            reset(
                root: root.isFinite ? root : .zero,
                bodyForward: bodyForward,
                bodyLeft: bodyLeft,
                bodyUp: bodyUp,
                tailPhase: tailPhase,
                behavior: behavior
            )
            return
        }

        let targets = computeTargetPositions(
            root: root,
            bodyForward: bodyForward,
            bodyLeft: bodyLeft,
            bodyUp: bodyUp,
            tailPhase: tailPhase,
            behavior: behavior
        )

        nodes[0] = root
        velocities[0] = .zero

        // Apply inertial shift to free nodes when cat moves in screen space
        let inertialShift = Vec3(x: -dx, y: -dy, z: 0)
        for i in 1..<nodeCount {
            if !nodes[i].isFinite || !velocities[i].isFinite {
                nodes[i] = targets[i]
                velocities[i] = .zero
                continue
            }
            nodes[i] = nodes[i] + inertialShift
        }

        if dt > 0 {
            let stiffness = (behavior == .sleep || behavior == .lieDown) ? 18.0 : 34.0
            let damping = 8.5
            for i in 1..<nodeCount {
                let displacement = targets[i] - nodes[i]
                let springAccel = displacement * stiffness - velocities[i] * damping
                velocities[i] = velocities[i] + springAccel * dt
                // Clamp extreme velocities for numerical stability
                let speed = velocities[i].length
                if speed > 420.0 {
                    velocities[i] = velocities[i] * (420.0 / speed)
                }
                nodes[i] = nodes[i] + velocities[i] * dt
            }
        }

        enforceConstraints(root: root)
    }

    private mutating func enforceConstraints(root: Vec3) {
        nodes[0] = Vec3(x: root.x, y: root.y, z: max(root.z, radii[0]))

        let iterations = 6
        for _ in 0..<iterations {
            nodes[0] = Vec3(x: root.x, y: root.y, z: max(root.z, radii[0]))
            for i in 1..<nodeCount {
                let prev = nodes[i - 1]
                var curr = nodes[i]
                let minZ = radii[i]
                curr.z = max(curr.z, minZ)

                let delta = curr - prev
                let dist = delta.length
                if dist > 1e-6 {
                    let corrected = prev + delta * (segmentLength / dist)
                    curr = corrected
                } else {
                    curr = prev + Vec3(x: -segmentLength, y: 0, z: 0)
                }

                // Re-project if floor clamp would be violated while preserving exact segmentLength
                if curr.z < minZ {
                    let clampedZ = minZ
                    let dz = clampedZ - prev.z
                    if abs(dz) < segmentLength {
                        let horizTarget = sqrt(max(0.0, segmentLength * segmentLength - dz * dz))
                        let horiz = Vec3(x: curr.x - prev.x, y: curr.y - prev.y, z: 0)
                        let horizDir = horiz.normalized(fallback: Vec3(x: -1, y: 0, z: 0))
                        curr = Vec3(
                            x: prev.x + horizDir.x * horizTarget,
                            y: prev.y + horizDir.y * horizTarget,
                            z: clampedZ
                        )
                    } else {
                        curr = Vec3(x: prev.x, y: prev.y, z: prev.z + segmentLength)
                    }
                }
                nodes[i] = curr
            }
        }
    }

    private func computeTargetPositions(
        root: Vec3,
        bodyForward: Vec3,
        bodyLeft: Vec3,
        bodyUp: Vec3,
        tailPhase: Double,
        behavior: CatBehaviorState
    ) -> [Vec3] {
        var result: [Vec3] = []
        result.reserveCapacity(nodeCount)
        result.append(root)

        var cursor = root
        for i in 1..<nodeCount {
            let t = Double(i) / Double(nodeCount - 1)
            let dirLocal: Vec3
            switch behavior {
            case .sleep, .lieDown:
                // Cozy curl wrapping snugly around the side of the body near ground
                let curlAngle = 0.78 + t * 2.25
                let wag = sin(tailPhase * 0.6 - t * 1.6) * 0.06
                let side = sin(curlAngle + wag)
                let back = -cos(curlAngle + wag)
                dirLocal = (
                    bodyForward * back * 0.92 +
                    bodyLeft * side * 0.96 -
                    bodyUp * (0.28 * (1.0 - t))
                ).normalized()

            case .sit, .waitThinking:
                // Curve gently around the hip along the floor
                let sweep = 0.92 + t * 1.50
                let wag = sin(tailPhase * 1.1 - t * 2.0) * 0.12
                dirLocal = (
                    -bodyForward * cos(sweep + wag) +
                    bodyLeft * sin(sweep + wag) -
                    bodyUp * (0.35 * (1.0 - t))
                ).normalized()

            case .purr:
                // Tall joyful J-curve with lively swaying upper hook
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.10) / 0.62, min: 0.0, max: 1.0))
                let liftAngle = AngleMath.lerp(0.14, 1.54, t: u)
                let sway = sin(tailPhase * 2.4 - t * 2.1) * (0.14 + t * 0.24)
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * sway +
                    bodyUp * sin(liftAngle)
                ).normalized()

            case .dragPounce:
                // Tail raised high behind pouncing hips with playful flicking tip
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.08) / 0.56, min: 0.0, max: 1.0))
                let liftAngle = AngleMath.lerp(0.28, 1.46, t: u)
                let tipFlick = pow(t, 1.35) * sin(tailPhase * 3.1 - t * 1.8) * 0.40
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * tipFlick +
                    bodyUp * sin(liftAngle)
                ).normalized()

            case .dizzy:
                // Limp tail resting beside the flipped belly-up body on the ground
                let curve = 0.45 + t * 1.25
                dirLocal = (
                    -bodyForward * cos(curve) +
                    bodyLeft * sin(curve) * 0.85 -
                    Vec3.unitZ * 0.18
                ).normalized()

            case .run:
                // Streamlined trailing S-curve behind galloping body
                let sway = sin(tailPhase * 1.6 - t * 2.4) * (0.18 + t * 0.18)
                let lift = 0.24 + sin(t * .pi * 0.85) * 0.34
                dirLocal = (
                    -bodyForward * 0.94 +
                    bodyLeft * sway +
                    bodyUp * lift
                ).normalized()

            default:
                // Graceful J-shaped high tail: first extends horizontally backward to open a clean gap,
                // then sweeps smoothly upward to head-top / ear-base height with a gentle S-sway
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.12) / 0.62, min: 0.0, max: 1.0))
                let baseLiftAngle = AngleMath.lerp(0.10, 1.50, t: u)
                let tipHook = max(0.0, (t - 0.74) / 0.26) * 0.12
                let liftAngle = baseLiftAngle + tipHook
                let sway = sin(tailPhase - t * 2.2) * (0.10 + t * 0.16)
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * sway +
                    bodyUp * sin(liftAngle)
                ).normalized()
            }

            var next = cursor + dirLocal * segmentLength
            next.z = max(next.z, radii[i])
            result.append(next)
            cursor = next
        }
        return result
    }
}

/// Builds a complete `CatSkeletonPose` for any behavior state, posture blend, and 3D orientation.
public enum CatSkeletonBuilder {
    public struct Parameters: Sendable {
        public var behavior: CatBehaviorState
        public var expression: CatFacialExpression
        public var bodyYaw: Double
        public var headYaw: Double
        public var headPitch: Double
        public var headRoll: Double
        public var bodyRoll: Double
        public var gaitPhase: Double
        public var tailPhase: Double
        public var breathPhase: Double
        public var sitBlend: Double
        public var lieBlend: Double
        public var actionProgress: Double
        public var speedNormalized: Double
        public var eyeOpenness: Double
        public var gazeOffset: CGPoint
        public var pawTargetDirectionLocal: Vec3

        public init(
            behavior: CatBehaviorState,
            expression: CatFacialExpression,
            bodyYaw: Double,
            headYaw: Double,
            headPitch: Double,
            headRoll: Double,
            bodyRoll: Double,
            gaitPhase: Double,
            tailPhase: Double,
            breathPhase: Double,
            sitBlend: Double,
            lieBlend: Double,
            actionProgress: Double,
            speedNormalized: Double,
            eyeOpenness: Double,
            gazeOffset: CGPoint,
            pawTargetDirectionLocal: Vec3
        ) {
            self.behavior = behavior
            self.expression = expression
            self.bodyYaw = bodyYaw
            self.headYaw = headYaw
            self.headPitch = headPitch
            self.headRoll = headRoll
            self.bodyRoll = bodyRoll
            self.gaitPhase = gaitPhase
            self.tailPhase = tailPhase
            self.breathPhase = breathPhase
            self.sitBlend = sitBlend
            self.lieBlend = lieBlend
            self.actionProgress = actionProgress
            self.speedNormalized = speedNormalized
            self.eyeOpenness = eyeOpenness
            self.gazeOffset = gazeOffset
            self.pawTargetDirectionLocal = pawTargetDirectionLocal
        }
    }

    public static func makeBasis(yaw: Double, pitch: Double, roll: Double) -> (forward: Vec3, left: Vec3, up: Vec3) {
        let cy = cos(yaw)
        let sy = sin(yaw)
        let f0 = Vec3(x: cy, y: sy, z: 0)
        let l0 = Vec3(x: -sy, y: cy, z: 0)
        let u0 = Vec3.unitZ

        let cp = cos(pitch)
        let sp = sin(pitch)
        let f1 = f0 * cp + u0 * sp
        let u1 = -f0 * sp + u0 * cp

        let cr = cos(roll)
        let sr = sin(roll)
        let left = l0 * cr + u1 * sr
        let up = -l0 * sr + u1 * cr

        return (f1.normalized(), left.normalized(), up.normalized())
    }

    public static func buildPose(
        params: Parameters,
        tailPoints: [Vec3],
        tailRadii: [Double]
    ) -> CatSkeletonPose {
        let sitT = AngleMath.smoothstep(params.sitBlend)
        let lieT = AngleMath.smoothstep(params.lieBlend)
        let standT = max(0.0, 1.0 - max(sitT, lieT))

        let runFactor = params.behavior == .run ? max(0.55, params.speedNormalized) : 0.0
        let walkFactor = params.behavior == .walk ? max(0.35, params.speedNormalized) : 0.0
        let pounceFactor = params.behavior == .dragPounce ? 1.0 : 0.0
        let isDizzy = params.behavior == .dizzy
        let actionBell = sin(AngleMath.clamp(params.actionProgress, min: 0.0, max: 1.0) * .pi)

        // Compact wool-ball tuck curve for roll
        let rollTuck: Double
        if params.behavior == .roll {
            let p = AngleMath.clamp(params.actionProgress, min: 0.0, max: 1.0)
            let inT = AngleMath.smoothstep(min(1.0, p / 0.18))
            let outT = AngleMath.smoothstep(min(1.0, (1.0 - p) / 0.18))
            rollTuck = min(inT, outT)
        } else {
            rollTuck = 0.0
        }

        // Subtle rhythmic bounce & gallop pitch
        let gallopWave = sin(params.gaitPhase * 2.0)
        let walkBounce = abs(sin(params.gaitPhase)) * 1.35 * walkFactor
        let runBounce = (gallopWave * 0.5 + 0.5) * 3.1 * runFactor
        let purrBounce = params.behavior == .purr ? abs(sin(params.actionProgress * .pi * 8.0)) * 1.6 : 0.0
        let purrSway = params.behavior == .purr ? sin(params.actionProgress * .pi * 6.0) * 0.17 : 0.0
        let meowBounce = params.behavior == .meow ? actionBell * 1.3 : 0.0

        let pawLeftRoll = params.behavior == .pawLeft ? -0.26 * actionBell : 0.0
        let pawRightRoll = params.behavior == .pawRight ? 0.26 * actionBell : 0.0
        let pawSidePitch = (params.behavior == .pawLeft || params.behavior == .pawRight) ? 0.16 * actionBell : 0.0
        let pawBothFactor = params.behavior == .pawBoth ? actionBell : 0.0

        let rollHop = params.behavior == .roll ? actionBell * 6.0 : 0.0
        let breathOffset = sin(params.breathPhase) * (0.30 + lieT * 0.30)

        let bodyPitch =
            sitT * 0.56 +
            runFactor * gallopWave * 0.14 -
            lieT * 0.05 -
            pounceFactor * 0.30 +
            pawSidePitch +
            pawBothFactor * 0.44

        let effectiveBodyRoll = params.bodyRoll + purrSway + pawLeftRoll + pawRightRoll
        let bodyBasis = makeBasis(yaw: params.bodyYaw, pitch: bodyPitch, roll: effectiveBodyRoll)

        let stretch = 1.0 + runFactor * 0.14 - sitT * 0.15 - rollTuck * 0.48 + pounceFactor * 0.08
        let liftZ = standT * (walkBounce + runBounce) + purrBounce + rollHop + meowBounce + pawBothFactor * 2.4

        // Elevated graceful feline torso height creating crisp negative space beneath belly & between limbs
        let baseCenterHeight =
            isDizzy
            ? 9.5
            : (standT * 14.5 + sitT * 14.2 + lieT * 6.9 - pounceFactor * 2.7 + liftZ + breathOffset * 0.35)
        let centerHeight = max(6.4, baseCenterHeight)

        let spineOrigin = Vec3(x: 0, y: 0, z: centerHeight)
        let curlSide = lieT * 2.2

        let rump = spineOrigin - bodyBasis.forward * (10.8 * stretch) + bodyBasis.left * (curlSide * 0.65) + bodyBasis.up * (standT * 0.6 - sitT * 0.8)
        let torso = spineOrigin + bodyBasis.up * (0.2 + breathOffset * 0.25) - bodyBasis.left * (curlSide * 0.2)
        let chest = spineOrigin + bodyBasis.forward * (9.8 * stretch) + bodyBasis.up * (0.7 + sitT * 1.2) + bodyBasis.left * (curlSide * 0.35)
        let neck = chest + bodyBasis.forward * (2.6 * (1.0 - rollTuck * 0.45)) + bodyBasis.up * (5.2 - lieT * 3.1 - sitT * 0.6 - rollTuck * 2.4)

        // Head orientation: clearly lifted above the neck & chest; when dizzy, tilt head sideways so dizzy eyes face camera
        let dizzyHeadOffset = isDizzy
            ? Vec3(
                x: cos(params.actionProgress * .pi * 10.0) * 1.3,
                y: sin(params.actionProgress * .pi * 10.0) * 1.3,
                z: 3.6
            )
            : .zero

        let headForwardOffset = (standT * 3.2 + sitT * 1.6 + lieT * 2.8 + pounceFactor * 1.6) * (1.0 - rollTuck * 0.55)
        let headUpOffset = (standT * 6.0 + sitT * 5.6 + lieT * 1.6 - pounceFactor * 1.8) * (1.0 - rollTuck * 0.65)
        let headCenter = neck + bodyBasis.forward * headForwardOffset + bodyBasis.up * headUpOffset + dizzyHeadOffset

        let waitTilt = params.behavior == .waitThinking ? 0.22 : 0.0
        let meowLift = params.behavior == .meow ? 0.26 * actionBell : 0.0
        let headPitch: Double
        let headRoll: Double
        let effectiveHeadYaw: Double
        if isDizzy {
            // Keep face visible upward toward camera while body is flipped 180 deg belly-up
            headPitch = 0.24
            headRoll = 0.58 + sin(params.actionProgress * .pi * 8.0) * 0.16
            effectiveHeadYaw = AngleMath.normalizeAngle(params.bodyYaw + 0.32)
        } else {
            headPitch =
                params.headPitch -
                lieT * 0.12 -
                rollTuck * 0.42 +
                (params.behavior == .purr ? 0.14 : 0.0) +
                (params.behavior == .dragPounce ? 0.26 : 0.0) +
                (params.behavior == .waitThinking ? 0.08 : 0.0) +
                meowLift
            headRoll = params.headRoll + effectiveBodyRoll * 0.60 + waitTilt
            effectiveHeadYaw = params.headYaw
        }
        let headBasis = makeBasis(yaw: effectiveHeadYaw, pitch: headPitch, roll: headRoll)

        // Balanced expressive head with wide cheeks: headWidth = 22.2 (~1.73x torso width)
        let headRadius = 10.6
        let cheekRadius = 6.8
        let muzzleRadius = 4.2
        let cheekLateral = 4.3
        let headWidth = (cheekLateral + cheekRadius) * 2.0 // 22.2

        let leftCheek = headCenter + headBasis.forward * 1.4 + headBasis.left * cheekLateral - headBasis.up * 2.0
        let rightCheek = headCenter + headBasis.forward * 1.4 - headBasis.left * cheekLateral - headBasis.up * 2.0
        let muzzle = headCenter + headBasis.forward * 6.5 - headBasis.up * 2.4

        // Tall, alert pointed ears (~80-85% of face height, ~14.4 deg outward tilt)
        let earNormalBase = (headBasis.forward * 0.88 + headBasis.up * 0.34).normalized()
        let leftEar = CatEarPose(
            baseOuter: headCenter - headBasis.forward * 1.8 + headBasis.left * 9.4 + headBasis.up * 3.8,
            baseInner: headCenter + headBasis.forward * 1.8 + headBasis.left * 2.4 + headBasis.up * 8.8,
            tip: headCenter + headBasis.forward * 0.4 + headBasis.left * 10.4 + headBasis.up * 23.6,
            frontNormal: (earNormalBase + headBasis.left * 0.22).normalized()
        )
        let rightEar = CatEarPose(
            baseOuter: headCenter - headBasis.forward * 1.8 - headBasis.left * 9.4 + headBasis.up * 3.8,
            baseInner: headCenter + headBasis.forward * 1.8 - headBasis.left * 2.4 + headBasis.up * 8.8,
            tip: headCenter + headBasis.forward * 0.4 - headBasis.left * 10.4 + headBasis.up * 23.6,
            frontNormal: (earNormalBase - headBasis.left * 0.22).normalized()
        )

        // Front-lateral skull surface eye anchors with outward normals & orthogonal tangent frames
        let leftEye = makeEyeSurface(
            headCenter: headCenter,
            headRadius: headRadius,
            headForward: headBasis.forward,
            headLeft: headBasis.left,
            headUp: headBasis.up,
            sideSign: 1.0
        )
        let rightEye = makeEyeSurface(
            headCenter: headCenter,
            headRadius: headRadius,
            headForward: headBasis.forward,
            headLeft: headBasis.left,
            headUp: headBasis.up,
            sideSign: -1.0
        )

        // 4 x 3-Segment Articulated Feline Limbs (shoulder/hip -> elbow/knee -> wrist/hock -> paw)
        let frontUpper = 5.4
        let frontLower = 5.6
        let frontMetacarpal = 3.2
        let backUpper = 5.6
        let backLower = 5.8
        let backMetatarsal = 4.6
        let frontLegLen = frontUpper + frontLower + frontMetacarpal // 14.2
        let backLegLen = backUpper + backLower + backMetatarsal    // 16.0

        let frontPawRadius = 2.30
        let backPawRadius = 2.45
        let frontFloorZ = frontPawRadius
        let backFloorZ = backPawRadius

        // Horizontal ground-projected body axes for stable foot placement
        let horizForward = Vec3(x: cos(params.bodyYaw), y: sin(params.bodyYaw), z: 0)
        let horizLeft = Vec3(x: -sin(params.bodyYaw), y: cos(params.bodyYaw), z: 0)

        let frontShoulderShift =
            bodyBasis.forward * (pounceFactor * 1.4) +
            bodyBasis.up * (pawBothFactor * 1.8)
        let flRoot = chest + bodyBasis.left * 3.7 - bodyBasis.up * 2.0 + frontShoulderShift +
            (params.behavior == .pawLeft ? bodyBasis.up * (1.8 * actionBell) + bodyBasis.forward * (1.2 * actionBell) : .zero)
        let frRoot = chest - bodyBasis.left * 3.7 - bodyBasis.up * 2.0 + frontShoulderShift +
            (params.behavior == .pawRight ? bodyBasis.up * (1.8 * actionBell) + bodyBasis.forward * (1.2 * actionBell) : .zero)
        let blRoot = rump + bodyBasis.left * 4.0 - bodyBasis.up * 1.8
        let brRoot = rump - bodyBasis.left * 4.0 - bodyBasis.up * 1.8

        let flFoot = computePawTarget(
            isFront: true,
            isLeft: true,
            root: flRoot,
            horizForward: horizForward,
            horizLeft: horizLeft,
            bodyBasis: bodyBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            floorZ: frontFloorZ
        )
        let frFoot = computePawTarget(
            isFront: true,
            isLeft: false,
            root: frRoot,
            horizForward: horizForward,
            horizLeft: horizLeft,
            bodyBasis: bodyBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            floorZ: frontFloorZ
        )
        let blFoot = computePawTarget(
            isFront: false,
            isLeft: true,
            root: blRoot,
            horizForward: horizForward,
            horizLeft: horizLeft,
            bodyBasis: bodyBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            floorZ: backFloorZ
        )
        let brFoot = computePawTarget(
            isFront: false,
            isLeft: false,
            root: brRoot,
            horizForward: horizForward,
            horizLeft: horizLeft,
            bodyBasis: bodyBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            floorZ: backFloorZ
        )

        let flWrist = computeFrontWristTarget(
            root: flRoot,
            paw: flFoot,
            horizForward: horizForward,
            params: params,
            lieT: lieT,
            actionBell: actionBell,
            isSwiping: params.behavior == .pawLeft || params.behavior == .pawBoth,
            floorZ: frontFloorZ
        )
        let frWrist = computeFrontWristTarget(
            root: frRoot,
            paw: frFoot,
            horizForward: horizForward,
            params: params,
            lieT: lieT,
            actionBell: actionBell,
            isSwiping: params.behavior == .pawRight || params.behavior == .pawBoth,
            floorZ: frontFloorZ
        )
        let blHock = computeHindHockTarget(
            root: blRoot,
            paw: blFoot,
            horizForward: horizForward,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            floorZ: backFloorZ
        )
        let brHock = computeHindHockTarget(
            root: brRoot,
            paw: brFoot,
            horizForward: horizForward,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            floorZ: backFloorZ
        )

        let flStretch = (params.behavior == .pawLeft || params.behavior == .pawBoth) ? 2.2 * actionBell : (pounceFactor * 1.4)
        let frStretch = (params.behavior == .pawRight || params.behavior == .pawBoth) ? 2.2 * actionBell : (pounceFactor * 1.4)

        let flIK = AnalyticIK.solveTwoBone(
            root: flRoot,
            target: flWrist,
            upperLength: frontUpper + flStretch,
            lowerLength: frontLower + flStretch,
            poleDirection: (-bodyBasis.forward * 0.90 + bodyBasis.left * 0.22 - bodyBasis.up * 0.08).normalized()
        )
        let frIK = AnalyticIK.solveTwoBone(
            root: frRoot,
            target: frWrist,
            upperLength: frontUpper + frStretch,
            lowerLength: frontLower + frStretch,
            poleDirection: (-bodyBasis.forward * 0.90 - bodyBasis.left * 0.22 - bodyBasis.up * 0.08).normalized()
        )
        let blIK = AnalyticIK.solveTwoBone(
            root: blRoot,
            target: blHock,
            upperLength: backUpper,
            lowerLength: backLower,
            poleDirection: (bodyBasis.forward * 0.92 + bodyBasis.left * 0.24 + bodyBasis.up * 0.12).normalized()
        )
        let brIK = AnalyticIK.solveTwoBone(
            root: brRoot,
            target: brHock,
            upperLength: backUpper,
            lowerLength: backLower,
            poleDirection: (bodyBasis.forward * 0.92 - bodyBasis.left * 0.24 + bodyBasis.up * 0.12).normalized()
        )

        let tailRoot = rump - bodyBasis.forward * 4.8 + bodyBasis.up * 2.2
        let finalTailPoints: [Vec3]
        let finalTailRadii: [Double]
        if tailPoints.count == tailRadii.count && !tailPoints.isEmpty {
            finalTailPoints = tailPoints
            finalTailRadii = tailRadii
        } else {
            let fallback = TailSimulation()
            finalTailPoints = fallback.nodes
            finalTailRadii = fallback.radii
            _ = tailRoot
        }

        // Sleek yet cute feline trunk proportions (headWidth / standTorsoWidth ~ 1.73x)
        let sitWiden = max(sitT, pawBothFactor) * 0.55
        let ballPuff = rollTuck * 1.15
        let rumpRadius = 6.7 + sitWiden * 0.8 + lieT * 0.35 + ballPuff
        let torsoRadius = 6.4 + sitWiden * 0.7 + lieT * 0.30 - runFactor * 0.15 + ballPuff
        let chestRadius = 6.5 + sitWiden * 0.5 + lieT * 0.15 + ballPuff
        let neckRadius = 5.3 + sitWiden * 0.2 + lieT * 0.25

        let (spinePoints, spineRadii) = buildDenseSpine(
            rump: rump,
            torso: torso,
            chest: chest,
            neck: neck,
            rumpRadius: rumpRadius,
            torsoRadius: torsoRadius,
            chestRadius: chestRadius,
            neckRadius: neckRadius,
            sampleCount: 10
        )

        let shadowZ = 0.0
        let shadowRadiusX = 16.0 + lieT * 2.2 - sitT * 3.0 - rollHop * 0.45 + pounceFactor * 2.2
        let shadowRadiusY = 9.8 + lieT * 1.8 + sitT * 0.8 - rollHop * 0.35

        return CatSkeletonPose(
            behaviorState: params.behavior,
            expression: params.expression,
            bodyYaw: params.bodyYaw,
            headYaw: effectiveHeadYaw,
            bodyRoll: effectiveBodyRoll,
            elevationLift: liftZ,
            rump: rump,
            torso: torso,
            chest: chest,
            neck: neck,
            head: headCenter,
            muzzle: muzzle,
            leftCheek: leftCheek,
            rightCheek: rightCheek,
            spinePoints: spinePoints,
            spineRadii: spineRadii,
            bodyForward: bodyBasis.forward,
            bodyLeft: bodyBasis.left,
            bodyUp: bodyBasis.up,
            headForward: headBasis.forward,
            headLeft: headBasis.left,
            headUp: headBasis.up,
            leftEar: leftEar,
            rightEar: rightEar,
            leftEye: leftEye,
            rightEye: rightEye,
            frontLeftLeg: CatLimbPose(
                root: flRoot,
                joint: flIK.joint,
                ankle: flIK.endEffector,
                paw: flFoot,
                upperRadius: 2.55,
                midRadius: 2.05,
                lowerRadius: 1.80,
                pawRadius: frontPawRadius
            ),
            frontRightLeg: CatLimbPose(
                root: frRoot,
                joint: frIK.joint,
                ankle: frIK.endEffector,
                paw: frFoot,
                upperRadius: 2.55,
                midRadius: 2.05,
                lowerRadius: 1.80,
                pawRadius: frontPawRadius
            ),
            backLeftLeg: CatLimbPose(
                root: blRoot,
                joint: blIK.joint,
                ankle: blIK.endEffector,
                paw: blFoot,
                upperRadius: 3.25,
                midRadius: 2.25,
                lowerRadius: 1.85,
                pawRadius: backPawRadius
            ),
            backRightLeg: CatLimbPose(
                root: brRoot,
                joint: brIK.joint,
                ankle: brIK.endEffector,
                paw: brFoot,
                upperRadius: 3.25,
                midRadius: 2.25,
                lowerRadius: 1.85,
                pawRadius: backPawRadius
            ),
            tailPoints: finalTailPoints,
            tailRadii: finalTailRadii,
            eyeOpenness: params.eyeOpenness,
            gazeOffset: params.gazeOffset,
            rumpRadius: rumpRadius,
            torsoRadius: torsoRadius,
            chestRadius: chestRadius,
            headRadius: headRadius,
            cheekRadius: cheekRadius,
            muzzleRadius: muzzleRadius,
            headWidth: headWidth,
            frontLegLength: frontLegLen,
            backLegLength: backLegLen,
            actionProgress: params.actionProgress,
            shadowCenter: Vec3(x: 0, y: 0, z: shadowZ),
            shadowRadiusX: max(8.0, shadowRadiusX),
            shadowRadiusY: max(6.0, shadowRadiusY)
        )
    }

    /// Computes a front-lateral skull eye anchor (`±36°` from `headForward`) and its orthogonal tangent frame.
    public static func makeEyeSurface(
        headCenter: Vec3,
        headRadius: Double,
        headForward: Vec3,
        headLeft: Vec3,
        headUp: Vec3,
        sideSign: Double
    ) -> CatEyeSurfacePose {
        let yawOffset = 36.0 * .pi / 180.0
        let elevOffset = 2.0 * .pi / 180.0
        let cosY = cos(yawOffset)
        let sinY = sin(yawOffset)
        let cosE = cos(elevOffset)
        let sinE = sin(elevOffset)

        let normal = (
            headForward * (cosE * cosY) +
            headLeft * (cosE * sinY * sideSign) +
            headUp * sinE
        ).normalized(fallback: headForward)

        let tangentU = headUp.cross(normal).normalized(fallback: headLeft)
        let tangentV = normal.cross(tangentU).normalized(fallback: headUp)
        let position = headCenter + normal * (headRadius * 0.98)
        return CatEyeSurfacePose(
            position: position,
            normal: normal,
            tangentU: tangentU,
            tangentV: tangentV
        )
    }

    /// Generates a smooth high-density Catmull-Rom 3D spine from `rump` through `torso` & `chest` to `neck`.
    public static func buildDenseSpine(
        rump: Vec3,
        torso: Vec3,
        chest: Vec3,
        neck: Vec3,
        rumpRadius: Double,
        torsoRadius: Double,
        chestRadius: Double,
        neckRadius: Double,
        sampleCount: Int = 10
    ) -> (points: [Vec3], radii: [Double]) {
        let count = max(6, sampleCount)
        let anchors = [rump, torso, chest, neck]
        let anchorRadii = [rumpRadius, torsoRadius, chestRadius, neckRadius]
        let pBefore = rump + (rump - torso) * 0.45
        let pAfter = neck + (neck - chest) * 0.45
        let rBefore = rumpRadius
        let rAfter = neckRadius

        let extendedPts = [pBefore] + anchors + [pAfter]
        let extendedRadii = [rBefore] + anchorRadii + [rAfter]

        var points: [Vec3] = []
        var radii: [Double] = []
        points.reserveCapacity(count)
        radii.reserveCapacity(count)

        let segments = 3 // [rump->torso, torso->chest, chest->neck]
        for i in 0..<count {
            let tGlobal = Double(i) / Double(count - 1)
            let scaled = tGlobal * Double(segments)
            let seg = min(segments - 1, max(0, Int(floor(scaled))))
            let u = AngleMath.clamp(scaled - Double(seg), min: 0.0, max: 1.0)

            let p0 = extendedPts[seg]
            let p1 = extendedPts[seg + 1]
            let p2 = extendedPts[seg + 2]
            let p3 = extendedPts[seg + 3]

            let u2 = u * u
            let u3 = u2 * u
            let pt = 0.5 * (
                (2.0 * p1) +
                (-p0 + p2) * u +
                (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2 +
                (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3
            )

            let r0 = extendedRadii[seg]
            let r1 = extendedRadii[seg + 1]
            let r2 = extendedRadii[seg + 2]
            let r3 = extendedRadii[seg + 3]
            let rawR = 0.5 * (
                (2.0 * r1) +
                (-r0 + r2) * u +
                (2.0 * r0 - 5.0 * r1 + 4.0 * r2 - r3) * u2 +
                (-r0 + 3.0 * r1 - 3.0 * r2 + r3) * u3
            )
            let minAnchorR = min(r1, r2) * 0.92
            let maxAnchorR = max(r1, r2) * 1.06
            let clampedR = AngleMath.clamp(rawR.isFinite ? rawR : r1, min: max(1.0, minAnchorR), max: maxAnchorR)

            points.append(pt.isFinite ? pt : p1)
            radii.append(clampedR)
        }
        return (points, radii)
    }

    /// Computes the tail root attachment point in cat-centered 3D space.
    public static func tailRootPoint(bodyYaw: Double, sitBlend: Double, lieBlend: Double, elevationLift: Double, breathPhase: Double) -> Vec3 {
        let sitT = AngleMath.smoothstep(sitBlend)
        let lieT = AngleMath.smoothstep(lieBlend)
        let standT = max(0.0, 1.0 - max(sitT, lieT))
        let breath = sin(breathPhase) * (0.30 + lieT * 0.30)
        let bodyPitch = sitT * 0.56 - lieT * 0.05
        let basis = makeBasis(yaw: bodyYaw, pitch: bodyPitch, roll: 0)
        let centerHeight = standT * 14.5 + sitT * 14.2 + lieT * 6.9 + elevationLift + breath * 0.35
        let spineOrigin = Vec3(x: 0, y: 0, z: centerHeight)
        let curlSide = lieT * 2.2
        let rump = spineOrigin - basis.forward * (10.8 * (1.0 - sitT * 0.15)) + basis.left * (curlSide * 0.65) + basis.up * (standT * 0.6 - sitT * 0.8)
        return rump - basis.forward * 4.8 + basis.up * 2.2
    }

    private static func computeFrontWristTarget(
        root: Vec3,
        paw: Vec3,
        horizForward: Vec3,
        params: Parameters,
        lieT: Double,
        actionBell: Double,
        isSwiping: Bool,
        floorZ: Double
    ) -> Vec3 {
        if params.behavior == .roll {
            return Vec3.lerp(root, paw, t: 0.55)
        }
        if params.behavior == .dizzy {
            return Vec3.lerp(root, paw, t: 0.58) - horizForward * 1.1
        }
        let swipeReduce = isSwiping ? (0.45 * actionBell) : 0.0
        let backOffset = 2.6 * (1.0 - swipeReduce)
        let upOffset = 1.75 * (1.0 - 0.72 * lieT) * (1.0 - swipeReduce)
        var wrist = paw - horizForward * backOffset + Vec3(x: 0, y: 0, z: upOffset)
        wrist.z = max(floorZ, wrist.z)
        return wrist
    }

    private static func computeHindHockTarget(
        root: Vec3,
        paw: Vec3,
        horizForward: Vec3,
        params: Parameters,
        standT: Double,
        sitT: Double,
        lieT: Double,
        floorZ: Double
    ) -> Vec3 {
        if params.behavior == .roll {
            return Vec3.lerp(root, paw, t: 0.55)
        }
        if params.behavior == .dizzy {
            return Vec3.lerp(root, paw, t: 0.56) - horizForward * 1.3
        }
        let standOffset = -horizForward * 3.4 + Vec3(x: 0, y: 0, z: 3.4)
        let sitOffset = -horizForward * 4.4 + Vec3(x: 0, y: 0, z: 0.8)
        let lieOffset = -horizForward * 3.4 + Vec3(x: 0, y: 0, z: 0.6)
        let offset = standOffset * standT + sitOffset * sitT + lieOffset * lieT
        var hock = paw + offset
        hock.z = max(floorZ, hock.z)
        return hock
    }

    private static func computePawTarget(
        isFront: Bool,
        isLeft: Bool,
        root: Vec3,
        horizForward: Vec3,
        horizLeft: Vec3,
        bodyBasis: (forward: Vec3, left: Vec3, up: Vec3),
        params: Parameters,
        standT: Double,
        sitT: Double,
        lieT: Double,
        floorZ: Double
    ) -> Vec3 {
        let sideSign = isLeft ? 1.0 : -1.0

        // Belly-up dizzy: all 4 paws kick up into the air
        if params.behavior == .dizzy {
            let phaseOffset = (isFront ? 0.0 : .pi * 0.55) + (isLeft ? 0.0 : .pi)
            let kick = sin(params.actionProgress * .pi * 12.0 + phaseOffset) * 1.9
            let sway = cos(params.actionProgress * .pi * 10.0 + phaseOffset) * 1.2
            return root +
                Vec3(x: 0, y: 0, z: 8.6 + kick) +
                horizForward * (isFront ? 2.6 : -2.6) +
                horizLeft * (sideSign * 2.0 + sway)
        }

        // Drag Pounce: low chest, both front paws stretched straight ahead, hind legs braced back
        if params.behavior == .dragPounce {
            if isFront {
                return horizForward * 17.5 + horizLeft * (3.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                return horizForward * -12.4 + horizLeft * (4.4 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            }
        }

        // Upright feline stance on floor with clean forward-reaching paws
        let standForward = isFront ? 10.2 : -9.6
        let standSide = (isFront ? 3.5 : 4.1) * sideSign
        var pos = horizForward * standForward + horizLeft * standSide + Vec3(x: 0, y: 0, z: floorZ)

        // Pronounced athletic feline stride & paw lift when walking or galloping
        if params.behavior == .walk || params.behavior == .run {
            let isRun = params.behavior == .run
            let offset: Double
            if isRun {
                // Bounding gallop: front pair vs hind pair
                offset = isFront ? (isLeft ? 0.0 : 0.35) : (isLeft ? .pi : .pi + 0.35)
            } else {
                // Diagonal trot/walk
                offset = (isFront == isLeft) ? 0.0 : .pi
            }
            let phase = params.gaitPhase + offset
            let stride = isRun ? 8.2 : 5.6
            let liftHeight = isRun ? 6.2 : 4.6
            let swing = cos(phase) * stride
            let lift = max(0.0, sin(phase)) * liftHeight
            pos = pos + horizForward * swing + Vec3(x: 0, y: 0, z: lift)
        }

        // Blend sitting & lying tucked positions
        if sitT > 0.001 {
            let sitPos: Vec3
            if isFront {
                sitPos = horizForward * 7.8 + horizLeft * (3.3 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                sitPos = horizForward * -3.6 + horizLeft * (5.1 * sideSign) + Vec3(x: 0, y: 0, z: floorZ + 0.2)
            }
            pos = Vec3.lerp(pos, sitPos, t: sitT)
        }

        if lieT > 0.001 {
            let liePos: Vec3
            if isFront {
                liePos = horizForward * 12.2 + horizLeft * (3.0 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                liePos = horizForward * -6.4 + horizLeft * (4.8 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            }
            pos = Vec3.lerp(pos, liePos, t: lieT)
        }

        // Roll: tuck paws tightly against the rolling wool-ball body
        if params.behavior == .roll {
            let kick = sin(params.actionProgress * .pi * 4.0 + (isLeft ? 0 : .pi)) * 0.9
            let tucked = root - bodyBasis.up * (4.2 + kick) + bodyBasis.forward * (isFront ? 2.0 : -2.0)
            return tucked
        }

        // High-amplitude paw swipe action (left / right / both)
        let shouldSwipe: Bool = isFront && (
            (isLeft && (params.behavior == .pawLeft || params.behavior == .pawBoth)) ||
            (!isLeft && (params.behavior == .pawRight || params.behavior == .pawBoth))
        )
        if shouldSwipe {
            let swipeBell = sin(AngleMath.clamp(params.actionProgress, min: 0, max: 1) * .pi)
            let reachDir = params.pawTargetDirectionLocal.normalized(fallback: horizForward)
            if params.behavior == .pawBoth {
                // Both front paws raised high overhead/forward like an excited pounce-cheer
                let highBoth = root + reachDir * (6.8 * swipeBell) + horizLeft * (sideSign * 2.4 * swipeBell) + Vec3(x: 0, y: 0, z: 11.4 * swipeBell)
                pos = Vec3.lerp(pos, highBoth, t: swipeBell)
            } else {
                // High diagonal forward-upward swipe clearly reading left vs right
                let highSingle = root + reachDir * (8.4 * swipeBell) + horizLeft * (sideSign * 2.8 * swipeBell) + Vec3(x: 0, y: 0, z: 10.2 * swipeBell)
                pos = Vec3.lerp(pos, highSingle, t: swipeBell)
            }
        }

        // Keep feet above ground during standing/walking/sitting/lying
        if params.behavior != .roll {
            pos.z = max(floorZ, pos.z)
        }
        _ = standT
        return pos
    }
}
