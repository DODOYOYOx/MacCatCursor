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
    case wakeUp
    case pawLeft
    case pawRight
    case pawBoth
    case roll
    case dragPounce
    case purr
    case dizzy
    case stretch
    case meow

    public var id: String { rawValue }

    public var isOneShotAction: Bool {
        switch self {
        case .pawLeft, .pawRight, .pawBoth, .roll, .purr, .dizzy, .meow, .wakeUp, .stretch:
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
    public var pelvisYaw: Double
    public var chestYaw: Double
    public var neckYaw: Double
    public var headYaw: Double
    public var bodyRoll: Double
    public var squashStretch: Double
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
        pelvisYaw: Double? = nil,
        chestYaw: Double? = nil,
        neckYaw: Double? = nil,
        headYaw: Double,
        headPitch: Double = 0.0,
        bodyRoll: Double,
        squashStretch: Double = 1.0,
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
        headWidth: Double = 42.6,
        frontLegLength: Double = 20.4,
        backLegLength: Double = 22.8,
        actionProgress: Double = 0.0,
        shadowCenter: Vec3,
        shadowRadiusX: Double,
        shadowRadiusY: Double
    ) {
        self.behaviorState = behaviorState
        self.expression = expression
        self.bodyYaw = bodyYaw
        self.pelvisYaw = pelvisYaw ?? bodyYaw
        self.chestYaw = chestYaw ?? bodyYaw
        self.neckYaw = neckYaw ?? bodyYaw
        self.headYaw = headYaw
        self.bodyRoll = bodyRoll
        self.squashStretch = AngleMath.clamp(squashStretch, min: 0.87, max: 1.15)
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
        _ = headPitch
    }
}

/// 10-node continuous 3D tail physics simulation with inertia, posture target curve,
/// segment-length constraint relaxation, and floor collision (`z >= radius`).
/// 几何比例思路参考 MIT 开源独立实现。
public struct TailSimulation: Sendable, Equatable {
    public static let defaultNodeCount = 10

    public let nodeCount: Int
    public let segmentLength: Double
    public private(set) var nodes: [Vec3]
    public private(set) var velocities: [Vec3]
    public let radii: [Double]

    public init(nodeCount: Int = TailSimulation.defaultNodeCount, segmentLength: Double = 5.6) {
        let count = max(8, nodeCount)
        let segLen = max(1.0, segmentLength)
        let computedRadii: [Double] = (0..<count).map { index in
            let t = Double(index) / Double(max(1, count - 1))
            // Smooth uniform toy feline tail tapering from 4.6 root to 2.38 rounded tip
            return max(2.38, 4.6 - 2.22 * pow(t, 0.92))
        }
        self.nodeCount = count
        self.segmentLength = segLen
        self.radii = computedRadii
        self.nodes = (0..<count).map { index in
            let r = computedRadii[index]
            return Vec3(x: -22.5 - Double(index) * segLen, y: 0, z: max(r, 26.0))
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
        deltaTime: Double,
        pelvisYawVelocity: Double = 0.0,
        tailRippleEnergy: Double = 0.0,
        tailRipplePhase: Double = 0.0,
        actionProgress: Double = 0.0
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
            behavior: behavior,
            pelvisYawVelocity: pelvisYawVelocity,
            tailRippleEnergy: tailRippleEnergy,
            tailRipplePhase: tailRipplePhase,
            actionProgress: actionProgress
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
        behavior: CatBehaviorState,
        pelvisYawVelocity: Double = 0.0,
        tailRippleEnergy: Double = 0.0,
        tailRipplePhase: Double = 0.0,
        actionProgress: Double = 0.0
    ) -> [Vec3] {
        var result: [Vec3] = []
        result.reserveCapacity(nodeCount)
        result.append(root)

        let turnLag = AngleMath.clamp(-pelvisYawVelocity * 0.075, min: -0.45, max: 0.45)
        let rippleAmp = AngleMath.clamp(tailRippleEnergy, min: 0.0, max: 1.0)

        var cursor = root
        for i in 1..<nodeCount {
            let t = Double(i) / Double(nodeCount - 1)
            // Progressive S-wave envelope: grows smoothly from tail root toward tip
            let ampScale = 0.08 + 0.22 * pow(t, 1.15)
            let postStopRipple = rippleAmp * sin(tailRipplePhase - t * 3.2) * (0.10 + t * 0.26)
            let turnWhip = turnLag * (0.35 + t * 0.65)
            let dirLocal: Vec3
            switch behavior {
            case .sleep, .lieDown:
                // Cozy curl wrapping snugly around the hip/flank near ground without poking past cheek
                let curlAngle = 0.55 + t * 1.48
                let wag = sin(tailPhase * 0.6 - t * 1.6) * 0.05 + postStopRipple * 0.45
                let side = sin(curlAngle + wag)
                let back = -cos(curlAngle + wag)
                dirLocal = (
                    bodyForward * back * 0.85 +
                    bodyLeft * side * 0.96 -
                    bodyUp * (0.48 * (1.0 - t))
                ).normalized()

            case .sit, .waitThinking:
                // Curve gently around the wide hip along the floor with subtle post-sit ripple decay
                let sweep = 0.96 + t * 1.48
                let wag = sin(tailPhase * 1.1 - t * 2.2) * (0.09 + t * 0.08) + postStopRipple * 0.75
                dirLocal = (
                    -bodyForward * cos(sweep + wag) +
                    bodyLeft * sin(sweep + wag) * 1.06 -
                    bodyUp * (0.48 * (1.0 - t))
                ).normalized()

            case .wakeUp:
                // Smoothly uncurl & lift tail from resting floor curve toward upright J-curve
                let liftProg = AngleMath.smoothstep(AngleMath.clamp(actionProgress, min: 0.0, max: 1.0))
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.12) / 0.62, min: 0.0, max: 1.0))
                let standLift = AngleMath.lerp(0.10, 1.50, t: u)
                let liftAngle = AngleMath.lerp(-0.22, standLift, t: liftProg)
                let sway = sin(tailPhase * 1.3 - t * 2.4) * ampScale + turnWhip
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * sway +
                    bodyUp * sin(liftAngle)
                ).normalized()

            case .stretch:
                // High lifted tail during classic feline stretch with gentle tip quiver
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.08) / 0.54, min: 0.0, max: 1.0))
                let liftAngle = AngleMath.lerp(0.32, 1.62, t: u) + max(0.0, (t - 0.70) / 0.30) * 0.24
                let quiver = sin(tailPhase * 2.4 - t * 2.6) * (0.06 + t * 0.14)
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * quiver +
                    bodyUp * sin(liftAngle)
                ).normalized()

            case .purr:
                // Tall joyful J-curve with lively swaying upper hook while turning happily in place
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.10) / 0.62, min: 0.0, max: 1.0))
                let liftAngle = AngleMath.lerp(0.14, 1.54, t: u)
                let sway = sin(tailPhase * 2.2 - t * 2.6) * (0.12 + t * 0.26) + turnWhip * 0.85
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * sway +
                    bodyUp * sin(liftAngle)
                ).normalized()

            case .dragPounce:
                // Tail raised high behind pouncing hips with playful flicking tip
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.08) / 0.56, min: 0.0, max: 1.0))
                let liftAngle = AngleMath.lerp(0.28, 1.46, t: u)
                let tipFlick = pow(t, 1.35) * sin(tailPhase * 3.1 - t * 2.2) * 0.36 + turnWhip
                dirLocal = (
                    -bodyForward * cos(liftAngle) +
                    bodyLeft * tipFlick +
                    bodyUp * sin(liftAngle)
                ).normalized()

            case .dizzy:
                if actionProgress < 0.21 {
                    // Stage 1 (Spin): trailing centrifugal whip behind high-speed spinning pelvis
                    let sway = sin(tailPhase * 2.8 - t * 2.8) * (0.18 + t * 0.24) + turnWhip * 1.15
                    let lift = 0.22 + sin(t * .pi * 0.85) * 0.30
                    dirLocal = (
                        -bodyForward * 0.90 +
                        bodyLeft * sway +
                        bodyUp * lift
                    ).normalized()
                } else {
                    // Stage 2 (Fall): limp tail resting beside the flipped belly-up body on the ground
                    let curve = 0.45 + t * 1.25
                    dirLocal = (
                        -bodyForward * cos(curve) +
                        bodyLeft * sin(curve) * 0.85 -
                        Vec3.unitZ * 0.18
                    ).normalized()
                }

            case .run:
                // Streamlined trailing S-curve behind galloping body
                let sway = sin(tailPhase * 1.6 - t * 2.8) * (0.14 + t * 0.22) + turnWhip
                let lift = 0.24 + sin(t * .pi * 0.85) * 0.34
                dirLocal = (
                    -bodyForward * 0.94 +
                    bodyLeft * sway +
                    bodyUp * lift
                ).normalized()

            default:
                // Graceful J-shaped high tail with continuous traveling S-wave + post-stop ripple
                let u = AngleMath.smoothstep(AngleMath.clamp((t - 0.12) / 0.62, min: 0.0, max: 1.0))
                let baseLiftAngle = AngleMath.lerp(0.10, 1.50, t: u)
                let tipHook = max(0.0, (t - 0.74) / 0.26) * 0.12
                let liftAngle = baseLiftAngle + tipHook
                let sway = sin(tailPhase - t * 2.8) * ampScale + postStopRipple + turnWhip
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
/// 几何比例思路参考 MIT 开源独立实现。
public enum CatSkeletonBuilder {
    public struct Parameters: Sendable {
        public var behavior: CatBehaviorState
        public var expression: CatFacialExpression
        public var bodyYaw: Double
        public var pelvisYaw: Double
        public var chestYaw: Double
        public var neckYaw: Double
        public var headYaw: Double
        public var headPitch: Double
        public var headRoll: Double
        public var bodyRoll: Double
        public var bodyPitchOffset: Double
        public var squashStretch: Double
        public var leftEarFlutter: Double
        public var rightEarFlutter: Double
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
            pelvisYaw: Double? = nil,
            chestYaw: Double? = nil,
            neckYaw: Double? = nil,
            headYaw: Double,
            headPitch: Double,
            headRoll: Double,
            bodyRoll: Double,
            bodyPitchOffset: Double = 0.0,
            squashStretch: Double = 1.0,
            leftEarFlutter: Double = 0.0,
            rightEarFlutter: Double = 0.0,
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
            self.pelvisYaw = pelvisYaw ?? bodyYaw
            self.chestYaw = chestYaw ?? bodyYaw
            self.neckYaw = neckYaw ?? AngleMath.lerpAngle(from: chestYaw ?? bodyYaw, to: headYaw, t: 0.35)
            self.headYaw = headYaw
            self.headPitch = headPitch
            self.headRoll = headRoll
            self.bodyRoll = bodyRoll
            self.bodyPitchOffset = bodyPitchOffset
            self.squashStretch = AngleMath.clamp(squashStretch, min: 0.87, max: 1.15)
            self.leftEarFlutter = AngleMath.clamp(leftEarFlutter, min: -0.14, max: 0.14)
            self.rightEarFlutter = AngleMath.clamp(rightEarFlutter, min: -0.14, max: 0.14)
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

    /// Asymmetric feline gait curve: ~42% brisk forward swing with early-mid paw lift and gentle touchdown deceleration,
    /// followed by ~58% planted stance with landing cushioning compression and smooth push-off.
    public static func felineGaitSample(
        phase: Double,
        isRun: Bool
    ) -> (swing: Double, lift: Double, stanceCompression: Double) {
        let twoPi = Double.pi * 2.0
        var u = phase.isFinite ? (phase.truncatingRemainder(dividingBy: twoPi) / twoPi) : 0.0
        if u < 0 { u += 1.0 }
        let swingFraction = 0.42
        if u < swingFraction {
            let s = u / swingFraction
            let brisk = 1.0 - pow(1.0 - s, 2.35)
            let smooth = AngleMath.smoothstep(s)
            let prog = 0.45 * brisk + 0.55 * smooth
            let swing = -1.0 + 2.0 * prog
            let lift = sin(pow(s, 0.72) * .pi)
            return (swing, lift, 0.0)
        } else {
            let t = (u - swingFraction) / (1.0 - swingFraction)
            let stanceProg = 0.88 * t + 0.12 * t * t
            let swing = 1.0 - 2.0 * stanceProg
            let impactEnd = isRun ? 0.32 : 0.28
            let compression = t < impactEnd ? sin((t / impactEnd) * .pi) : 0.0
            return (swing, 0.0, compression)
        }
    }

    /// Asymmetric feline paw swipe curve: brief anticipation pullback -> explosive upward burst -> damped elastic settle.
    public static func pawSwipeCurve(_ progress: Double) -> Double {
        let p = AngleMath.clamp(progress, min: 0.0, max: 1.0)
        if p < 0.16 {
            let t = p / 0.16
            return -0.15 * sin(t * .pi)
        } else if p < 0.52 {
            let t = (p - 0.16) / 0.36
            return sin(t * .pi * 0.5) * 1.07
        } else {
            let t = (p - 0.52) / 0.48
            let decay = 1.0 - AngleMath.smoothstep(t)
            let rebound = sin(t * .pi * 2.0) * 0.06 * (1.0 - t)
            return decay * 1.07 + rebound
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

        let p = AngleMath.clamp(params.actionProgress, min: 0.0, max: 1.0)
        // Two-stage dizzy: 0..0.21 upright spin, 0.21..1.0 belly-up fall
        let dizzyFallBlend = params.behavior == .dizzy
            ? AngleMath.smoothstep(AngleMath.clamp((p - 0.21) / 0.09, min: 0.0, max: 1.0))
            : 0.0
        let isDizzyBellyUp = params.behavior == .dizzy && dizzyFallBlend > 0.05

        // Stretch envelope (1.6-2.0s): deep front bow + high rump
        let stretchEnv: Double
        if params.behavior == .stretch {
            let inT = AngleMath.smoothstep(min(1.0, p / 0.24))
            let outT = AngleMath.smoothstep(min(1.0, (1.0 - p) / 0.26))
            stretchEnv = min(inT, outT)
        } else {
            stretchEnv = 0.0
        }

        // Wake-up envelope: 0 -> lying, 1 -> upright standing (head lifts first, then chest, then rump)
        let isWakeUp = params.behavior == .wakeUp
        let wakeHeadLift = isWakeUp ? AngleMath.smoothstep(min(1.0, p / 0.42)) : 0.0
        let wakeChestLift = isWakeUp ? AngleMath.smoothstep(AngleMath.clamp((p - 0.16) / 0.46, min: 0.0, max: 1.0)) : 0.0
        let wakeRumpLift = isWakeUp ? AngleMath.smoothstep(AngleMath.clamp((p - 0.34) / 0.60, min: 0.0, max: 1.0)) : 0.0

        let actionBell = sin(p * .pi)
        let swipeCurve = pawSwipeCurve(p)
        let swipeLift = max(0.0, swipeCurve)

        // Compact wool-ball tuck curve for roll
        let rollTuck: Double
        if params.behavior == .roll {
            let inT = AngleMath.smoothstep(min(1.0, p / 0.18))
            let outT = AngleMath.smoothstep(min(1.0, (1.0 - p) / 0.18))
            rollTuck = min(inT, outT)
        } else {
            rollTuck = 0.0
        }

        // Volume-preserving squash & stretch spring
        let squashS = AngleMath.clamp(params.squashStretch, min: 0.87, max: 1.15)
        let invSqrtS = 1.0 / sqrt(squashS)

        // Nonlinear rhythmic body bob & gallop pitch synchronized with feline gait
        let frontGaitSample = felineGaitSample(phase: params.gaitPhase, isRun: params.behavior == .run)
        let diagGaitSample = felineGaitSample(phase: params.gaitPhase + .pi, isRun: params.behavior == .run)
        let walkBob = (frontGaitSample.lift * 0.55 + diagGaitSample.lift * 0.55 - (frontGaitSample.stanceCompression + diagGaitSample.stanceCompression) * 0.35) * 2.4 * walkFactor
        let walkPelvisSway = sin(params.gaitPhase) * 0.042 * walkFactor
        let gallopWave = sin(params.gaitPhase * 2.0)
        let runBounce = ((gallopWave * 0.5 + 0.5) * 4.8 - frontGaitSample.stanceCompression * 0.75) * runFactor
        let purrBounce = params.behavior == .purr ? abs(sin(p * .pi * 8.0)) * 2.5 : 0.0
        let purrSway = params.behavior == .purr ? sin(p * .pi * 6.0) * 0.15 : 0.0
        let meowBounce = params.behavior == .meow ? actionBell * 2.2 : 0.0

        let pawLeftRoll = params.behavior == .pawLeft ? -0.26 * swipeCurve : 0.0
        let pawRightRoll = params.behavior == .pawRight ? 0.26 * swipeCurve : 0.0
        let pawSidePitch = (params.behavior == .pawLeft || params.behavior == .pawRight) ? 0.16 * swipeCurve : 0.0
        let pawBothFactor = params.behavior == .pawBoth ? swipeCurve : 0.0
        let pawBothLift = params.behavior == .pawBoth ? swipeLift : 0.0

        let rollHop = params.behavior == .roll ? actionBell * 9.5 : 0.0
        let breathWave = sin(params.breathPhase)
        let breathOffset = breathWave * (0.48 + lieT * 0.48)
        let thoracicBreathScale = 1.0 + breathWave * (standT * 0.014 + sitT * 0.016 + lieT * 0.024)

        let bodyPitch =
            sitT * 0.54 +
            runFactor * gallopWave * 0.15 -
            lieT * 0.05 -
            pounceFactor * 0.30 -
            stretchEnv * 0.34 +
            pawSidePitch +
            pawBothFactor * 0.44 +
            params.bodyPitchOffset

        let effectiveBodyRoll = params.bodyRoll + purrSway + pawLeftRoll + pawRightRoll + walkPelvisSway

        // Cascading spine coordinate frames: pelvis -> torso -> chest -> neck
        let pelvisYaw = params.pelvisYaw
        let chestYaw = params.chestYaw
        let neckYaw = params.neckYaw
        let torsoYaw = AngleMath.lerpAngle(from: pelvisYaw, to: chestYaw, t: 0.5)

        let pelvisBasis = makeBasis(yaw: pelvisYaw, pitch: bodyPitch, roll: effectiveBodyRoll)
        let torsoBasis = makeBasis(yaw: torsoYaw, pitch: bodyPitch, roll: effectiveBodyRoll)
        let chestBasis = makeBasis(yaw: chestYaw, pitch: bodyPitch, roll: effectiveBodyRoll)
        let neckBasis = makeBasis(yaw: neckYaw, pitch: bodyPitch * 0.55, roll: effectiveBodyRoll * 0.75)

        let stretch = (1.0 + runFactor * 0.14 - sitT * 0.14 - rollTuck * 0.44 + pounceFactor * 0.08 + stretchEnv * 0.18) * (0.55 + 0.45 * squashS)
        let liftZ = standT * (walkBob + runBounce) + purrBounce + rollHop + meowBounce + pawBothLift * 3.8

        // Calibrated designer-toy torso height (1.75x unit scale): clear negative space under belly while staying compact
        let awakeCenterHeight = standT * 22.5 + sitT * 22.2 + lieT * 16.8 - pounceFactor * 4.2 + liftZ + breathOffset * 0.55
        let baseCenterHeight: Double
        if params.behavior == .dizzy {
            baseCenterHeight = AngleMath.lerp(22.2, 17.5, t: dizzyFallBlend)
        } else if isWakeUp {
            baseCenterHeight = AngleMath.lerp(16.8, 22.5, t: (wakeChestLift * 0.45 + wakeRumpLift * 0.55))
        } else {
            baseCenterHeight = awakeCenterHeight
        }
        let centerHeight = max(16.2, baseCenterHeight * (0.65 + 0.35 * squashS))

        let spineOrigin = Vec3(x: 0, y: 0, z: centerHeight)
        let curlSide = isWakeUp ? (1.0 - wakeRumpLift) * 3.2 : lieT * 3.2

        let rumpZAdjust = isWakeUp
            ? AngleMath.lerp(-2.0, 1.0, t: wakeRumpLift)
            : (standT * 1.0 - sitT * 1.4 + stretchEnv * 3.6)
        let chestZAdjust = isWakeUp
            ? AngleMath.lerp(-0.8, 1.0, t: wakeChestLift)
            : (1.0 + sitT * 1.8 - stretchEnv * 9.0)
        let torsoDip = -stretchEnv * 5.8

        let rump = spineOrigin - pelvisBasis.forward * (13.8 * stretch) + pelvisBasis.left * (curlSide * 0.65) + pelvisBasis.up * rumpZAdjust
        let torso = spineOrigin + torsoBasis.up * (0.3 + breathOffset * 0.35 + torsoDip) - torsoBasis.left * (curlSide * 0.2)
        let chest = spineOrigin + chestBasis.forward * (12.6 * stretch) + chestBasis.up * chestZAdjust + chestBasis.left * (curlSide * 0.35)
        let neckUp = isWakeUp
            ? AngleMath.lerp(2.6, 6.8, t: wakeChestLift)
            : (6.8 - lieT * 4.2 - sitT * 0.8 - rollTuck * 3.5 - stretchEnv * 2.5)
        let neck = chest + neckBasis.forward * (3.2 * (1.0 - rollTuck * 0.45)) + neckBasis.up * neckUp

        // Head orientation: compact short-necked toy stance; when dizzy Stage 2, lift head slightly so spiral eyes face camera
        let dizzyHeadOffset = isDizzyBellyUp
            ? Vec3(
                x: cos(p * .pi * 10.0) * 2.2 * dizzyFallBlend,
                y: sin(p * .pi * 10.0) * 2.2 * dizzyFallBlend,
                z: 5.5 * dizzyFallBlend
            )
            : .zero

        let headForwardOffset = (standT * 4.2 + sitT * 2.2 + lieT * 3.8 + pounceFactor * 2.2 + stretchEnv * 2.0) * (1.0 - rollTuck * 0.55)
        let headUpOffset: Double
        if isWakeUp {
            headUpOffset = AngleMath.lerp(3.2, 10.6, t: wakeHeadLift)
        } else {
            headUpOffset = (standT * 10.6 + sitT * 9.8 + lieT * 3.2 - pounceFactor * 2.6 - stretchEnv * 2.0) * (1.0 - rollTuck * 0.65)
        }
        let headCenter = neck + neckBasis.forward * headForwardOffset + neckBasis.up * headUpOffset + dizzyHeadOffset

        let waitTilt = params.behavior == .waitThinking ? 0.22 : 0.0
        let meowLift = params.behavior == .meow ? 0.26 * actionBell : 0.0
        let headPitch: Double
        let headRoll: Double
        let effectiveHeadYaw: Double
        if isDizzyBellyUp {
            // Keep face visible upward toward camera while body is flipped 180 deg belly-up
            headPitch = AngleMath.lerp(params.headPitch, 0.24, t: dizzyFallBlend)
            headRoll = AngleMath.lerp(params.headRoll, 0.58 + sin(p * .pi * 8.0) * 0.16, t: dizzyFallBlend)
            effectiveHeadYaw = AngleMath.lerpAngle(from: params.headYaw, to: AngleMath.normalizeAngle(pelvisYaw + 0.32), t: dizzyFallBlend)
        } else {
            headPitch =
                params.headPitch -
                lieT * 0.12 -
                rollTuck * 0.42 +
                (params.behavior == .purr ? 0.14 : 0.0) +
                (params.behavior == .dragPounce ? 0.26 : 0.0) +
                (params.behavior == .waitThinking ? 0.08 : 0.0) +
                stretchEnv * 0.22 +
                meowLift
            headRoll = params.headRoll + effectiveBodyRoll * 0.60 + waitTilt
            effectiveHeadYaw = params.headYaw
        }
        let headBasis = makeBasis(yaw: effectiveHeadYaw, pitch: headPitch, roll: headRoll)

        // Plump designer-toy cranium ellipsoid (rx: 21.3, ry: 19.0, rz: 18.3) without protruding cheek spheres
        let headRadius = 19.0
        let cheekRadius = 0.0
        let muzzleRadius = 6.8
        let headWidth = 42.6 // 2 * 21.3

        let leftCheek = headCenter + headBasis.forward * 2.2 + headBasis.left * 10.5 - headBasis.up * 3.4
        let rightCheek = headCenter + headBasis.forward * 2.2 - headBasis.left * 10.5 - headBasis.up * 3.4
        let muzzle = headCenter + headBasis.forward * 11.8 - headBasis.up * 4.2

        // Tall, alert pointed ears deep-seated into crown sides + restrained elastic micro-flutter
        let earNormalBase = (headBasis.forward * 0.88 + headBasis.up * 0.34).normalized()
        let leftBaseOuter = headCenter - headBasis.forward * 1.4 + headBasis.left * 18.4 + headBasis.up * 7.2
        let leftBaseInner = headCenter + headBasis.forward * 1.4 + headBasis.left * 4.4 + headBasis.up * 14.2
        let leftRawTip = headCenter + headBasis.forward * 0.4 + headBasis.left * 17.6 + headBasis.up * 36.2
        let leftTip = flutterEarTip(
            baseOuter: leftBaseOuter,
            baseInner: leftBaseInner,
            tip: leftRawTip,
            angle: params.leftEarFlutter,
            headLeft: headBasis.left,
            headForward: headBasis.forward
        )
        let leftEar = CatEarPose(
            baseOuter: leftBaseOuter,
            baseInner: leftBaseInner,
            tip: leftTip,
            frontNormal: (earNormalBase + headBasis.left * 0.22).normalized()
        )

        let rightBaseOuter = headCenter - headBasis.forward * 1.4 - headBasis.left * 18.4 + headBasis.up * 7.2
        let rightBaseInner = headCenter + headBasis.forward * 1.4 - headBasis.left * 4.4 + headBasis.up * 14.2
        let rightRawTip = headCenter + headBasis.forward * 0.4 - headBasis.left * 17.6 + headBasis.up * 36.2
        let rightTip = flutterEarTip(
            baseOuter: rightBaseOuter,
            baseInner: rightBaseInner,
            tip: rightRawTip,
            angle: params.rightEarFlutter,
            headLeft: -headBasis.left,
            headForward: headBasis.forward
        )
        let rightEar = CatEarPose(
            baseOuter: rightBaseOuter,
            baseInner: rightBaseInner,
            tip: rightTip,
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

        // 4 x 3-Segment Articulated Stubby Toy Feline Limbs (shoulder/hip -> elbow/knee -> wrist/hock -> paw)
        let frontUpper = 7.8
        let frontLower = 8.0
        let frontMetacarpal = 4.6
        let backUpper = 8.2
        let backLower = 8.4
        let backMetatarsal = 6.2
        let frontLegLen = frontUpper + frontLower + frontMetacarpal // 20.4
        let backLegLen = backUpper + backLower + backMetatarsal    // 22.8

        let frontPawRadius = 5.1
        let backPawRadius = 5.1
        // Vertical semi-axis of rounded paw ellipsoid (rx: 5.25, ry: 4.9, rz: 6.4)
        let frontFloorZ = 4.9
        let backFloorZ = 4.9

        // Horizontal ground-projected pelvis & chest axes for cascading foot placement
        let chestHorizForward = Vec3(x: cos(chestYaw), y: sin(chestYaw), z: 0)
        let chestHorizLeft = Vec3(x: -sin(chestYaw), y: cos(chestYaw), z: 0)
        let pelvisHorizForward = Vec3(x: cos(pelvisYaw), y: sin(pelvisYaw), z: 0)
        let pelvisHorizLeft = Vec3(x: -sin(pelvisYaw), y: cos(pelvisYaw), z: 0)

        let frontShoulderShift =
            chestBasis.forward * (pounceFactor * 2.2 + stretchEnv * 2.5) +
            chestBasis.up * (pawBothLift * 2.8)
        let flRoot = chest + chestBasis.left * 7.2 - chestBasis.up * 3.0 + frontShoulderShift +
            (params.behavior == .pawLeft ? chestBasis.up * (2.8 * swipeLift) + chestBasis.forward * (1.8 * swipeLift) : .zero)
        let frRoot = chest - chestBasis.left * 7.2 - chestBasis.up * 3.0 + frontShoulderShift +
            (params.behavior == .pawRight ? chestBasis.up * (2.8 * swipeLift) + chestBasis.forward * (1.8 * swipeLift) : .zero)
        let blRoot = rump + pelvisBasis.left * 7.6 - pelvisBasis.up * 2.8
        let brRoot = rump - pelvisBasis.left * 7.6 - pelvisBasis.up * 2.8

        let flFoot = computePawTarget(
            isFront: true,
            isLeft: true,
            root: flRoot,
            horizForward: chestHorizForward,
            horizLeft: chestHorizLeft,
            bodyBasis: chestBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            stretchEnv: stretchEnv,
            dizzyFallBlend: dizzyFallBlend,
            wakeRumpLift: wakeRumpLift,
            swipeCurve: swipeCurve,
            floorZ: frontFloorZ
        )
        let frFoot = computePawTarget(
            isFront: true,
            isLeft: false,
            root: frRoot,
            horizForward: chestHorizForward,
            horizLeft: chestHorizLeft,
            bodyBasis: chestBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            stretchEnv: stretchEnv,
            dizzyFallBlend: dizzyFallBlend,
            wakeRumpLift: wakeRumpLift,
            swipeCurve: swipeCurve,
            floorZ: frontFloorZ
        )
        let blFoot = computePawTarget(
            isFront: false,
            isLeft: true,
            root: blRoot,
            horizForward: pelvisHorizForward,
            horizLeft: pelvisHorizLeft,
            bodyBasis: pelvisBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            stretchEnv: stretchEnv,
            dizzyFallBlend: dizzyFallBlend,
            wakeRumpLift: wakeRumpLift,
            swipeCurve: swipeCurve,
            floorZ: backFloorZ
        )
        let brFoot = computePawTarget(
            isFront: false,
            isLeft: false,
            root: brRoot,
            horizForward: pelvisHorizForward,
            horizLeft: pelvisHorizLeft,
            bodyBasis: pelvisBasis,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            stretchEnv: stretchEnv,
            dizzyFallBlend: dizzyFallBlend,
            wakeRumpLift: wakeRumpLift,
            swipeCurve: swipeCurve,
            floorZ: backFloorZ
        )

        let flWrist = computeFrontWristTarget(
            root: flRoot,
            paw: flFoot,
            horizForward: chestHorizForward,
            params: params,
            lieT: lieT,
            actionBell: swipeLift,
            isSwiping: params.behavior == .pawLeft || params.behavior == .pawBoth,
            dizzyFallBlend: dizzyFallBlend,
            floorZ: frontFloorZ
        )
        let frWrist = computeFrontWristTarget(
            root: frRoot,
            paw: frFoot,
            horizForward: chestHorizForward,
            params: params,
            lieT: lieT,
            actionBell: swipeLift,
            isSwiping: params.behavior == .pawRight || params.behavior == .pawBoth,
            dizzyFallBlend: dizzyFallBlend,
            floorZ: frontFloorZ
        )
        let blHock = computeHindHockTarget(
            root: blRoot,
            paw: blFoot,
            horizForward: pelvisHorizForward,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            dizzyFallBlend: dizzyFallBlend,
            floorZ: backFloorZ
        )
        let brHock = computeHindHockTarget(
            root: brRoot,
            paw: brFoot,
            horizForward: pelvisHorizForward,
            params: params,
            standT: standT,
            sitT: sitT,
            lieT: lieT,
            dizzyFallBlend: dizzyFallBlend,
            floorZ: backFloorZ
        )

        let flStretch = (params.behavior == .pawLeft || params.behavior == .pawBoth) ? 3.5 * swipeLift : (pounceFactor * 2.2 + stretchEnv * 3.5)
        let frStretch = (params.behavior == .pawRight || params.behavior == .pawBoth) ? 3.5 * swipeLift : (pounceFactor * 2.2 + stretchEnv * 3.5)

        let flIK = AnalyticIK.solveTwoBone(
            root: flRoot,
            target: flWrist,
            upperLength: frontUpper + flStretch,
            lowerLength: frontLower + flStretch,
            poleDirection: (-chestBasis.forward * 0.90 + chestBasis.left * 0.22 - chestBasis.up * 0.08).normalized()
        )
        let frIK = AnalyticIK.solveTwoBone(
            root: frRoot,
            target: frWrist,
            upperLength: frontUpper + frStretch,
            lowerLength: frontLower + frStretch,
            poleDirection: (-chestBasis.forward * 0.90 - chestBasis.left * 0.22 - chestBasis.up * 0.08).normalized()
        )
        let blIK = AnalyticIK.solveTwoBone(
            root: blRoot,
            target: blHock,
            upperLength: backUpper + stretchEnv * 1.6,
            lowerLength: backLower + stretchEnv * 1.6,
            poleDirection: (pelvisBasis.forward * 0.92 + pelvisBasis.left * 0.24 + pelvisBasis.up * 0.12).normalized()
        )
        let brIK = AnalyticIK.solveTwoBone(
            root: brRoot,
            target: brHock,
            upperLength: backUpper + stretchEnv * 1.6,
            lowerLength: backLower + stretchEnv * 1.6,
            poleDirection: (pelvisBasis.forward * 0.92 - pelvisBasis.left * 0.24 + pelvisBasis.up * 0.12).normalized()
        )

        let tailRoot = rump - pelvisBasis.forward * 9.0 + pelvisBasis.up * 3.8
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

        // Compact chubby pear/bean toy trunk proportions: 15.8 -> 15.0 (stand), widening to 18.8 -> 17.0 (sit / waitThinking / pawBoth)
        let widenT = AngleMath.clamp(max(sitT, pawBothLift), min: 0.0, max: 1.0)
        let ballPuff = rollTuck * 1.8
        let rumpRadius = (AngleMath.lerp(15.8, 18.8, t: widenT) + lieT * 0.6 + ballPuff) * invSqrtS
        let chestRadius = (AngleMath.lerp(15.0, 17.0, t: widenT) + lieT * 0.4 + ballPuff) * invSqrtS * thoracicBreathScale
        let torsoRadius = (AngleMath.lerp(15.4, 17.9, t: widenT) + lieT * 0.5 + ballPuff) * invSqrtS * thoracicBreathScale
        let neckRadius = (14.0 - sitT * 0.4 + lieT * 0.3) * invSqrtS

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
        let shadowRadiusX = 27.5 + lieT * 3.6 - sitT * 4.5 - rollHop * 0.65 + pounceFactor * 3.6 + stretchEnv * 5.0
        let shadowRadiusY = 17.5 + lieT * 3.0 + sitT * 1.4 - rollHop * 0.50

        return CatSkeletonPose(
            behaviorState: params.behavior,
            expression: params.expression,
            bodyYaw: pelvisYaw,
            pelvisYaw: pelvisYaw,
            chestYaw: chestYaw,
            neckYaw: neckYaw,
            headYaw: effectiveHeadYaw,
            headPitch: headPitch,
            bodyRoll: effectiveBodyRoll,
            squashStretch: squashS,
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
            bodyForward: torsoBasis.forward,
            bodyLeft: torsoBasis.left,
            bodyUp: torsoBasis.up,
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
                upperRadius: 7.8,
                midRadius: 6.5,
                lowerRadius: 5.6,
                pawRadius: frontPawRadius
            ),
            frontRightLeg: CatLimbPose(
                root: frRoot,
                joint: frIK.joint,
                ankle: frIK.endEffector,
                paw: frFoot,
                upperRadius: 7.8,
                midRadius: 6.5,
                lowerRadius: 5.6,
                pawRadius: frontPawRadius
            ),
            backLeftLeg: CatLimbPose(
                root: blRoot,
                joint: blIK.joint,
                ankle: blIK.endEffector,
                paw: blFoot,
                upperRadius: 8.5,
                midRadius: 6.9,
                lowerRadius: 5.7,
                pawRadius: backPawRadius
            ),
            backRightLeg: CatLimbPose(
                root: brRoot,
                joint: brIK.joint,
                ankle: brIK.endEffector,
                paw: brFoot,
                upperRadius: 8.5,
                midRadius: 6.9,
                lowerRadius: 5.7,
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
            shadowRadiusX: max(14.0, shadowRadiusX),
            shadowRadiusY: max(10.0, shadowRadiusY)
        )
    }

    /// Computes a front-lateral skull eye anchor (`p.x = ∓8.85, p.y = -1.25, p.z = 16.60` on `(21.3, 19.0, 18.3)`)
    /// and its exact outward ellipsoid normal & orthogonal tangent frame.
    public static func makeEyeSurface(
        headCenter: Vec3,
        headRadius: Double,
        headForward: Vec3,
        headLeft: Vec3,
        headUp: Vec3,
        sideSign: Double
    ) -> CatEyeSurfacePose {
        let rx = 21.3
        let ry = 19.0
        let rz = 18.3
        let px = 8.85 * sideSign
        let py = -1.25
        let pz = 16.60

        let normal = (
            headForward * (pz / (rz * rz)) +
            headLeft * (px / (rx * rx)) +
            headUp * (py / (ry * ry))
        ).normalized(fallback: headForward)

        let tangentU = headUp.cross(normal).normalized(fallback: headLeft)
        let tangentV = normal.cross(tangentU).normalized(fallback: headUp)
        let position = headCenter + headForward * pz + headLeft * px + headUp * py
        _ = headRadius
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
            let minAnchorR = min(r1, r2) * 0.97
            let maxAnchorR = max(r1, r2) * 1.03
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
        let breath = sin(breathPhase) * (0.48 + lieT * 0.48)
        let bodyPitch = sitT * 0.54 - lieT * 0.05
        let basis = makeBasis(yaw: bodyYaw, pitch: bodyPitch, roll: 0)
        let centerHeight = standT * 22.5 + sitT * 22.2 + lieT * 16.8 + elevationLift + breath * 0.55
        let spineOrigin = Vec3(x: 0, y: 0, z: centerHeight)
        let curlSide = lieT * 3.2
        let rump = spineOrigin - basis.forward * (13.8 * (1.0 - sitT * 0.14)) + basis.left * (curlSide * 0.65) + basis.up * (standT * 1.0 - sitT * 1.4)
        return rump - basis.forward * 9.0 + basis.up * 3.8
    }

    private static func flutterEarTip(
        baseOuter: Vec3,
        baseInner: Vec3,
        tip: Vec3,
        angle: Double,
        headLeft: Vec3,
        headForward: Vec3
    ) -> Vec3 {
        let clamped = AngleMath.clamp(angle, min: -0.14, max: 0.14)
        guard abs(clamped) > 1e-4 else { return tip }
        let pivot = (baseOuter + baseInner) * 0.5
        let offset = tip - pivot
        let len = offset.length
        let dir = offset.normalized(fallback: .unitZ)
        let rotated = (dir * cos(clamped) + (headLeft * 0.72 - headForward * 0.35).normalized() * sin(clamped)).normalized()
        return pivot + rotated * len
    }

    private static func computeFrontWristTarget(
        root: Vec3,
        paw: Vec3,
        horizForward: Vec3,
        params: Parameters,
        lieT: Double,
        actionBell: Double,
        isSwiping: Bool,
        dizzyFallBlend: Double,
        floorZ: Double
    ) -> Vec3 {
        if params.behavior == .roll {
            return Vec3.lerp(root, paw, t: 0.55)
        }
        if params.behavior == .dizzy && dizzyFallBlend > 0.05 {
            let upright = paw - horizForward * 3.2 + Vec3(x: 0, y: 0, z: 2.6)
            let bellyUp = Vec3.lerp(root, paw, t: 0.58) - horizForward * 1.8
            return Vec3.lerp(upright, bellyUp, t: dizzyFallBlend)
        }
        let swipeReduce = isSwiping ? (0.45 * actionBell) : 0.0
        let backOffset = 3.2 * (1.0 - swipeReduce)
        let upOffset = 2.6 * (1.0 - 0.72 * lieT) * (1.0 - swipeReduce)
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
        dizzyFallBlend: Double,
        floorZ: Double
    ) -> Vec3 {
        if params.behavior == .roll {
            return Vec3.lerp(root, paw, t: 0.55)
        }
        if params.behavior == .dizzy && dizzyFallBlend > 0.05 {
            let upright = paw - horizForward * 4.4 + Vec3(x: 0, y: 0, z: 4.8)
            let bellyUp = Vec3.lerp(root, paw, t: 0.56) - horizForward * 2.0
            return Vec3.lerp(upright, bellyUp, t: dizzyFallBlend)
        }
        let standOffset = -horizForward * 4.4 + Vec3(x: 0, y: 0, z: 4.8)
        let sitOffset = -horizForward * 6.2 + Vec3(x: 0, y: 0, z: 1.4)
        let lieOffset = -horizForward * 4.8 + Vec3(x: 0, y: 0, z: 1.0)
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
        stretchEnv: Double,
        dizzyFallBlend: Double,
        wakeRumpLift: Double,
        swipeCurve: Double,
        floorZ: Double
    ) -> Vec3 {
        let sideSign = isLeft ? 1.0 : -1.0

        // Dizzy (Spin & Fall): Stage 1 rapid stumble spin, Stage 2 belly-up paws kicking in air
        if params.behavior == .dizzy {
            let standPos = horizForward * (isFront ? 15.2 : -14.8) + horizLeft * ((isFront ? 7.0 : 8.0) * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            let stumblePhase = params.actionProgress * .pi * 24.0 + (isFront == isLeft ? 0.0 : .pi)
            let stumble = standPos + horizForward * (cos(stumblePhase) * 4.2) + Vec3(x: 0, y: 0, z: max(0.0, sin(stumblePhase)) * 3.8)
            if dizzyFallBlend <= 0.01 {
                return stumble
            }
            let phaseOffset = (isFront ? 0.0 : .pi * 0.55) + (isLeft ? 0.0 : .pi)
            let kick = sin(params.actionProgress * .pi * 12.0 + phaseOffset) * 3.0
            let sway = cos(params.actionProgress * .pi * 10.0 + phaseOffset) * 2.0
            let bellyUp = root +
                Vec3(x: 0, y: 0, z: 14.5 + kick) +
                horizForward * (isFront ? 4.2 : -4.2) +
                horizLeft * (sideSign * 3.2 + sway)
            return Vec3.lerp(stumble, bellyUp, t: dizzyFallBlend)
        }

        // Drag Pounce: low chest, both front paws stretched straight ahead, hind legs braced back
        if params.behavior == .dragPounce {
            if isFront {
                return horizForward * 26.5 + horizLeft * (6.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                return horizForward * -18.5 + horizLeft * (8.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            }
        }

        // Upright stubby toy feline stance on floor
        let standForward = isFront ? 15.2 : -14.8
        let standSide = (isFront ? 7.0 : 8.0) * sideSign
        var pos = horizForward * standForward + horizLeft * standSide + Vec3(x: 0, y: 0, z: floorZ)

        // Classic feline stretch: front paws slide far forward, hind paws brace back
        if stretchEnv > 0.001 {
            let stretchTarget = isFront
                ? (horizForward * 27.0 + horizLeft * (6.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ))
                : (horizForward * -19.0 + horizLeft * (8.0 * sideSign) + Vec3(x: 0, y: 0, z: floorZ))
            pos = Vec3.lerp(pos, stretchTarget, t: stretchEnv)
        }

        // Wake-up transition: paws slide smoothly from curled lying stance back to upright stand
        if params.behavior == .wakeUp {
            let liePos = isFront
                ? (horizForward * 18.8 + horizLeft * (6.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ))
                : (horizForward * -9.5 + horizLeft * (8.6 * sideSign) + Vec3(x: 0, y: 0, z: floorZ))
            pos = Vec3.lerp(liePos, pos, t: wakeRumpLift)
        }

        // Nonlinear feline gait (42% brisk swing with early lift + 58% cushioned stance)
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
            let sample = felineGaitSample(phase: params.gaitPhase + offset, isRun: isRun)
            let stride = isRun ? 11.5 : 8.2
            let liftHeight = isRun ? 8.8 : 6.5
            pos = pos + horizForward * (sample.swing * stride) + Vec3(x: 0, y: 0, z: sample.lift * liftHeight)
        }

        // Blend sitting & lying tucked positions
        if sitT > 0.001 {
            let sitPos: Vec3
            if isFront {
                sitPos = horizForward * 12.2 + horizLeft * (6.8 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                sitPos = horizForward * -5.8 + horizLeft * (9.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ + 0.3)
            }
            pos = Vec3.lerp(pos, sitPos, t: sitT)
        }

        if lieT > 0.001 {
            let liePos: Vec3
            if isFront {
                liePos = horizForward * 18.8 + horizLeft * (6.2 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            } else {
                liePos = horizForward * -9.5 + horizLeft * (8.6 * sideSign) + Vec3(x: 0, y: 0, z: floorZ)
            }
            pos = Vec3.lerp(pos, liePos, t: lieT)
        }

        // Roll: tuck paws tightly against the rolling wool-ball body
        if params.behavior == .roll {
            let kick = sin(params.actionProgress * .pi * 4.0 + (isLeft ? 0 : .pi)) * 1.4
            let tucked = root - bodyBasis.up * (6.8 + kick) + bodyBasis.forward * (isFront ? 3.2 : -3.2)
            return tucked
        }

        // High-amplitude paw swipe action with anticipation + burst + elastic rebound
        let shouldSwipe: Bool = isFront && (
            (isLeft && (params.behavior == .pawLeft || params.behavior == .pawBoth)) ||
            (!isLeft && (params.behavior == .pawRight || params.behavior == .pawBoth))
        )
        if shouldSwipe {
            let liftT = max(0.0, swipeCurve)
            let pullBack = min(0.0, swipeCurve) * 6.8
            let reachDir = params.pawTargetDirectionLocal.normalized(fallback: horizForward)
            if params.behavior == .pawBoth {
                let highBoth = root + reachDir * (15.5 * liftT + pullBack) + horizLeft * (sideSign * 7.2 * liftT) + Vec3(x: 0, y: 0, z: 15.0 * liftT)
                pos = Vec3.lerp(pos, highBoth, t: min(1.0, abs(swipeCurve)))
            } else {
                let highSingle = root + reachDir * (16.5 * liftT + pullBack) + horizLeft * (sideSign * 5.8 * liftT) + Vec3(x: 0, y: 0, z: 14.5 * liftT)
                pos = Vec3.lerp(pos, highSingle, t: min(1.0, abs(swipeCurve)))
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
