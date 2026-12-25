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

/// Solved 2-bone limb joint chain in cat-local 3D space.
public struct CatLimbPose: Sendable, Equatable {
    public var root: Vec3
    public var joint: Vec3
    public var paw: Vec3
    public var upperRadius: Double
    public var lowerRadius: Double
    public var pawRadius: Double

    public init(
        root: Vec3,
        joint: Vec3,
        paw: Vec3,
        upperRadius: Double = 2.95,
        lowerRadius: Double = 2.65,
        pawRadius: Double = 3.05
    ) {
        self.root = root
        self.joint = joint
        self.paw = paw
        self.upperRadius = upperRadius
        self.lowerRadius = lowerRadius
        self.pawRadius = pawRadius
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

    // 3D ears
    public var leftEar: CatEarPose
    public var rightEar: CatEarPose

    // 4 IK limbs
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
        headWidth: Double = 26.0,
        frontLegLength: Double = 8.2,
        backLegLength: Double = 9.1,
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

    public init(nodeCount: Int = TailSimulation.defaultNodeCount, segmentLength: Double = 2.65) {
        let count = max(8, nodeCount)
        let segLen = max(1.0, segmentLength)
        let computedRadii: [Double] = (0..<count).map { index in
            let t = Double(index) / Double(max(1, count - 1))
            // Lush 2.5:1 tapered conical tail (4.5 root -> 1.8 rounded tip)
            return max(1.8, 4.5 - 2.7 * pow(t, 0.92) + max(0.0, sin(t * .pi)) * 0.25)
        }
        self.nodeCount = count
        self.segmentLength = segLen
        self.radii = computedRadii
        self.nodes = (0..<count).map { index in
            let r = computedRadii[index]
            return Vec3(x: -9.5 - Double(index) * segLen, y: 0, z: max(r, 8.5))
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
                // Raised happy question-mark curve with energetic wag
                let sway = sin(tailPhase * 2.4 - t * 2.2) * (0.38 + t * 0.25)
                let lift = 0.76 - t * 0.32
                let back = -0.56 - t * 0.2
                dirLocal = (
                    bodyForward * back +
                    bodyLeft * sway +
                    bodyUp * lift
                ).normalized()

            case .dragPounce:
                // Tail raised high behind pouncing hips with playful flicking tip
                let tipFlick = pow(t, 1.35) * sin(tailPhase * 3.1 - t * 1.8) * 0.44
                let lift = 0.94 - t * 0.18
                let back = -0.52 - t * 0.22
                dirLocal = (
                    bodyForward * back +
                    bodyLeft * tipFlick +
                    bodyUp * lift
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
                let sway = sin(tailPhase * 1.6 - t * 2.4) * (0.22 + t * 0.20)
                let lift = 0.38 + sin(t * .pi) * 0.26
                dirLocal = (
                    -bodyForward * 0.92 +
                    bodyLeft * sway +
                    bodyUp * lift
                ).normalized()

            default:
                // Graceful elevated S-curve swaying playfully
                let sway = sin(tailPhase - t * 2.3) * (0.25 + t * 0.24)
                let lift = 0.72 - t * 0.30 + sin(t * .pi * 1.25) * 0.26
                dirLocal = (
                    -bodyForward * (0.68 + t * 0.18) +
                    bodyLeft * sway +
                    bodyUp * lift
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
            runFactor * gallopWave * 0.15 -
            lieT * 0.06 -
            pounceFactor * 0.34 +
            pawSidePitch +
            pawBothFactor * 0.50

        let effectiveBodyRoll = params.bodyRoll + purrSway + pawLeftRoll + pawRightRoll
        let bodyBasis = makeBasis(yaw: params.bodyYaw, pitch: bodyPitch, roll: effectiveBodyRoll)

        let stretch = 1.0 + runFactor * 0.14 - sitT * 0.10 - rollTuck * 0.40 + pounceFactor * 0.06
        let liftZ = standT * (walkBounce + runBounce) + purrBounce + rollHop + meowBounce + pawBothFactor * 2.2

        // Compact chubby body height aligned with short stubby legs
        let baseCenterHeight =
            isDizzy
            ? 8.2
            : (standT * 8.4 + sitT * 10.2 + lieT * 5.8 - pounceFactor * 0.9 + liftZ + breathOffset * 0.35)
        let centerHeight = max(5.6, baseCenterHeight)

        let spineOrigin = Vec3(x: 0, y: 0, z: centerHeight)
        let curlSide = lieT * 2.3

        let rump = spineOrigin - bodyBasis.forward * (6.8 * stretch) + bodyBasis.left * (curlSide * 0.65) - bodyBasis.up * (sitT * 2.4)
        let torso = spineOrigin + bodyBasis.up * (0.4 + breathOffset * 0.30) - bodyBasis.left * (curlSide * 0.2)
        let chest = spineOrigin + bodyBasis.forward * (6.0 * stretch) + bodyBasis.up * (0.9 + sitT * 1.2) + bodyBasis.left * (curlSide * 0.35)
        let neck = chest + bodyBasis.forward * (1.8 * (1.0 - rollTuck * 0.45)) + bodyBasis.up * (2.6 - lieT * 1.3 - rollTuck * 1.2)

        // Head orientation: upright & expressive; when dizzy (belly-up), tilt head sideways resting softly so dizzy eyes face camera
        let dizzyHeadOffset = isDizzy
            ? Vec3(
                x: cos(params.actionProgress * .pi * 10.0) * 1.3,
                y: sin(params.actionProgress * .pi * 10.0) * 1.3,
                z: 3.4
            )
            : .zero

        let headForwardOffset = (standT * 3.1 + sitT * 1.9 + lieT * 2.6 + pounceFactor * 1.5) * (1.0 - rollTuck * 0.55)
        let headUpOffset = (standT * 4.5 + sitT * 5.3 + lieT * 0.3 - lieT * 1.0 - pounceFactor * 1.8) * (1.0 - rollTuck * 0.65)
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
                lieT * 0.14 -
                rollTuck * 0.42 +
                (params.behavior == .purr ? 0.14 : 0.0) +
                (params.behavior == .dragPounce ? 0.28 : 0.0) +
                (params.behavior == .waitThinking ? 0.08 : 0.0) +
                meowLift
            headRoll = params.headRoll + effectiveBodyRoll * 0.60 + waitTilt
            effectiveHeadYaw = params.headYaw
        }
        let headBasis = makeBasis(yaw: effectiveHeadYaw, pitch: headPitch, roll: headRoll)

        // Big round head & wide cheeks: headWidth ~ 26.0 (1.6-1.8x torso width)
        let headRadius = 12.2
        let cheekRadius = 7.8
        let muzzleRadius = 4.6
        let cheekLateral = 5.2
        let headWidth = (cheekLateral + cheekRadius) * 2.0 // 26.0

        let leftCheek = headCenter + headBasis.forward * 1.6 + headBasis.left * cheekLateral - headBasis.up * 2.3
        let rightCheek = headCenter + headBasis.forward * 1.6 - headBasis.left * cheekLateral - headBasis.up * 2.3
        let muzzle = headCenter + headBasis.forward * 7.1 - headBasis.up * 2.7

        // Tall, wide-based pointed ears (54.5% of head height, ~14.8 deg outward tilt)
        let earNormalBase = (headBasis.forward * 0.88 + headBasis.up * 0.34).normalized()
        let leftEar = CatEarPose(
            baseOuter: headCenter - headBasis.forward * 2.4 + headBasis.left * 10.6 + headBasis.up * 4.5,
            baseInner: headCenter + headBasis.forward * 2.4 + headBasis.left * 3.0 + headBasis.up * 9.8,
            tip: headCenter + headBasis.forward * 0.6 + headBasis.left * 10.2 + headBasis.up * 20.0,
            frontNormal: (earNormalBase + headBasis.left * 0.22).normalized()
        )
        let rightEar = CatEarPose(
            baseOuter: headCenter - headBasis.forward * 2.4 - headBasis.left * 10.6 + headBasis.up * 4.5,
            baseInner: headCenter + headBasis.forward * 2.4 - headBasis.left * 3.0 + headBasis.up * 9.8,
            tip: headCenter + headBasis.forward * 0.6 - headBasis.left * 10.2 + headBasis.up * 20.0,
            frontNormal: (earNormalBase - headBasis.left * 0.22).normalized()
        )

        // 4 x 2-Bone Analytic IK Limbs (total length <= 0.5 * headWidth; front thinner, back thicker)
        let frontUpper = 4.2
        let frontLower = 4.0
        let backUpper = 4.7
        let backLower = 4.4
        let frontLegLen = frontUpper + frontLower // 8.2 <= 13.0
        let backLegLen = backUpper + backLower    // 9.1 <= 13.0

        let frontPawRadius = 3.05
        let backPawRadius = 3.25
        let frontFloorZ = frontPawRadius
        let backFloorZ = backPawRadius

        // Horizontal ground-projected body axes for stable foot placement
        let horizForward = Vec3(x: cos(params.bodyYaw), y: sin(params.bodyYaw), z: 0)
        let horizLeft = Vec3(x: -sin(params.bodyYaw), y: cos(params.bodyYaw), z: 0)

        let frontShoulderShift =
            bodyBasis.forward * (pounceFactor * 1.6) +
            bodyBasis.up * (pawBothFactor * 1.5)
        let flRoot = chest + bodyBasis.left * 4.2 - bodyBasis.up * 2.2 + frontShoulderShift +
            (params.behavior == .pawLeft ? bodyBasis.up * (1.6 * actionBell) + bodyBasis.forward * (1.4 * actionBell) : .zero)
        let frRoot = chest - bodyBasis.left * 4.2 - bodyBasis.up * 2.2 + frontShoulderShift +
            (params.behavior == .pawRight ? bodyBasis.up * (1.6 * actionBell) + bodyBasis.forward * (1.4 * actionBell) : .zero)
        let blRoot = rump + bodyBasis.left * 4.5 - bodyBasis.up * 2.0
        let brRoot = rump - bodyBasis.left * 4.5 - bodyBasis.up * 2.0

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

        // Subtle dynamic action stretch while strictly staying <= 0.5 * headWidth (13.0)
        let flStretch = (params.behavior == .pawLeft || params.behavior == .pawBoth) ? 1.3 * actionBell : (pounceFactor * 1.2)
        let frStretch = (params.behavior == .pawRight || params.behavior == .pawBoth) ? 1.3 * actionBell : (pounceFactor * 1.2)

        let flIK = AnalyticIK.solveTwoBone(
            root: flRoot,
            target: flFoot,
            upperLength: frontUpper + flStretch,
            lowerLength: frontLower + flStretch,
            poleDirection: (-bodyBasis.forward * 0.85 + bodyBasis.left * 0.30 - bodyBasis.up * 0.15).normalized()
        )
        let frIK = AnalyticIK.solveTwoBone(
            root: frRoot,
            target: frFoot,
            upperLength: frontUpper + frStretch,
            lowerLength: frontLower + frStretch,
            poleDirection: (-bodyBasis.forward * 0.85 - bodyBasis.left * 0.30 - bodyBasis.up * 0.15).normalized()
        )
        let blIK = AnalyticIK.solveTwoBone(
            root: blRoot,
            target: blFoot,
            upperLength: backUpper,
            lowerLength: backLower,
            poleDirection: (bodyBasis.forward * 0.88 + bodyBasis.left * 0.32 + bodyBasis.up * 0.15).normalized()
        )
        let brIK = AnalyticIK.solveTwoBone(
            root: brRoot,
            target: brFoot,
            upperLength: backUpper,
            lowerLength: backLower,
            poleDirection: (bodyBasis.forward * 0.88 - bodyBasis.left * 0.32 + bodyBasis.up * 0.15).normalized()
        )

        let tailRoot = rump - bodyBasis.forward * 4.0 + bodyBasis.up * 1.6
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

        // Torso widens slightly when sitting / waitThinking / rearing upright, maintaining 1.6-1.8x head-to-trunk ratio
        let sitWiden = max(sitT, pawBothFactor) * 0.60
        let ballPuff = rollTuck * 1.15
        let rumpRadius = 7.6 + sitWiden * 1.1 + lieT * 0.40 + ballPuff
        let torsoRadius = 7.4 + sitWiden + lieT * 0.35 - runFactor * 0.15 + ballPuff
        let chestRadius = 7.5 + sitWiden * 0.7 + lieT * 0.15 + ballPuff
        let neckRadius = 6.5 + sitWiden * 0.3 + lieT * 0.25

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
        let shadowRadiusX = 14.5 + lieT * 2.2 - sitT * 2.6 - rollHop * 0.45 + pounceFactor * 2.0
        let shadowRadiusY = 10.2 + lieT * 1.8 + sitT * 0.8 - rollHop * 0.35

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
            frontLeftLeg: CatLimbPose(
                root: flRoot,
                joint: flIK.joint,
                paw: flIK.endEffector,
                upperRadius: 2.95,
                lowerRadius: 2.65,
                pawRadius: frontPawRadius
            ),
            frontRightLeg: CatLimbPose(
                root: frRoot,
                joint: frIK.joint,
                paw: frIK.endEffector,
                upperRadius: 2.95,
                lowerRadius: 2.65,
                pawRadius: frontPawRadius
            ),
            backLeftLeg: CatLimbPose(
                root: blRoot,
                joint: blIK.joint,
                paw: blIK.endEffector,
                upperRadius: 3.55,
                lowerRadius: 3.05,
                pawRadius: backPawRadius
            ),
            backRightLeg: CatLimbPose(
                root: brRoot,
                joint: brIK.joint,
                paw: brIK.endEffector,
                upperRadius: 3.55,
                lowerRadius: 3.05,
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
        let bodyPitch = sitT * 0.56 - lieT * 0.06
        let basis = makeBasis(yaw: bodyYaw, pitch: bodyPitch, roll: 0)
        let centerHeight = standT * 8.4 + sitT * 10.2 + lieT * 5.8 + elevationLift + breath * 0.35
        let spineOrigin = Vec3(x: 0, y: 0, z: centerHeight)
        let curlSide = lieT * 2.3
        let rump = spineOrigin - basis.forward * (6.8 * (1.0 - sitT * 0.10)) + basis.left * (curlSide * 0.65) - basis.up * (sitT * 2.4)
        return rump - basis.forward * 4.0 + basis.up * 1.6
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

        // Belly-up dizzy: all 4 stubby paws kick helplessly up into the air
        if params.behavior == .dizzy {
            let phaseOffset = (isFront ? 0.0 : .pi * 0.55) + (isLeft ? 0.0 : .pi)
            let kick = sin(params.actionProgress * .pi * 12.0 + phaseOffset) * 1.6
            let sway = cos(params.actionProgress * .pi * 10.0 + phaseOffset) * 1.1
            return root +
                Vec3(x: 0, y: 0, z: 6.2 + kick) +
                horizForward * (isFront ? 2.1 : -2.1) +
                horizLeft * (sideSign * 1.9 + sway)
        }

        // Drag Pounce: low chest, both front paws stretched straight ahead, hind legs braced back
        if params.behavior == .dragPounce {
            if isFront {
                return horizForward * 13.8 + horizLeft * (3.4 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                return horizForward * -8.8 + horizLeft * (4.7 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            }
        }

        // Compact standing stance on floor
        let standForward = isFront ? 7.0 : -7.2
        let standSide = (isFront ? 4.0 : 4.5) * sideSign
        var pos = horizForward * standForward + horizLeft * standSide + Vec3(x: 0, y: 0, z: floorZ)

        // Bouncy gait swing when walking or running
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
            let stride = isRun ? 6.0 : 4.2
            let liftHeight = isRun ? 4.5 : 3.2
            let swing = cos(phase) * stride
            let lift = max(0.0, sin(phase)) * liftHeight
            pos = pos + horizForward * swing + Vec3(x: 0, y: 0, z: lift)
        }

        // Blend sitting & lying tucked positions
        if sitT > 0.001 {
            let sitPos: Vec3
            if isFront {
                sitPos = horizForward * 6.4 + horizLeft * (3.6 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                sitPos = horizForward * -2.8 + horizLeft * (5.6 * sideSign) + Vec3(x: 0, y: 0, z: floorZ + 0.2)
            }
            pos = Vec3.lerp(pos, sitPos, t: sitT)
        }

        if lieT > 0.001 {
            let liePos: Vec3
            if isFront {
                liePos = horizForward * 8.6 + horizLeft * (3.3 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                liePos = horizForward * -4.6 + horizLeft * (5.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            }
            pos = Vec3.lerp(pos, liePos, t: lieT)
        }

        // Roll: tuck stubby paws tightly against the rolling wool-ball body
        if params.behavior == .roll {
            let kick = sin(params.actionProgress * .pi * 4.0 + (isLeft ? 0 : .pi)) * 0.9
            let tucked = root - bodyBasis.up * (4.0 + kick) + bodyBasis.forward * (isFront ? 1.8 : -1.8)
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
                let highBoth = root + reachDir * (5.8 * swipeBell) + horizLeft * (sideSign * 2.2 * swipeBell) + Vec3(x: 0, y: 0, z: 9.8 * swipeBell)
                pos = Vec3.lerp(pos, highBoth, t: swipeBell)
            } else {
                // High diagonal forward-upward swipe clearly reading left vs right
                let highSingle = root + reachDir * (7.2 * swipeBell) + horizLeft * (sideSign * 2.6 * swipeBell) + Vec3(x: 0, y: 0, z: 8.6 * swipeBell)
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
