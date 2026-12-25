import CoreGraphics
import Foundation

/// Thread-safe input event captured from `CGEventTap` (or synthesized in tests).
public enum CatInputEvent: Sendable, Equatable {
    case leftClick
    case rightClick
    case otherClick
    case scroll(deltaX: Double, deltaY: Double)
    case mouseMoved
    case mouseDragged(deltaX: Double, deltaY: Double)
    case mouseUp
    case meow
}

/// Three-tier dynamic refresh rate mode for battery efficiency.
public enum RefreshTier: String, Sendable, Equatable {
    /// Full 60fps+ active motion, action playback, blinking, or action preview.
    case active
    /// Reduced ~20–30fps lightweight breathing & gentle tail sway when settled/sitting/lying.
    case resting
    /// Low-frequency sleep mode (paused CADisplayLink + lightweight timer), wakes on any move or event.
    case sleeping
}

/// Menu-bar selectable action previews covering the complete 16 standard action clips + dragPounce.
public enum ActionPreviewKind: String, CaseIterable, Identifiable, Sendable, Equatable {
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
    case dizzy
    case purr
    case stretch
    case meow
    case roll
    case dragPounce

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .idle: return "待机呼吸"
        case .walk: return "漫步转圈"
        case .run: return "奔跑追逐"
        case .sit: return "坐下"
        case .waitThinking: return "等待思考"
        case .lieDown: return "卧倒过渡"
        case .sleep: return "蜷缩休息"
        case .wakeUp: return "睡醒起身"
        case .pawLeft: return "左爪高拍"
        case .pawRight: return "右爪高拍"
        case .pawBoth: return "双爪高举"
        case .dizzy: return "晕眩旋转倒地"
        case .purr: return "呼噜转圈"
        case .stretch: return "伸懒腰"
        case .meow: return "喵叫气泡"
        case .roll: return "翻滚毛球"
        case .dragPounce: return "拖拽扑伸"
        }
    }
}

/// Cursor following feel preset selectable from the menu bar.
public enum FollowFeelMode: String, CaseIterable, Identifiable, Sendable, Equatable {
    case spring
    case exponential

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .spring:
            return "柔和弹簧（默认）"
        case .exponential:
            return "轻量指数"
        }
    }
}

/// Reason why the state machine transitioned out of low-power sleep/resting mode.
public enum WakeReason: String, Sendable, Equatable {
    case mouseMoved
    case blinkDue
    case inputEvent
    case previewStarted
}

/// Result of a low-frequency sleep poll tick.
public struct SleepPollResult: Sendable, Equatable {
    public let shouldWake: Bool
    public let wakeReason: WakeReason?

    public init(shouldWake: Bool, wakeReason: WakeReason?) {
        self.shouldWake = shouldWake
        self.wakeReason = wakeReason
    }
}

/// Configuration parameters for Phase 2 3D motion, hysteresis, stationary postures,
/// click queue, scroll roll, gesture recognition, and 3-tier power saving.
public struct MotionConfiguration: Sendable, Equatable {
    public var followOffset: CGPoint
    public var followFeelMode: FollowFeelMode
    public var followRate: Double
    public var springAngularFrequency: Double
    public var dragPounceSpringOmega: Double
    public var springVelocityConvergenceEpsilon: Double
    public var dragYarnFadeDuration: TimeInterval
    public var yawFollowRate: Double
    public var headYawFollowRate: Double
    public var neckYawFollowRate: Double
    public var chestYawFollowRate: Double
    public var pelvisYawFollowRate: Double
    public var maxDeltaTime: Double
    public var positionConvergenceEpsilon: Double
    public var movementDetectionEpsilon: Double

    // Hysteresis speed thresholds (pt/s) for idle <-> walk <-> run
    public var walkEnterSpeed: Double
    public var walkExitSpeed: Double
    public var runEnterSpeed: Double
    public var runExitSpeed: Double

    // Stationary progression delays (seconds)
    public var restingDelay: TimeInterval
    public var sitDelay: TimeInterval
    public var waitThinkingDelay: TimeInterval
    public var lieDownDelay: TimeInterval
    public var lieDownTransitionDuration: TimeInterval

    // Blinking
    public var blinkIntervalRange: ClosedRange<TimeInterval>
    public var blinkCloseDuration: TimeInterval
    public var blinkHoldDuration: TimeInterval
    public var blinkOpenDuration: TimeInterval

    // Actions, queues & gestures
    public var maxClickQueueSize: Int
    public var pawActionDuration: TimeInterval
    public var pawBothActionDuration: TimeInterval
    public var rollActionDuration: TimeInterval
    public var meowActionDuration: TimeInterval
    public var purrActionDuration: TimeInterval
    public var dizzyActionDuration: TimeInterval
    public var wakeUpActionDuration: TimeInterval
    public var stretchActionDuration: TimeInterval
    public var dragPounceThreshold: Double
    public var dragPounceTimeout: TimeInterval

    public var scrollRollThreshold: Double
    public var scrollDecayRate: Double

    // X-axis Zero-Crossing Rate (ZCR) gesture detection
    public var xDeadzoneSpeed: Double
    public var minHorizontalReversalDistance: Double
    public var petProximityRadius: Double
    public var petReversalWindow: TimeInterval
    public var petRequiredReversals: Int
    public var petSpeedRange: ClosedRange<Double>
    public var petCooldown: TimeInterval

    public var dizzyReversalWindow: TimeInterval
    public var dizzyRequiredReversals: Int
    public var dizzyMinSpeed: Double
    public var dizzyMinHorizontalTravel: Double
    public var dizzyCooldown: TimeInterval

    public init(
        followOffset: CGPoint = CGPoint(x: 42, y: -18),
        followFeelMode: FollowFeelMode = .spring,
        followRate: Double = 14.0,
        springAngularFrequency: Double = 11.5,
        dragPounceSpringOmega: Double = 13.5,
        springVelocityConvergenceEpsilon: Double = 3.0,
        dragYarnFadeDuration: TimeInterval = 0.25,
        yawFollowRate: Double = 11.0,
        headYawFollowRate: Double = 22.0,
        neckYawFollowRate: Double = 25.0,
        chestYawFollowRate: Double = 18.0,
        pelvisYawFollowRate: Double = 20.0,
        maxDeltaTime: Double = 0.1,
        positionConvergenceEpsilon: Double = 0.35,
        movementDetectionEpsilon: Double = 0.35,
        walkEnterSpeed: Double = 24.0,
        walkExitSpeed: Double = 10.0,
        runEnterSpeed: Double = 340.0,
        runExitSpeed: Double = 220.0,
        restingDelay: TimeInterval = 0.45,
        sitDelay: TimeInterval = 1.0,
        waitThinkingDelay: TimeInterval = 1.8,
        lieDownDelay: TimeInterval = 3.0,
        lieDownTransitionDuration: TimeInterval = 0.75,
        blinkIntervalRange: ClosedRange<TimeInterval> = 2.8...5.2,
        blinkCloseDuration: TimeInterval = 0.065,
        blinkHoldDuration: TimeInterval = 0.030,
        blinkOpenDuration: TimeInterval = 0.095,
        maxClickQueueSize: Int = 4,
        pawActionDuration: TimeInterval = 0.42,
        pawBothActionDuration: TimeInterval = 0.52,
        rollActionDuration: TimeInterval = 0.64,
        meowActionDuration: TimeInterval = 1.10,
        purrActionDuration: TimeInterval = 2.60,
        dizzyActionDuration: TimeInterval = 3.60,
        wakeUpActionDuration: TimeInterval = 0.65,
        stretchActionDuration: TimeInterval = 1.80,
        dragPounceThreshold: Double = 10.0,
        dragPounceTimeout: TimeInterval = 0.35,
        scrollRollThreshold: Double = 42.0,
        scrollDecayRate: Double = 4.5,
        xDeadzoneSpeed: Double = 60.0,
        minHorizontalReversalDistance: Double = 14.0,
        petProximityRadius: Double = 150.0,
        petReversalWindow: TimeInterval = 0.50,
        petRequiredReversals: Int = 3,
        petSpeedRange: ClosedRange<Double> = 55.0...760.0,
        petCooldown: TimeInterval = 1.8,
        dizzyReversalWindow: TimeInterval = 0.50,
        dizzyRequiredReversals: Int = 6,
        dizzyMinSpeed: Double = 850.0,
        dizzyMinHorizontalTravel: Double = 120.0,
        dizzyCooldown: TimeInterval = 2.4
    ) {
        self.followOffset = followOffset
        self.followFeelMode = followFeelMode
        self.followRate = followRate
        self.springAngularFrequency = springAngularFrequency
        self.dragPounceSpringOmega = dragPounceSpringOmega
        self.springVelocityConvergenceEpsilon = springVelocityConvergenceEpsilon
        self.dragYarnFadeDuration = dragYarnFadeDuration
        self.yawFollowRate = yawFollowRate
        self.headYawFollowRate = headYawFollowRate
        self.neckYawFollowRate = neckYawFollowRate
        self.chestYawFollowRate = chestYawFollowRate
        self.pelvisYawFollowRate = pelvisYawFollowRate
        self.maxDeltaTime = maxDeltaTime
        self.positionConvergenceEpsilon = positionConvergenceEpsilon
        self.movementDetectionEpsilon = movementDetectionEpsilon
        self.walkEnterSpeed = walkEnterSpeed
        self.walkExitSpeed = walkExitSpeed
        self.runEnterSpeed = runEnterSpeed
        self.runExitSpeed = runExitSpeed
        self.restingDelay = restingDelay
        self.sitDelay = sitDelay
        self.waitThinkingDelay = waitThinkingDelay
        self.lieDownDelay = lieDownDelay
        self.lieDownTransitionDuration = lieDownTransitionDuration
        self.blinkIntervalRange = blinkIntervalRange
        self.blinkCloseDuration = blinkCloseDuration
        self.blinkHoldDuration = blinkHoldDuration
        self.blinkOpenDuration = blinkOpenDuration
        self.maxClickQueueSize = maxClickQueueSize
        self.pawActionDuration = pawActionDuration
        self.pawBothActionDuration = pawBothActionDuration
        self.rollActionDuration = rollActionDuration
        self.meowActionDuration = meowActionDuration
        self.purrActionDuration = purrActionDuration
        self.dizzyActionDuration = dizzyActionDuration
        self.wakeUpActionDuration = wakeUpActionDuration
        self.stretchActionDuration = stretchActionDuration
        self.dragPounceThreshold = dragPounceThreshold
        self.dragPounceTimeout = dragPounceTimeout
        self.scrollRollThreshold = scrollRollThreshold
        self.scrollDecayRate = scrollDecayRate
        self.xDeadzoneSpeed = xDeadzoneSpeed
        self.minHorizontalReversalDistance = minHorizontalReversalDistance
        self.petProximityRadius = petProximityRadius
        self.petReversalWindow = petReversalWindow
        self.petRequiredReversals = petRequiredReversals
        self.petSpeedRange = petSpeedRange
        self.petCooldown = petCooldown
        self.dizzyReversalWindow = dizzyReversalWindow
        self.dizzyRequiredReversals = dizzyRequiredReversals
        self.dizzyMinSpeed = dizzyMinSpeed
        self.dizzyMinHorizontalTravel = dizzyMinHorizontalTravel
        self.dizzyCooldown = dizzyCooldown
    }
}

/// Complete frame output combining screen-space cat position, 3D skeleton pose, active particles, and drag yarn.
public struct CatPose: Sendable, Equatable {
    public var position: CGPoint
    public var skeleton: CatSkeletonPose
    public var particles: [CatParticle]
    public var dragYarn: DragYarnState

    public init(
        position: CGPoint,
        skeleton: CatSkeletonPose,
        particles: [CatParticle] = [],
        dragYarn: DragYarnState = .hidden
    ) {
        self.position = position
        self.skeleton = skeleton
        self.particles = particles
        self.dragYarn = dragYarn
    }
}

/// Pure, testable Phase 2 state machine driving 3D cat locomotion, stationary evolution,
/// global click/scroll/gesture reactions, action preview, and 3-tier power saving.
public struct MotionState: Sendable {
    /// Yaw angle (`-90°`) in the right-handed ground plane (`+X` right, `+Y` away from screen, `+Z` up)
    /// where `forward = (0, -1, 0)` directly faces the `0.36 rad` orthographic camera
    /// (`camFront = (0, -cos(0.36), sin(0.36))`).
    public static let screenFacingYaw: Double = -Double.pi / 2.0

    private enum QueuedAction: Sendable, Equatable {
        case pawLeft
        case pawRight
        case pawBoth
        case roll(direction: Double)
        case meow
        case wakeUp
        case stretch

        var behavior: CatBehaviorState {
            switch self {
            case .pawLeft: return .pawLeft
            case .pawRight: return .pawRight
            case .pawBoth: return .pawBoth
            case .roll: return .roll
            case .meow: return .meow
            case .wakeUp: return .wakeUp
            case .stretch: return .stretch
            }
        }
    }

    private struct ActiveAction: Sendable {
        var behavior: CatBehaviorState
        var elapsed: TimeInterval
        var duration: TimeInterval
        var rollDirection: Double
        var sparkEmitted: Bool
        var baseYaw: Double = 0.0
        var fallImpulseInjected: Bool = false
    }

    private struct ReversalSample: Sendable {
        var timestamp: TimeInterval
        var speed: Double
        var horizontalDistance: Double
        var distanceToCat: Double
    }

    public let configuration: MotionConfiguration
    public private(set) var pose: CatPose
    public private(set) var behaviorState: CatBehaviorState
    public private(set) var refreshTier: RefreshTier
    public private(set) var followFeelMode: FollowFeelMode
    public private(set) var lastMouseLocation: CGPoint
    public private(set) var stationaryDuration: TimeInterval
    public private(set) var timeUntilNextBlink: TimeInterval
    public private(set) var previewAction: ActionPreviewKind?

    // Exposed for deterministic testing
    public private(set) var smoothedSpeed: Double = 0
    public private(set) var scrollAccumulator: Double = 0
    public private(set) var isDragPounceActive: Bool = false
    public private(set) var followVelocity: CGPoint = .zero
    public var queuedActionCount: Int { actionQueue.count }

    public var isBlinking: Bool { blinkElapsed != nil }
    public var isActionPlaying: Bool { activeAction != nil }

    private var position: CGPoint
    private var pelvisYaw: Double
    private var chestYaw: Double
    private var neckYaw: Double
    private var headYaw: Double
    private var bodyYaw: Double {
        get { pelvisYaw }
        set {
            pelvisYaw = newValue
            chestYaw = newValue
            neckYaw = newValue
        }
    }
    private var headPitch: Double = 0
    private var headRoll: Double = 0
    private var bodyRoll: Double = 0
    private var gaitPhase: Double = 0
    private var tailPhase: Double = 0
    private var breathPhase: Double = 0
    private var sitBlend: Double = 0
    private var lieBlend: Double = 0
    private var lieDownElapsed: TimeInterval = 0
    private var eyeOpenness: Double = 1.0
    private var gazeOffset: CGPoint = .zero
    private var locomotionMode: CatBehaviorState = .idle

    // Phase 6 secondary motion springs & inertial trackers
    private var squashStretch: Double = 1.0
    private var squashVelocity: Double = 0.0
    private var bodyPitchOffset: Double = 0.0
    private var pitchSpringVelocity: Double = 0.0
    private var leftEarFlutter: Double = 0.0
    private var leftEarVelocity: Double = 0.0
    private var rightEarFlutter: Double = 0.0
    private var rightEarVelocity: Double = 0.0
    private var tailRippleEnergy: Double = 0.0
    private var tailRipplePhase: Double = 0.0
    private var pelvisYawVelocity: Double = 0.0
    private var headYawVelocity: Double = 0.0
    private var previousBehaviorState: CatBehaviorState = .idle
    private var previousSmoothedSpeed: Double = 0.0
    private var sleepTimeAccumulated: TimeInterval = 0.0
    private var pendingWakeStretch: Bool = false
    private var earIdleTwitchCooldown: TimeInterval = 2.4

    private var tailSimulation: TailSimulation
    private var actionQueue: [QueuedAction] = []
    private var activeAction: ActiveAction?

    private var blinkElapsed: TimeInterval?
    private let blinkIntervalGenerator: @Sendable (ClosedRange<TimeInterval>) -> TimeInterval

    private var elapsedTime: TimeInterval = 0
    private var scrollCooldown: TimeInterval = 0
    private var petCooldown: TimeInterval = 0
    private var dizzyCooldown: TimeInterval = 0

    // Drag-pounce & drag-yarn tracking
    private var isDragTracking: Bool = false
    private var dragAccumulatedDistance: Double = 0
    private var dragIdleElapsed: TimeInterval = 0
    private var dragEventThisStep: Bool = false
    private var dragYarnAlpha: Double = 0.0
    private var dragYarnTime: TimeInterval = 0.0
    private var dragYarnWasPreview: Bool = false
    private var lastDragTargetMouse: CGPoint

    // X-axis Zero-Crossing Rate (ZCR) gesture oscillation tracking
    private var xConfirmedDirection: Int = 0
    private var xCurrentStrokeDx: Double = 0
    private var xCurrentStrokeDuration: TimeInterval = 0
    private var xReverseCandidateDx: Double = 0
    private var xReverseCandidateDuration: TimeInterval = 0
    private var xQuietDuration: TimeInterval = 0
    private var reversalSamples: [ReversalSample] = []

    // Particles
    private var particles: [CatParticle] = []
    private var particleSpawnTimer: TimeInterval = 0
    private var particleSpawnIndex: Int = 0

    // Preview helpers
    private var previewAnchorPosition: CGPoint?
    private var previewElapsed: TimeInterval = 0
    private var previewLoopCooldown: TimeInterval = 0

    public init(
        initialMouseLocation: CGPoint,
        configuration: MotionConfiguration = .init(),
        blinkIntervalGenerator: @escaping @Sendable (ClosedRange<TimeInterval>) -> TimeInterval = {
            Double.random(in: $0)
        }
    ) {
        self.configuration = configuration
        self.blinkIntervalGenerator = blinkIntervalGenerator
        self.followFeelMode = configuration.followFeelMode
        self.lastMouseLocation = initialMouseLocation
        self.lastDragTargetMouse = initialMouseLocation

        let initialPos = Self.targetPosition(for: initialMouseLocation, offset: configuration.followOffset)
        self.position = initialPos
        let launchYaw = Self.screenFacingYaw
        self.pelvisYaw = launchYaw
        self.chestYaw = launchYaw
        self.neckYaw = launchYaw
        self.headYaw = launchYaw
        self.behaviorState = .idle
        self.previousBehaviorState = .idle
        self.refreshTier = .active
        self.stationaryDuration = 0
        self.timeUntilNextBlink = blinkIntervalGenerator(configuration.blinkIntervalRange)
        self.tailSimulation = TailSimulation()

        let tailRoot = CatSkeletonBuilder.tailRootPoint(
            bodyYaw: launchYaw,
            sitBlend: 0,
            lieBlend: 0,
            elevationLift: 0,
            breathPhase: 0
        )
        let basis = CatSkeletonBuilder.makeBasis(yaw: launchYaw, pitch: 0, roll: 0)
        self.tailSimulation.reset(
            root: tailRoot,
            bodyForward: basis.forward,
            bodyLeft: basis.left,
            bodyUp: basis.up,
            tailPhase: 0,
            behavior: .idle
        )

        let skeleton = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: .idle,
                expression: .normal,
                bodyYaw: launchYaw,
                pelvisYaw: launchYaw,
                chestYaw: launchYaw,
                neckYaw: launchYaw,
                headYaw: self.headYaw,
                headPitch: 0,
                headRoll: 0,
                bodyRoll: 0,
                gaitPhase: 0,
                tailPhase: 0,
                breathPhase: 0,
                sitBlend: 0,
                lieBlend: 0,
                actionProgress: 0,
                speedNormalized: 0,
                eyeOpenness: 1.0,
                gazeOffset: .zero,
                pawTargetDirectionLocal: basis.forward
            ),
            tailPoints: self.tailSimulation.nodes,
            tailRadii: self.tailSimulation.radii
        )
        self.pose = CatPose(position: initialPos, skeleton: skeleton, particles: [])
    }

    public static func targetPosition(for mouseLocation: CGPoint, offset: CGPoint) -> CGPoint {
        let mx = mouseLocation.x.isFinite ? mouseLocation.x : 0
        let my = mouseLocation.y.isFinite ? mouseLocation.y : 0
        return CGPoint(x: mx + offset.x, y: my + offset.y)
    }

    public mutating func snap(to mouseLocation: CGPoint) {
        let safeMouse = CGPoint(
            x: mouseLocation.x.isFinite ? mouseLocation.x : 0,
            y: mouseLocation.y.isFinite ? mouseLocation.y : 0
        )
        lastMouseLocation = safeMouse
        let target = Self.targetPosition(for: safeMouse, offset: configuration.followOffset)
        position = target
        followVelocity = .zero
        smoothedSpeed = 0
        locomotionMode = .idle
        stationaryDuration = 0
        sitBlend = 0
        lieBlend = 0
        lieDownElapsed = 0
        activeAction = nil
        actionQueue.removeAll(keepingCapacity: true)
        particles.removeAll(keepingCapacity: true)
        reversalSamples.removeAll(keepingCapacity: true)
        resetXGestureTracking()
        isDragTracking = false
        dragAccumulatedDistance = 0
        isDragPounceActive = false
        dragIdleElapsed = 0
        dragEventThisStep = false
        dragYarnAlpha = 0.0
        dragYarnTime = 0.0
        dragYarnWasPreview = false
        lastDragTargetMouse = safeMouse
        pelvisYaw = Self.screenFacingYaw
        chestYaw = Self.screenFacingYaw
        neckYaw = Self.screenFacingYaw
        headYaw = Self.screenFacingYaw
        headPitch = 0
        headRoll = 0
        bodyRoll = 0
        squashStretch = 1.0
        squashVelocity = 0.0
        bodyPitchOffset = 0.0
        pitchSpringVelocity = 0.0
        leftEarFlutter = 0.0
        leftEarVelocity = 0.0
        rightEarFlutter = 0.0
        rightEarVelocity = 0.0
        tailRippleEnergy = 0.0
        pelvisYawVelocity = 0.0
        headYawVelocity = 0.0
        previousBehaviorState = .idle
        previousSmoothedSpeed = 0.0
        sleepTimeAccumulated = 0.0
        pendingWakeStretch = false
        refreshTier = .active

        let tailRoot = CatSkeletonBuilder.tailRootPoint(
            bodyYaw: bodyYaw,
            sitBlend: 0,
            lieBlend: 0,
            elevationLift: 0,
            breathPhase: breathPhase
        )
        let basis = CatSkeletonBuilder.makeBasis(yaw: bodyYaw, pitch: 0, roll: 0)
        tailSimulation.reset(
            root: tailRoot,
            bodyForward: basis.forward,
            bodyLeft: basis.left,
            bodyUp: basis.up,
            tailPhase: tailPhase,
            behavior: .idle
        )
        rebuildPose(mouseLocation: safeMouse, deltaTime: 0)
    }

    public mutating func triggerBlink() {
        blinkElapsed = 0
        eyeOpenness = 1.0
        stationaryDuration = min(stationaryDuration, configuration.restingDelay * 0.5)
        refreshTier = .active
    }

    /// Switches the cursor-following feel mode at runtime while preserving position without jumping.
    public mutating func setFollowFeelMode(_ mode: FollowFeelMode) {
        followFeelMode = mode
        if !followVelocity.x.isFinite || !followVelocity.y.isFinite {
            followVelocity = .zero
        }
    }

    /// Starts or stops a menu-bar action preview.
    public mutating func setPreviewAction(_ preview: ActionPreviewKind?) {
        let wasDragPouncePreview = (previewAction == .dragPounce)
        previewAction = preview
        previewElapsed = 0
        previewLoopCooldown = 0
        activeAction = nil
        actionQueue.removeAll(keepingCapacity: true)
        particles.removeAll(keepingCapacity: true)
        particleSpawnTimer = 0
        particleSpawnIndex = 0
        stationaryDuration = 0
        isDragTracking = false
        dragAccumulatedDistance = 0
        isDragPounceActive = false
        dragIdleElapsed = 0
        refreshTier = .active

        if let preview {
            if preview == .dragPounce {
                dragYarnAlpha = 1.0
                dragYarnTime = 0.0
                dragYarnWasPreview = true
            } else {
                dragYarnAlpha = 0.0
                dragYarnWasPreview = false
            }
            previewAnchorPosition = position
            let initialOrient = Self.previewOrientation(for: preview, elapsed: 0)
            pelvisYaw = initialOrient.bodyYaw
            chestYaw = initialOrient.bodyYaw
            neckYaw = initialOrient.bodyYaw
            headYaw = initialOrient.headYaw
            headPitch = initialOrient.headPitch
            headRoll = 0
            bodyRoll = 0
            let initSit: Double
            let initLie: Double
            switch preview {
            case .sit, .waitThinking:
                initSit = 1.0
                initLie = 0.0
            case .lieDown:
                initSit = 0.35
                initLie = 0.0
            case .sleep, .wakeUp:
                initSit = 0.0
                initLie = 1.0
            default:
                initSit = 0.0
                initLie = 0.0
            }
            let initBasis = CatSkeletonBuilder.makeBasis(yaw: pelvisYaw, pitch: initSit * 0.56 - initLie * 0.06, roll: 0)
            let initTailRoot = CatSkeletonBuilder.tailRootPoint(
                bodyYaw: pelvisYaw,
                sitBlend: initSit,
                lieBlend: initLie,
                elevationLift: 0,
                breathPhase: breathPhase
            )
            tailSimulation.reset(
                root: initTailRoot,
                bodyForward: initBasis.forward,
                bodyLeft: initBasis.left,
                bodyUp: initBasis.up,
                tailPhase: tailPhase,
                behavior: previewBehavior(for: preview)
            )
            switch preview {
            case .pawLeft:
                startAction(.pawLeft)
            case .pawRight:
                startAction(.pawRight)
            case .pawBoth:
                startAction(.pawBoth)
            case .roll:
                startAction(.roll(direction: 1.0))
            case .meow:
                startAction(.meow)
            case .wakeUp:
                startAction(.wakeUp)
            case .stretch:
                startAction(.stretch)
            case .purr:
                activeAction = ActiveAction(
                    behavior: .purr,
                    elapsed: 0,
                    duration: configuration.purrActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false,
                    baseYaw: Self.screenFacingYaw
                )
            case .dizzy:
                activeAction = ActiveAction(
                    behavior: .dizzy,
                    elapsed: 0,
                    duration: configuration.dizzyActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false,
                    baseYaw: Self.screenFacingYaw
                )
            case .sit, .waitThinking:
                sitBlend = 1.0
                lieBlend = 0.0
            case .lieDown:
                sitBlend = 0.35
                lieBlend = 0.0
            case .sleep:
                sitBlend = 0.0
                lieBlend = 1.0
            case .idle, .walk, .run, .dragPounce:
                sitBlend = 0.0
                lieBlend = 0.0
            }
            rebuildPose(mouseLocation: lastMouseLocation, deltaTime: 0)
        } else {
            previewAnchorPosition = nil
            bodyRoll = 0
            followVelocity = .zero
            if !wasDragPouncePreview {
                dragYarnAlpha = 0.0
                dragYarnWasPreview = false
            }
        }
    }

    /// Enqueues global input events (e.g. from `CGEventTap`).
    public mutating func enqueueInputEvents(_ events: [CatInputEvent]) {
        guard !events.isEmpty else { return }
        if previewAction != nil {
            return
        }

        var woke = false
        var wokeByHighPriorityAction = false
        for event in events {
            switch event {
            case .leftClick:
                enqueueQueuedAction(.pawLeft)
                woke = true
                wokeByHighPriorityAction = true
            case .rightClick:
                enqueueQueuedAction(.pawRight)
                woke = true
                wokeByHighPriorityAction = true
            case .otherClick:
                enqueueQueuedAction(.pawBoth)
                woke = true
                wokeByHighPriorityAction = true
            case .meow:
                enqueueQueuedAction(.meow)
                woke = true
                wokeByHighPriorityAction = true
            case let .scroll(deltaX, deltaY):
                let primary = abs(deltaY) >= abs(deltaX) ? deltaY : deltaX
                if primary.isFinite && abs(primary) > 0.01 {
                    scrollAccumulator += primary
                    if abs(scrollAccumulator) >= configuration.scrollRollThreshold && scrollCooldown <= 0 {
                        let dir = scrollAccumulator >= 0 ? 1.0 : -1.0
                        scrollAccumulator = 0
                        scrollCooldown = 0.28
                        enqueueQueuedAction(.roll(direction: dir))
                        woke = true
                        wokeByHighPriorityAction = true
                    }
                }
            case let .mouseDragged(deltaX, deltaY):
                isDragTracking = true
                dragIdleElapsed = 0
                dragEventThisStep = true
                let dx = deltaX.isFinite ? deltaX : 0
                let dy = deltaY.isFinite ? deltaY : 0
                dragAccumulatedDistance += hypot(dx, dy)
                if dragAccumulatedDistance >= configuration.dragPounceThreshold {
                    enterDragPounce()
                }
                woke = true
            case .mouseUp:
                clearDragState()
            case .mouseMoved:
                clearDragState()
                woke = true
            }
        }

        if wokeByHighPriorityAction {
            pendingWakeStretch = false
            if activeAction?.behavior == .wakeUp {
                activeAction = nil
            }
        }

        if woke {
            wakeFromStationaryIfNeeded(allowWakeUpTransition: !wokeByHighPriorityAction && !isDragPounceActive)
        }
    }

    /// Advances the full state machine by `deltaTime` seconds.
    @discardableResult
    public mutating func stepActive(
        mouseLocation: CGPoint,
        deltaTime: TimeInterval,
        events: [CatInputEvent] = []
    ) -> CatPose {
        let dt = AngleMath.clamp(deltaTime, min: 0.0, max: configuration.maxDeltaTime)
        elapsedTime += dt

        if !events.isEmpty {
            enqueueInputEvents(events)
        }

        let safeMouse = CGPoint(
            x: mouseLocation.x.isFinite ? mouseLocation.x : lastMouseLocation.x,
            y: mouseLocation.y.isFinite ? mouseLocation.y : lastMouseLocation.y
        )

        let mouseDeltaVec = CGPoint(
            x: safeMouse.x - lastMouseLocation.x,
            y: safeMouse.y - lastMouseLocation.y
        )
        let mouseDelta = hypot(mouseDeltaVec.x, mouseDeltaVec.y)
        let mouseMoved = mouseDelta > configuration.movementDetectionEpsilon
        lastMouseLocation = safeMouse

        // Fallback drag distance accumulation when mouseDragged events have zero delta
        if isDragTracking && !isDragPounceActive && mouseMoved {
            dragAccumulatedDistance += mouseDelta
            if dragAccumulatedDistance >= configuration.dragPounceThreshold {
                enterDragPounce()
            }
        }
        if isDragPounceActive {
            if mouseMoved || dragEventThisStep {
                dragIdleElapsed = 0
            } else {
                dragIdleElapsed += dt
                if dragIdleElapsed >= configuration.dragPounceTimeout {
                    clearDragState()
                }
            }
        }
        dragEventThisStep = false

        // Cooldowns & decaying scroll accumulator
        scrollCooldown = max(0, scrollCooldown - dt)
        petCooldown = max(0, petCooldown - dt)
        dizzyCooldown = max(0, dizzyCooldown - dt)
        if dt > 0 {
            scrollAccumulator *= exp(-configuration.scrollDecayRate * dt)
            if abs(scrollAccumulator) < 0.05 {
                scrollAccumulator = 0
            }
        }

        if previewAction != nil {
            stepPreviewMode(deltaTime: dt, mouseLocation: safeMouse)
            return pose
        }

        // Gesture recognition works identically in both Basic Follow Mode and Full Interactive Mode
        if dt > 0 {
            processBackAndForthGesture(
                mouseDelta: mouseDeltaVec,
                mouseLocation: safeMouse,
                deltaTime: dt
            )
        }

        // Wake immediately from sit/lieDown/sleep if cursor moves or action is pending
        if mouseMoved {
            pendingWakeStretch = false
            wakeFromStationaryIfNeeded(allowWakeUpTransition: !isDragPounceActive && actionQueue.isEmpty && activeAction == nil)
        }

        // Follow cursor smoothly (analytical critically damped spring or lightweight exponential)
        let prevPosition = position
        let target = Self.targetPosition(for: safeMouse, offset: configuration.followOffset)
        if dt > 0 {
            switch followFeelMode {
            case .spring:
                let rawOmega = isDragPounceActive
                    ? configuration.dragPounceSpringOmega
                    : configuration.springAngularFrequency
                let omega = (rawOmega.isFinite && rawOmega > 0.1) ? rawOmega : 11.5
                let x0 = (position.x - target.x).isFinite ? (position.x - target.x) : 0.0
                let y0 = (position.y - target.y).isFinite ? (position.y - target.y) : 0.0
                let vx0 = followVelocity.x.isFinite ? followVelocity.x : 0.0
                let vy0 = followVelocity.y.isFinite ? followVelocity.y : 0.0

                let expTerm = exp(-omega * dt)
                let c1x = x0
                let c2x = vx0 + omega * x0
                let newX = (c1x + c2x * dt) * expTerm
                let newVx = (c2x - omega * (c1x + c2x * dt)) * expTerm

                let c1y = y0
                let c2y = vy0 + omega * y0
                let newY = (c1y + c2y * dt) * expTerm
                let newVy = (c2y - omega * (c1y + c2y * dt)) * expTerm

                let candidatePos = CGPoint(x: target.x + newX, y: target.y + newY)
                let candidateDist = hypot(target.x - candidatePos.x, target.y - candidatePos.y)
                let candidateSpeed = hypot(newVx, newVy)

                if candidateDist < configuration.positionConvergenceEpsilon
                    && candidateSpeed < configuration.springVelocityConvergenceEpsilon {
                    position = target
                    followVelocity = .zero
                } else {
                    position = candidatePos
                    followVelocity = CGPoint(x: newVx, y: newVy)
                }

            case .exponential:
                let dx = target.x - position.x
                let dy = target.y - position.y
                let posAlpha = 1.0 - exp(-configuration.followRate * dt)
                let stepX = dx * posAlpha
                let stepY = dy * posAlpha
                position.x += stepX
                position.y += stepY
                followVelocity = CGPoint(x: stepX / dt, y: stepY / dt)
            }
        }

        let remainingDistance = hypot(target.x - position.x, target.y - position.y)
        let instSpeed = dt > 0 ? hypot(position.x - prevPosition.x, position.y - prevPosition.y) / dt : 0.0
        let speedAlpha = dt > 0 ? (1.0 - exp(-14.0 * dt)) : 1.0
        previousSmoothedSpeed = smoothedSpeed
        smoothedSpeed += (instSpeed - smoothedSpeed) * speedAlpha
        if instSpeed < 0.5 && remainingDistance <= configuration.positionConvergenceEpsilon {
            smoothedSpeed = 0
        }

        // Hysteresis locomotion switching: idle <-> walk <-> run
        updateLocomotionMode(remainingDistance: remainingDistance)

        // Advance active action or pop from click/roll queue
        advanceActiveAction(deltaTime: dt, mouseLocation: safeMouse)

        // Update cascading facing yaw (head -> neck -> chest -> pelvis)
        updateOrientation(
            mouseLocation: safeMouse,
            targetDelta: CGPoint(x: target.x - prevPosition.x, y: target.y - prevPosition.y),
            remainingDistance: remainingDistance,
            deltaTime: dt
        )

        // Determine final behavior state & stationary progression
        previousBehaviorState = behaviorState
        let isConverged = remainingDistance <= configuration.positionConvergenceEpsilon
        if let currentAction = activeAction {
            behaviorState = currentAction.behavior
            stationaryDuration = 0
            lieDownElapsed = 0
            sleepTimeAccumulated = 0
        } else if isDragPounceActive {
            behaviorState = .dragPounce
            stationaryDuration = 0
            lieDownElapsed = 0
            sleepTimeAccumulated = 0
        } else if mouseMoved || !isConverged || locomotionMode != .idle {
            behaviorState = locomotionMode
            stationaryDuration = 0
            lieDownElapsed = 0
            sleepTimeAccumulated = 0
        } else {
            // Stationary & converged & no active action playing
            if !isBlinking {
                stationaryDuration += dt
            }
            if stationaryDuration >= configuration.lieDownDelay {
                lieDownElapsed += dt
                if lieDownElapsed >= configuration.lieDownTransitionDuration {
                    behaviorState = .sleep
                    sleepTimeAccumulated += dt
                } else {
                    behaviorState = .lieDown
                }
            } else if stationaryDuration >= configuration.waitThinkingDelay {
                behaviorState = .waitThinking
                lieDownElapsed = 0
            } else if stationaryDuration >= configuration.sitDelay {
                behaviorState = .sit
                lieDownElapsed = 0
            } else {
                behaviorState = .idle
                lieDownElapsed = 0
            }
        }

        // Update secondary springs (squash/stretch, pitch overshoot, tail ripple, ear elastic micro-flutter)
        advanceSecondarySprings(deltaTime: dt, previousState: previousBehaviorState)

        // Smooth posture blends
        updatePostureBlends(deltaTime: dt)

        // Advance gait, tail, breathing, blink, particles
        advanceCyclesAndParticles(
            deltaTime: dt,
            worldDelta: CGPoint(x: position.x - prevPosition.x, y: position.y - prevPosition.y),
            mouseLocation: safeMouse
        )

        // Three-tier dynamic refresh mode:
        // Never sleep or drop to resting while an action, dragPounce, dragYarn fade, or blink is playing!
        if activeAction != nil || isDragPounceActive || dragYarnAlpha > 0 || isBlinking || mouseMoved || !isConverged || locomotionMode != .idle {
            refreshTier = .active
        } else if behaviorState == .sleep {
            refreshTier = .sleeping
        } else if stationaryDuration >= configuration.restingDelay {
            refreshTier = .resting
        } else {
            refreshTier = .active
        }

        return pose
    }

    /// Evaluates wake conditions during Tier 3 low-power `.sleeping` mode.
    public mutating func pollSleep(
        mouseLocation: CGPoint,
        deltaTime: TimeInterval,
        events: [CatInputEvent] = []
    ) -> SleepPollResult {
        let dt = max(deltaTime, 0)
        let safeMouse = CGPoint(
            x: mouseLocation.x.isFinite ? mouseLocation.x : lastMouseLocation.x,
            y: mouseLocation.y.isFinite ? mouseLocation.y : lastMouseLocation.y
        )
        let mouseDelta = hypot(safeMouse.x - lastMouseLocation.x, safeMouse.y - lastMouseLocation.y)
        let hasCursorMoved = mouseDelta > configuration.movementDetectionEpsilon

        let hasWakeInputEvent = events.contains { event in
            switch event {
            case .leftClick, .rightClick, .otherClick, .scroll, .mouseDragged, .meow:
                return true
            case .mouseMoved, .mouseUp:
                return false
            }
        }

        if hasWakeInputEvent && previewAction == nil {
            enqueueInputEvents(events)
            if hasCursorMoved {
                lastMouseLocation = safeMouse
            }
            wakeFromStationaryIfNeeded(allowWakeUpTransition: actionQueue.isEmpty && activeAction == nil && !isDragPounceActive)
            refreshTier = .active
            return SleepPollResult(shouldWake: true, wakeReason: .inputEvent)
        }

        if events.contains(.mouseUp) && previewAction == nil {
            clearDragState()
        }

        if hasCursorMoved {
            lastMouseLocation = safeMouse
            wakeFromStationaryIfNeeded(allowWakeUpTransition: true)
            refreshTier = .active
            return SleepPollResult(shouldWake: true, wakeReason: .mouseMoved)
        }

        // Gently advance sleeping breathing & sleep Z particles without leaving sleep
        elapsedTime += dt
        sleepTimeAccumulated += dt
        breathPhase += dt * 1.9
        tailPhase += dt * 0.7
        emitPeriodicParticles(deltaTime: dt)
        updateParticles(deltaTime: dt)
        rebuildPose(mouseLocation: safeMouse, deltaTime: dt)

        refreshTier = .sleeping
        return SleepPollResult(shouldWake: false, wakeReason: nil)
    }

    // MARK: - Private Helpers

    private mutating func stepPreviewMode(deltaTime dt: TimeInterval, mouseLocation: CGPoint) {
        guard let preview = previewAction else { return }
        previewElapsed += dt
        let prevPosition = position
        let anchor = previewAnchorPosition ?? position

        let headAlpha = dt > 0 ? (1.0 - exp(-configuration.headYawFollowRate * dt)) : 1.0

        switch preview {
        case .idle:
            position = anchor
            behaviorState = .idle
            smoothedSpeed = 0
            let orient = Self.previewOrientation(for: .idle, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)

        case .walk:
            let radius = 48.0
            let omega = 1.45
            let angle = previewElapsed * omega
            let nextPos = CGPoint(x: anchor.x + cos(angle) * radius, y: anchor.y + sin(angle) * radius)
            let tangentYaw = AngleMath.normalizeAngle(angle + .pi * 0.5)
            position = nextPos
            stepCascadingYaws(
                targetHeadYaw: AngleMath.normalizeAngle(tangentYaw + 0.15),
                targetBodyYaw: tangentYaw,
                isLocomoting: true,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, 0.0, t: headAlpha)
            behaviorState = .walk
            smoothedSpeed = 120.0

        case .run:
            position = anchor
            let orient = Self.previewOrientation(for: .run, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            behaviorState = .run
            smoothedSpeed = 480.0

        case .sit:
            position = anchor
            let orient = Self.previewOrientation(for: .sit, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            behaviorState = .sit
            smoothedSpeed = 0

        case .waitThinking:
            position = anchor
            let orient = Self.previewOrientation(for: .waitThinking, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            behaviorState = .waitThinking
            smoothedSpeed = 0

        case .lieDown:
            position = anchor
            let orient = Self.previewOrientation(for: .lieDown, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            behaviorState = .lieDown
            smoothedSpeed = 0

        case .sleep:
            position = anchor
            let orient = Self.previewOrientation(for: .sleep, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            behaviorState = .sleep
            smoothedSpeed = 0

        case .dragPounce:
            position = anchor
            let orient = Self.previewOrientation(for: .dragPounce, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            behaviorState = .dragPounce
            smoothedSpeed = 140.0

        case .purr:
            position = anchor
            behaviorState = .purr
            smoothedSpeed = 0
            if activeAction == nil {
                activeAction = ActiveAction(
                    behavior: .purr,
                    elapsed: 0,
                    duration: configuration.purrActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false,
                    baseYaw: Self.screenFacingYaw
                )
            }

        case .dizzy:
            position = anchor
            behaviorState = .dizzy
            smoothedSpeed = 0
            if activeAction == nil {
                activeAction = ActiveAction(
                    behavior: .dizzy,
                    elapsed: 0,
                    duration: configuration.dizzyActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false,
                    baseYaw: Self.screenFacingYaw
                )
            }

        case .wakeUp, .stretch, .pawLeft, .pawRight, .pawBoth, .roll, .meow:
            position = anchor
            smoothedSpeed = 0
            let orient = Self.previewOrientation(for: preview, elapsed: previewElapsed)
            stepCascadingYaws(
                targetHeadYaw: orient.headYaw,
                targetBodyYaw: orient.bodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, orient.headPitch, t: headAlpha)
            if activeAction == nil {
                previewLoopCooldown -= dt
                if previewLoopCooldown <= 0 {
                    previewLoopCooldown = 0.50
                    switch preview {
                    case .wakeUp: startAction(.wakeUp)
                    case .stretch: startAction(.stretch)
                    case .pawLeft: startAction(.pawLeft)
                    case .pawRight: startAction(.pawRight)
                    case .pawBoth: startAction(.pawBoth)
                    case .roll: startAction(.roll(direction: 1.0))
                    case .meow: startAction(.meow)
                    default: break
                    }
                } else {
                    behaviorState = (preview == .wakeUp) ? .sleep : .idle
                }
            }
        }

        previousBehaviorState = behaviorState
        if let action = activeAction {
            behaviorState = action.behavior
        }
        advanceActiveAction(deltaTime: dt, mouseLocation: mouseLocation)
        advanceSecondarySprings(deltaTime: dt, previousState: previousBehaviorState)
        if preview == .lieDown {
            let cycleLen = configuration.lieDownTransitionDuration + 0.70
            let cycleT = previewElapsed.truncatingRemainder(dividingBy: cycleLen)
            if cycleT <= configuration.lieDownTransitionDuration {
                let p = cycleT / max(0.05, configuration.lieDownTransitionDuration)
                lieBlend = AngleMath.smoothstep(p)
                sitBlend = 0.35 * (1.0 - lieBlend)
            } else if cycleT <= configuration.lieDownTransitionDuration + 0.40 {
                lieBlend = 1.0
                sitBlend = 0.0
            } else {
                let resetP = (cycleT - configuration.lieDownTransitionDuration - 0.40) / 0.30
                lieBlend = 1.0 - AngleMath.smoothstep(resetP)
                sitBlend = 0.35 * AngleMath.smoothstep(resetP)
            }
        } else {
            updatePostureBlends(deltaTime: dt)
        }
        advanceCyclesAndParticles(
            deltaTime: dt,
            worldDelta: CGPoint(x: position.x - prevPosition.x, y: position.y - prevPosition.y),
            mouseLocation: mouseLocation
        )
        refreshTier = .active
    }

    private static func previewOrientation(
        for preview: ActionPreviewKind,
        elapsed: TimeInterval
    ) -> (bodyYaw: Double, headYaw: Double, headPitch: Double) {
        switch preview {
        case .idle:
            return (
                Self.screenFacingYaw,
                AngleMath.normalizeAngle(Self.screenFacingYaw + sin(elapsed * 1.15) * 0.10),
                0.0
            )
        case .walk:
            return (Self.screenFacingYaw, Self.screenFacingYaw, 0.0)
        case .run:
            return (
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.28),
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22),
                0.05
            )
        case .sit, .lieDown, .sleep, .wakeUp, .meow:
            return (Self.screenFacingYaw, Self.screenFacingYaw, 0.0)
        case .waitThinking:
            return (
                Self.screenFacingYaw,
                AngleMath.normalizeAngle(Self.screenFacingYaw + sin(elapsed * 1.4) * 0.08),
                0.0
            )
        case .pawLeft:
            return (
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.24),
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.24),
                0.06
            )
        case .pawRight:
            return (
                AngleMath.normalizeAngle(Self.screenFacingYaw - 0.24),
                AngleMath.normalizeAngle(Self.screenFacingYaw - 0.24),
                0.06
            )
        case .pawBoth:
            return (Self.screenFacingYaw, Self.screenFacingYaw, 0.04)
        case .stretch:
            return (
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.28),
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22),
                0.0
            )
        case .roll:
            return (
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22),
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22),
                0.08
            )
        case .dragPounce:
            return (
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.26),
                AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22),
                0.0
            )
        case .purr, .dizzy:
            return (Self.screenFacingYaw, Self.screenFacingYaw, 0.0)
        }
    }

    private func previewBehavior(for preview: ActionPreviewKind) -> CatBehaviorState {
        switch preview {
        case .idle: return .idle
        case .walk: return .walk
        case .run: return .run
        case .sit: return .sit
        case .waitThinking: return .waitThinking
        case .lieDown: return .lieDown
        case .sleep: return .sleep
        case .wakeUp: return .wakeUp
        case .pawLeft: return .pawLeft
        case .pawRight: return .pawRight
        case .pawBoth: return .pawBoth
        case .dizzy: return .dizzy
        case .purr: return .purr
        case .stretch: return .stretch
        case .meow: return .meow
        case .roll: return .roll
        case .dragPounce: return .dragPounce
        }
    }

    private mutating func enterDragPounce() {
        isDragPounceActive = true
        dragIdleElapsed = 0
        // Cancel initial click paw swipe so drag immediately transitions into pounce
        if let active = activeAction,
           active.behavior == .pawLeft || active.behavior == .pawRight || active.behavior == .pawBoth {
            activeAction = nil
            bodyRoll = 0
        }
        actionQueue.removeAll {
            $0.behavior == .pawLeft || $0.behavior == .pawRight || $0.behavior == .pawBoth
        }
        stationaryDuration = 0
        lieDownElapsed = 0
        refreshTier = .active
    }

    private mutating func clearDragState() {
        isDragTracking = false
        dragAccumulatedDistance = 0
        isDragPounceActive = false
        dragIdleElapsed = 0
    }

    private mutating func wakeFromStationaryIfNeeded(allowWakeUpTransition: Bool = false) {
        let wasRestingLow = (behaviorState == .sleep) || (behaviorState == .lieDown && lieBlend > 0.35)
        let hadLongNap = sleepTimeAccumulated >= 8.0
        stationaryDuration = 0
        lieDownElapsed = 0
        sleepTimeAccumulated = 0
        if allowWakeUpTransition && wasRestingLow && activeAction == nil && actionQueue.isEmpty {
            pendingWakeStretch = hadLongNap
            startAction(.wakeUp)
            return
        }
        if behaviorState == .sit || behaviorState == .waitThinking || behaviorState == .lieDown || behaviorState == .sleep {
            behaviorState = .idle
        }
        refreshTier = .active
    }

    private mutating func enqueueQueuedAction(_ action: QueuedAction) {
        if actionQueue.count >= configuration.maxClickQueueSize {
            actionQueue.removeFirst()
        }
        actionQueue.append(action)
    }

    private mutating func startAction(_ queued: QueuedAction) {
        let duration: TimeInterval
        let rollDir: Double
        switch queued {
        case .pawLeft, .pawRight:
            duration = configuration.pawActionDuration
            rollDir = 1.0
        case .pawBoth:
            duration = configuration.pawBothActionDuration
            rollDir = 1.0
        case let .roll(direction):
            duration = configuration.rollActionDuration
            rollDir = direction
        case .meow:
            duration = configuration.meowActionDuration
            rollDir = 1.0
        case .wakeUp:
            duration = configuration.wakeUpActionDuration
            rollDir = 1.0
        case .stretch:
            duration = configuration.stretchActionDuration
            rollDir = 1.0
        }

        activeAction = ActiveAction(
            behavior: queued.behavior,
            elapsed: 0,
            duration: duration,
            rollDirection: rollDir,
            sparkEmitted: false,
            baseYaw: pelvisYaw
        )
        behaviorState = queued.behavior
        if queued == .wakeUp {
            sitBlend = 0
            lieBlend = 1.0
        } else {
            sitBlend = 0
            lieBlend = 0
        }
        if queued == .pawBoth {
            squashVelocity += 0.65
        } else if queued == .pawLeft || queued == .pawRight {
            squashVelocity -= 0.35
        }
        stationaryDuration = 0
        lieDownElapsed = 0
        refreshTier = .active
    }

    private mutating func advanceActiveAction(deltaTime dt: TimeInterval, mouseLocation: CGPoint) {
        if activeAction == nil && !actionQueue.isEmpty {
            let next = actionQueue.removeFirst()
            startAction(next)
        }

        guard var action = activeAction else {
            bodyRoll = 0
            return
        }

        action.elapsed += dt
        let progress = action.duration > 0 ? AngleMath.clamp(action.elapsed / action.duration, min: 0, max: 1) : 1.0

        switch action.behavior {
        case .roll:
            // Ball up briefly first [0, 0.12], perform compact 360-deg wool-ball spin [0.12, 0.88], untuck [0.88, 1.0]
            let spinU = AngleMath.clamp((progress - 0.12) / 0.76, min: 0.0, max: 1.0)
            let eased = AngleMath.smoothstep(spinU)
            bodyRoll = eased * (.pi * 2.0) * action.rollDirection
        case .dizzy:
            // Two-stage Spin and Fall:
            // Stage 1 (0..0.21, ~0.75s): fast in-place dizzy spin (>= 1.5 revolutions) with cascading spine lag
            // Stage 2 (0.21..1.0, ~2.85s): landing squash cushion + 180-deg belly-up fall
            if progress < 0.21 {
                let spinU = progress / 0.21
                let spinAngle = AngleMath.smoothstep(spinU) * (.pi * 4.0) // 2.0 full spins (>= 1.5), returns to baseYaw
                let targetSpinYaw = AngleMath.normalizeAngle(action.baseYaw + spinAngle)
                stepCascadingYaws(
                    targetHeadYaw: targetSpinYaw,
                    targetBodyYaw: targetSpinYaw,
                    isLocomoting: true,
                    deltaTime: dt,
                    rateMultiplier: 1.9
                )
                bodyRoll = sin(spinU * .pi * 6.0) * 0.18
            } else {
                if !action.fallImpulseInjected {
                    action.fallImpulseInjected = true
                    squashVelocity -= 1.45
                    pitchSpringVelocity += 0.95
                }
                let fallIn = AngleMath.smoothstep(min(1.0, (progress - 0.21) / 0.08))
                let fallOut = previewAction == .dizzy
                    ? 1.0
                    : AngleMath.smoothstep(min(1.0, (1.0 - progress) / 0.12))
                let bellyHold = min(fallIn, fallOut)
                bodyRoll = bellyHold * .pi + sin(progress * .pi * 12.0) * 0.09 * bellyHold
            }
        case .purr:
            // Purr and turn: joyful smooth in-place turn with head -> neck -> chest -> pelvis cascade
            let turnAngle = AngleMath.smoothstep(progress) * (.pi * 2.0)
            let turnYaw = AngleMath.normalizeAngle(action.baseYaw + turnAngle)
            stepCascadingYaws(
                targetHeadYaw: turnYaw,
                targetBodyYaw: turnYaw,
                isLocomoting: true,
                deltaTime: dt
            )
            bodyRoll = 0
        case .pawLeft, .pawRight, .pawBoth:
            bodyRoll = 0
            if !action.sparkEmitted && progress >= 0.42 {
                action.sparkEmitted = true
                emitPawSpark(behavior: action.behavior, mouseLocation: mouseLocation)
            }
        case .wakeUp:
            bodyRoll = 0
            lieBlend = 1.0 - AngleMath.smoothstep(progress)
        default:
            bodyRoll = 0
        }

        if action.elapsed >= action.duration {
            let finishedBehavior = action.behavior
            activeAction = nil
            if previewAction != .dizzy {
                bodyRoll = 0
            }
            if finishedBehavior == .wakeUp && pendingWakeStretch && previewAction == nil {
                pendingWakeStretch = false
                startAction(.stretch)
                return
            }
            // Immediately dequeue next click/roll/meow if queued so rapid inputs play smoothly back-to-back
            if !actionQueue.isEmpty {
                let next = actionQueue.removeFirst()
                startAction(next)
            }
        } else {
            activeAction = action
        }
    }

    private mutating func updateLocomotionMode(remainingDistance: Double) {
        switch locomotionMode {
        case .idle:
            if smoothedSpeed >= configuration.walkEnterSpeed || remainingDistance > 9.0 {
                locomotionMode = smoothedSpeed >= configuration.runEnterSpeed ? .run : .walk
            }
        case .walk:
            if smoothedSpeed >= configuration.runEnterSpeed {
                locomotionMode = .run
            } else if smoothedSpeed <= configuration.walkExitSpeed && remainingDistance <= configuration.positionConvergenceEpsilon * 2.5 {
                locomotionMode = .idle
            }
        case .run:
            if smoothedSpeed <= configuration.runExitSpeed {
                locomotionMode = smoothedSpeed <= configuration.walkExitSpeed ? .idle : .walk
            }
        default:
            locomotionMode = .idle
        }
    }

    private mutating func stepCascadingYaws(
        targetHeadYaw: Double,
        targetBodyYaw: Double,
        isLocomoting: Bool,
        deltaTime dt: Double,
        rateMultiplier: Double = 1.0
    ) {
        let prevHead = headYaw
        let prevPelvis = pelvisYaw

        let headAlpha = dt > 0 ? (1.0 - exp(-configuration.headYawFollowRate * rateMultiplier * dt)) : 1.0
        let neckAlpha = dt > 0 ? (1.0 - exp(-configuration.neckYawFollowRate * rateMultiplier * dt)) : 1.0
        let chestAlpha = dt > 0 ? (1.0 - exp(-configuration.chestYawFollowRate * rateMultiplier * dt)) : 1.0
        let pelvisAlpha = dt > 0 ? (1.0 - exp(-configuration.pelvisYawFollowRate * rateMultiplier * dt)) : 1.0

        headYaw = AngleMath.lerpAngle(from: headYaw, to: targetHeadYaw, t: headAlpha)

        if isLocomoting {
            neckYaw = AngleMath.lerpAngle(from: neckYaw, to: headYaw, t: neckAlpha)
            let chestTarget = AngleMath.lerpAngle(from: neckYaw, to: targetBodyYaw, t: 0.18)
            chestYaw = AngleMath.lerpAngle(from: chestYaw, to: chestTarget, t: chestAlpha)
            pelvisYaw = AngleMath.lerpAngle(from: pelvisYaw, to: chestYaw, t: pelvisAlpha)
        } else {
            let neckTarget = AngleMath.lerpAngle(from: chestYaw, to: headYaw, t: 0.72)
            neckYaw = AngleMath.lerpAngle(from: neckYaw, to: neckTarget, t: neckAlpha)
            let bodyGap = AngleMath.shortestAngleDelta(from: chestYaw, to: targetBodyYaw)
            let neckGap = AngleMath.shortestAngleDelta(from: chestYaw, to: neckYaw)
            let chestTarget = (abs(bodyGap) > 0.05 && bodyGap * neckGap > 0 && abs(neckGap) < abs(bodyGap))
                ? neckYaw
                : targetBodyYaw
            chestYaw = AngleMath.lerpAngle(from: chestYaw, to: chestTarget, t: chestAlpha)
            pelvisYaw = AngleMath.lerpAngle(from: pelvisYaw, to: chestYaw, t: pelvisAlpha)
        }

        // Prevent unnatural spine kinks on instant 180-deg reversals
        let chestDeltaFromPelvis = AngleMath.clamp(AngleMath.shortestAngleDelta(from: pelvisYaw, to: chestYaw), min: -0.62, max: 0.62)
        chestYaw = AngleMath.normalizeAngle(pelvisYaw + chestDeltaFromPelvis)
        let neckDeltaFromChest = AngleMath.clamp(AngleMath.shortestAngleDelta(from: chestYaw, to: neckYaw), min: -0.72, max: 0.72)
        neckYaw = AngleMath.normalizeAngle(chestYaw + neckDeltaFromChest)

        if dt > 1e-4 {
            headYawVelocity = AngleMath.shortestAngleDelta(from: prevHead, to: headYaw) / dt
            pelvisYawVelocity = AngleMath.shortestAngleDelta(from: prevPelvis, to: pelvisYaw) / dt
        } else {
            headYawVelocity = 0
            pelvisYawVelocity = 0
        }
    }

    private mutating func updateOrientation(
        mouseLocation: CGPoint,
        targetDelta: CGPoint,
        remainingDistance: Double,
        deltaTime dt: Double
    ) {
        if activeAction?.behavior == .purr || activeAction?.behavior == .dizzy {
            return
        }

        let moveDist = hypot(targetDelta.x, targetDelta.y)
        let headAlpha = dt > 0 ? (1.0 - exp(-configuration.headYawFollowRate * dt)) : 1.0

        if moveDist > 1.2 && (locomotionMode == .walk || locomotionMode == .run) {
            let moveYaw = atan2(targetDelta.y, targetDelta.x)
            stepCascadingYaws(
                targetHeadYaw: moveYaw,
                targetBodyYaw: moveYaw,
                isLocomoting: true,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, 0.05, t: headAlpha)
        } else {
            // Stationary, sitting, sleeping, and screen-facing interactions smoothly converge toward screenFacingYaw
            let targetBodyYaw: Double
            let targetHeadYaw: Double
            let targetPitch: Double

            switch activeAction?.behavior {
            case .pawLeft:
                targetBodyYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.24)
                targetHeadYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.24)
                targetPitch = 0.06
            case .pawRight:
                targetBodyYaw = AngleMath.normalizeAngle(Self.screenFacingYaw - 0.24)
                targetHeadYaw = AngleMath.normalizeAngle(Self.screenFacingYaw - 0.24)
                targetPitch = 0.06
            case .stretch:
                targetBodyYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.26)
                targetHeadYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22)
                targetPitch = 0.0
            case .roll:
                targetBodyYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22)
                targetHeadYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.22)
                targetPitch = 0.08
            case .pawBoth, .meow, .wakeUp:
                targetBodyYaw = Self.screenFacingYaw
                targetHeadYaw = Self.screenFacingYaw
                targetPitch = 0.04
            default:
                if isDragPounceActive {
                    targetBodyYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.24)
                    targetHeadYaw = AngleMath.normalizeAngle(Self.screenFacingYaw + 0.20)
                    targetPitch = 0.0
                } else {
                    targetBodyYaw = Self.screenFacingYaw
                    targetHeadYaw = Self.screenFacingYaw
                    targetPitch = 0.0
                }
            }

            stepCascadingYaws(
                targetHeadYaw: targetHeadYaw,
                targetBodyYaw: targetBodyYaw,
                isLocomoting: false,
                deltaTime: dt
            )
            headPitch = AngleMath.lerp(headPitch, targetPitch, t: headAlpha)
        }
        _ = remainingDistance
        _ = mouseLocation
    }

    private mutating func advanceSecondarySprings(deltaTime dt: TimeInterval, previousState: CatBehaviorState) {
        // Inject impulses on locomotion start/stop & sitting transitions
        if (previousState == .walk || previousState == .run) && (behaviorState == .idle || behaviorState == .sit) {
            tailRippleEnergy = min(1.0, tailRippleEnergy + 0.85)
            squashVelocity -= 0.78
            pitchSpringVelocity += 1.35
        } else if previousState == .idle && (behaviorState == .sit || behaviorState == .lieDown) {
            tailRippleEnergy = min(1.0, tailRippleEnergy + 0.55)
            squashVelocity -= 0.55
        } else if (previousState == .idle || previousState == .sit) && (behaviorState == .walk || behaviorState == .run) {
            squashVelocity += 0.55
            pitchSpringVelocity -= 0.85
        }

        // Decay post-stop/sit tail ripple within ~0.7-0.9s without blocking stationary sleep progression
        if dt > 0 {
            tailRippleEnergy *= exp(-dt / 0.26)
            if tailRippleEnergy < 0.005 {
                tailRippleEnergy = 0
            }
            tailRipplePhase += dt * 11.5
            if tailRipplePhase > .pi * 200 {
                tailRipplePhase.formTruncatingRemainder(dividingBy: .pi * 2)
            }
        }

        // Target volume-preserving squash & stretch
        var targetSquash = 1.0
        switch behaviorState {
        case .run:
            targetSquash = 1.0 + sin(gaitPhase * 2.0) * 0.045 + 0.03
        case .walk:
            targetSquash = 1.0 + sin(gaitPhase * 2.0) * 0.020
        case .pawBoth:
            let p = activeAction.map { $0.duration > 0 ? AngleMath.clamp($0.elapsed / $0.duration, min: 0, max: 1) : 0 } ?? 0
            targetSquash = 1.0 + CatSkeletonBuilder.pawSwipeCurve(p) * 0.09
        case .pawLeft, .pawRight:
            let p = activeAction.map { $0.duration > 0 ? AngleMath.clamp($0.elapsed / $0.duration, min: 0, max: 1) : 0 } ?? 0
            targetSquash = 1.0 + CatSkeletonBuilder.pawSwipeCurve(p) * 0.05
        case .dragPounce, .stretch:
            targetSquash = 1.07
        case .sit:
            targetSquash = 1.0
        default:
            targetSquash = 1.0
        }

        guard dt > 0 else { return }

        // Damped spring integration for squashStretch
        let squashAccel = (targetSquash - squashStretch) * 140.0 - squashVelocity * 16.0
        squashVelocity += squashAccel * dt
        squashStretch = AngleMath.clamp(squashStretch + squashVelocity * dt, min: 0.87, max: 1.15)

        // Damped spring integration for start/stop body pitch overshoot
        let pitchAccel = (0.0 - bodyPitchOffset) * 120.0 - pitchSpringVelocity * 15.0
        pitchSpringVelocity += pitchAccel * dt
        bodyPitchOffset = AngleMath.clamp(bodyPitchOffset + pitchSpringVelocity * dt, min: -0.20, max: 0.20)

        // Ear elastic micro-flutter driven by head angular velocity, speed changes & subtle idle micro-twitches
        let turnTorque = AngleMath.clamp(-headYawVelocity * 0.014, min: -0.10, max: 0.10)
        let speedDelta = (smoothedSpeed - previousSmoothedSpeed) / max(1e-3, dt)
        let accelTorque = AngleMath.clamp(-speedDelta * 0.000045, min: -0.06, max: 0.06)

        var idleTwitchLeft = 0.0
        var idleTwitchRight = 0.0
        if behaviorState == .idle || behaviorState == .sit || behaviorState == .waitThinking {
            earIdleTwitchCooldown -= dt
            if earIdleTwitchCooldown <= 0 {
                earIdleTwitchCooldown = 3.2
                if Int(elapsedTime) % 2 == 0 {
                    leftEarVelocity += 1.45
                } else {
                    rightEarVelocity += 1.45
                }
            }
            idleTwitchLeft = sin(elapsedTime * 1.7) * 0.015
            idleTwitchRight = cos(elapsedTime * 1.5) * 0.015
        }

        let targetLeftEar = AngleMath.clamp(turnTorque + accelTorque + idleTwitchLeft, min: -0.13, max: 0.13)
        let targetRightEar = AngleMath.clamp(-turnTorque + accelTorque + idleTwitchRight, min: -0.13, max: 0.13)

        let leftEarAccel = (targetLeftEar - leftEarFlutter) * 185.0 - leftEarVelocity * 14.5
        leftEarVelocity += leftEarAccel * dt
        leftEarFlutter = AngleMath.clamp(leftEarFlutter + leftEarVelocity * dt, min: -0.14, max: 0.14)

        let rightEarAccel = (targetRightEar - rightEarFlutter) * 185.0 - rightEarVelocity * 14.5
        rightEarVelocity += rightEarAccel * dt
        rightEarFlutter = AngleMath.clamp(rightEarFlutter + rightEarVelocity * dt, min: -0.14, max: 0.14)
    }

    private mutating func updatePostureBlends(deltaTime dt: TimeInterval) {
        let blendRate = dt > 0 ? (1.0 - exp(-9.0 * dt)) : 1.0
        let targetSit: Double
        let targetLie: Double

        switch behaviorState {
        case .sit, .waitThinking:
            targetSit = 1.0
            targetLie = 0.0
        case .lieDown, .sleep:
            targetSit = 0.0
            targetLie = 1.0
        default:
            targetSit = 0.0
            targetLie = 0.0
        }

        sitBlend = AngleMath.lerp(sitBlend, targetSit, t: blendRate)
        lieBlend = AngleMath.lerp(lieBlend, targetLie, t: blendRate)
    }

    private mutating func advanceCyclesAndParticles(
        deltaTime dt: TimeInterval,
        worldDelta: CGPoint,
        mouseLocation: CGPoint
    ) {
        let speedNorm = AngleMath.clamp(smoothedSpeed / 650.0, min: 0.0, max: 1.0)
        if behaviorState == .walk || behaviorState == .run {
            let gaitRate = behaviorState == .run ? (13.0 + speedNorm * 6.0) : (7.5 + speedNorm * 4.5)
            gaitPhase += dt * gaitRate
        }
        if gaitPhase > .pi * 200 {
            gaitPhase.formTruncatingRemainder(dividingBy: .pi * 2)
        }

        let tailRate = behaviorState == .purr ? 5.2 : (1.8 + speedNorm * 4.2)
        tailPhase += dt * tailRate
        if tailPhase > .pi * 200 {
            tailPhase.formTruncatingRemainder(dividingBy: .pi * 2)
        }

        breathPhase += dt * (behaviorState == .sleep ? 1.8 : 2.6)
        if breathPhase > .pi * 200 {
            breathPhase.formTruncatingRemainder(dividingBy: .pi * 2)
        }

        advanceBlink(deltaTime: dt)

        // Update gaze offset in [-1, 1]
        let dx = mouseLocation.x - position.x
        let dy = mouseLocation.y - position.y
        let dist = hypot(dx, dy)
        if dist > 0.001 {
            let scale = min(1.0, dist / 60.0)
            gazeOffset = CGPoint(x: (dx / dist) * scale, y: (dy / dist) * scale)
        } else {
            gazeOffset = .zero
        }

        // Update tail physics with pelvis angular velocity & post-stop/sit ripple decay
        let tailRoot = CatSkeletonBuilder.tailRootPoint(
            bodyYaw: pelvisYaw,
            sitBlend: sitBlend,
            lieBlend: lieBlend,
            elevationLift: 0,
            breathPhase: breathPhase
        )
        let basis = CatSkeletonBuilder.makeBasis(yaw: pelvisYaw, pitch: sitBlend * 0.56 - lieBlend * 0.06, roll: bodyRoll)
        let actionProgress = activeAction.map { $0.duration > 0 ? AngleMath.clamp($0.elapsed / $0.duration, min: 0, max: 1) : 1.0 } ?? 0.0
        tailSimulation.step(
            root: tailRoot,
            bodyForward: basis.forward,
            bodyLeft: basis.left,
            bodyUp: basis.up,
            worldDelta: worldDelta,
            tailPhase: tailPhase,
            behavior: behaviorState,
            deltaTime: dt,
            pelvisYawVelocity: pelvisYawVelocity,
            tailRippleEnergy: tailRippleEnergy,
            tailRipplePhase: tailRipplePhase,
            actionProgress: actionProgress
        )

        // Spawn & advance particles
        emitPeriodicParticles(deltaTime: dt)
        updateParticles(deltaTime: dt)

        // Advance drag yarn visibility & smooth 0.25s release fade-out
        if behaviorState == .dragPounce {
            dragYarnAlpha = 1.0
            dragYarnTime += dt
            dragYarnWasPreview = (previewAction == .dragPounce)
            if !dragYarnWasPreview {
                lastDragTargetMouse = mouseLocation
            }
        } else if dragYarnAlpha > 0 {
            dragYarnTime += dt
            let fadeDur = max(0.05, configuration.dragYarnFadeDuration)
            dragYarnAlpha = max(0.0, dragYarnAlpha - dt / fadeDur)
            if dragYarnAlpha == 0 {
                dragYarnWasPreview = false
            }
        }

        rebuildPose(mouseLocation: mouseLocation, deltaTime: dt)
    }

    private mutating func rebuildPose(mouseLocation: CGPoint, deltaTime dt: TimeInterval) {
        let speedNorm = AngleMath.clamp(smoothedSpeed / 650.0, min: 0.0, max: 1.0)
        let actionProgress: Double
        if let action = activeAction, action.duration > 0 {
            actionProgress = AngleMath.clamp(action.elapsed / action.duration, min: 0.0, max: 1.0)
        } else if behaviorState == .lieDown && configuration.lieDownTransitionDuration > 0 {
            if previewAction == .lieDown {
                actionProgress = lieBlend
            } else {
                actionProgress = AngleMath.clamp(lieDownElapsed / configuration.lieDownTransitionDuration, min: 0.0, max: 1.0)
            }
        } else {
            actionProgress = 0.0
        }

        let expression: CatFacialExpression
        switch behaviorState {
        case .purr:
            expression = .happy
        case .dizzy:
            expression = .dizzy
        case .sleep:
            expression = .sleepy
        case .meow:
            expression = .meow
        case .waitThinking:
            expression = .normal
        default:
            expression = eyeOpenness <= 0.18 ? .blink : .normal
        }

        let pawDir: Vec3
        if previewAction != nil {
            pawDir = Vec3(x: cos(headYaw), y: sin(headYaw), z: 0.12).normalized()
        } else {
            let toMouse = CGPoint(x: mouseLocation.x - position.x, y: mouseLocation.y - position.y)
            let toMouseLen = hypot(toMouse.x, toMouse.y)
            if toMouseLen > 0.01 {
                let mouseYaw = atan2(toMouse.y, toMouse.x)
                let clampedDelta = AngleMath.clamp(
                    AngleMath.shortestAngleDelta(from: chestYaw, to: mouseYaw),
                    min: -0.55,
                    max: 0.55
                )
                let finalYaw = AngleMath.normalizeAngle(chestYaw + clampedDelta)
                pawDir = Vec3(x: cos(finalYaw), y: sin(finalYaw), z: 0.12).normalized()
            } else {
                pawDir = Vec3(x: cos(headYaw), y: sin(headYaw), z: 0.12).normalized()
            }
        }

        let skeleton = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: behaviorState,
                expression: expression,
                bodyYaw: pelvisYaw,
                pelvisYaw: pelvisYaw,
                chestYaw: chestYaw,
                neckYaw: neckYaw,
                headYaw: headYaw,
                headPitch: headPitch,
                headRoll: headRoll,
                bodyRoll: bodyRoll,
                bodyPitchOffset: bodyPitchOffset,
                squashStretch: squashStretch,
                leftEarFlutter: leftEarFlutter,
                rightEarFlutter: rightEarFlutter,
                gaitPhase: gaitPhase,
                tailPhase: tailPhase,
                breathPhase: breathPhase,
                sitBlend: sitBlend,
                lieBlend: lieBlend,
                actionProgress: actionProgress,
                speedNormalized: speedNorm,
                eyeOpenness: eyeOpenness,
                gazeOffset: gazeOffset,
                pawTargetDirectionLocal: pawDir
            ),
            tailPoints: tailSimulation.nodes,
            tailRadii: tailSimulation.radii
        )

        let dragYarnOffset = CGPoint(
            x: lastDragTargetMouse.x - position.x,
            y: lastDragTargetMouse.y - position.y
        )
        let dragYarnState = DragYarnState(
            alpha: dragYarnAlpha,
            isPreview: dragYarnWasPreview,
            targetOffsetFromCat: dragYarnOffset,
            dragVelocity: followVelocity,
            time: dragYarnTime
        )

        pose = CatPose(
            position: position,
            skeleton: skeleton,
            particles: particles,
            dragYarn: dragYarnState
        )
        _ = dt
    }

    private mutating func advanceBlink(deltaTime dt: TimeInterval) {
        if behaviorState == .wakeUp {
            blinkElapsed = nil
            let p = activeAction.map { $0.duration > 0 ? AngleMath.clamp($0.elapsed / $0.duration, min: 0, max: 1) : 1.0 } ?? 1.0
            eyeOpenness = AngleMath.smoothstep(min(1.0, p / 0.35))
            return
        }
        if behaviorState == .sleep || behaviorState == .purr || behaviorState == .dizzy || behaviorState == .meow {
            blinkElapsed = nil
            eyeOpenness = behaviorState == .sleep ? 0.0 : 1.0
            return
        }

        if let elapsed = blinkElapsed {
            let nextElapsed = elapsed + dt
            let closeDur = configuration.blinkCloseDuration
            let holdDur = configuration.blinkHoldDuration
            let openDur = configuration.blinkOpenDuration
            let total = closeDur + holdDur + openDur

            if nextElapsed >= total {
                blinkElapsed = nil
                eyeOpenness = 1.0
                timeUntilNextBlink = blinkIntervalGenerator(configuration.blinkIntervalRange)
            } else {
                blinkElapsed = nextElapsed
                if nextElapsed < closeDur {
                    let t = closeDur > 0 ? nextElapsed / closeDur : 1.0
                    eyeOpenness = 1.0 - AngleMath.smoothstep(t)
                } else if nextElapsed < closeDur + holdDur {
                    eyeOpenness = 0.0
                } else {
                    let t = openDur > 0 ? (nextElapsed - closeDur - holdDur) / openDur : 1.0
                    eyeOpenness = AngleMath.smoothstep(t)
                }
            }
        } else {
            eyeOpenness = 1.0
            timeUntilNextBlink -= dt
            if timeUntilNextBlink <= 0 {
                blinkElapsed = 0
                advanceBlink(deltaTime: 0)
            }
        }
    }

    private mutating func resetXGestureTracking() {
        xConfirmedDirection = 0
        xCurrentStrokeDx = 0
        xCurrentStrokeDuration = 0
        xReverseCandidateDx = 0
        xReverseCandidateDuration = 0
        xQuietDuration = 0
    }

    private mutating func processBackAndForthGesture(
        mouseDelta: CGPoint,
        mouseLocation: CGPoint,
        deltaTime dt: TimeInterval
    ) {
        let maxWindow = max(configuration.petReversalWindow, configuration.dizzyReversalWindow)
        reversalSamples.removeAll { elapsedTime - $0.timestamp > maxWindow }

        guard dt > 1e-6 else { return }
        let dx = mouseDelta.x.isFinite ? mouseDelta.x : 0.0
        let vx = dx / dt
        let absVx = abs(vx)

        // Filter out micro-tremors & slow drift below X-axis deadzone
        guard absVx >= configuration.xDeadzoneSpeed else {
            xQuietDuration += dt
            if xQuietDuration > 0.18 {
                xConfirmedDirection = 0
                xCurrentStrokeDx = 0
                xCurrentStrokeDuration = 0
                xReverseCandidateDx = 0
                xReverseCandidateDuration = 0
            }
            return
        }

        xQuietDuration = 0
        let sign = vx > 0 ? 1 : -1
        let minDisp = max(4.0, configuration.minHorizontalReversalDistance)

        if xConfirmedDirection == 0 {
            if xCurrentStrokeDx == 0 || (dx * xCurrentStrokeDx >= 0) {
                xCurrentStrokeDx += dx
                xCurrentStrokeDuration += dt
            } else {
                xCurrentStrokeDx = dx
                xCurrentStrokeDuration = dt
            }
            if abs(xCurrentStrokeDx) >= minDisp {
                xConfirmedDirection = xCurrentStrokeDx > 0 ? 1 : -1
            }
            return
        }

        if sign == xConfirmedDirection {
            xCurrentStrokeDx += dx
            xCurrentStrokeDuration += dt
            xReverseCandidateDx = 0
            xReverseCandidateDuration = 0
        } else {
            xReverseCandidateDx += dx
            xReverseCandidateDuration += dt

            if abs(xReverseCandidateDx) >= minDisp {
                let completedDist = abs(xCurrentStrokeDx)
                let strokeSpeed = xCurrentStrokeDuration > 0.001
                    ? (completedDist / xCurrentStrokeDuration)
                    : absVx
                let distToCat = hypot(mouseLocation.x - position.x, mouseLocation.y - position.y)
                reversalSamples.append(
                    ReversalSample(
                        timestamp: elapsedTime,
                        speed: strokeSpeed,
                        horizontalDistance: completedDist,
                        distanceToCat: distToCat
                    )
                )

                xConfirmedDirection = sign
                xCurrentStrokeDx = xReverseCandidateDx
                xCurrentStrokeDuration = xReverseCandidateDuration
                xReverseCandidateDx = 0
                xReverseCandidateDuration = 0

                evaluateGestureTriggers()
            }
        }
    }

    private mutating func evaluateGestureTriggers() {
        let recentDizzy = reversalSamples.filter {
            elapsedTime - $0.timestamp <= configuration.dizzyReversalWindow
        }
        if recentDizzy.count >= configuration.dizzyRequiredReversals && dizzyCooldown <= 0 {
            let peakSpeed = recentDizzy.map(\.speed).max() ?? 0
            let avgSpeed = recentDizzy.map(\.speed).reduce(0, +) / Double(recentDizzy.count)
            let totalHorizontalTravel = recentDizzy.map(\.horizontalDistance).reduce(0, +)
            if (peakSpeed >= configuration.dizzyMinSpeed || avgSpeed >= configuration.dizzyMinSpeed * 0.85)
                && totalHorizontalTravel >= configuration.dizzyMinHorizontalTravel {
                dizzyCooldown = configuration.dizzyCooldown
                petCooldown = configuration.petCooldown
                reversalSamples.removeAll(keepingCapacity: true)
                actionQueue.removeAll(keepingCapacity: true)
                activeAction = ActiveAction(
                    behavior: .dizzy,
                    elapsed: 0,
                    duration: configuration.dizzyActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false,
                    baseYaw: pelvisYaw
                )
                wakeFromStationaryIfNeeded()
                return
            }
        }

        let recentPet = reversalSamples.filter {
            elapsedTime - $0.timestamp <= configuration.petReversalWindow
        }
        if recentPet.count >= configuration.petRequiredReversals
            && recentPet.count < max(configuration.petRequiredReversals + 1, configuration.dizzyRequiredReversals)
            && petCooldown <= 0
            && activeAction == nil {
            let closeCount = recentPet.filter { $0.distanceToCat <= configuration.petProximityRadius }.count
            let maxSpeed = recentPet.map(\.speed).max() ?? 0
            let avgSpeed = recentPet.map(\.speed).reduce(0, +) / Double(recentPet.count)

            if closeCount >= configuration.petRequiredReversals - 1
                && configuration.petSpeedRange.contains(avgSpeed)
                && maxSpeed < configuration.dizzyMinSpeed {
                petCooldown = configuration.petCooldown
                reversalSamples.removeAll(keepingCapacity: true)
                activeAction = ActiveAction(
                    behavior: .purr,
                    elapsed: 0,
                    duration: configuration.purrActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false,
                    baseYaw: pelvisYaw
                )
                wakeFromStationaryIfNeeded()
            }
        }
    }

    private mutating func emitPawSpark(behavior: CatBehaviorState, mouseLocation: CGPoint) {
        let toMouse = CGPoint(x: mouseLocation.x - position.x, y: mouseLocation.y - position.y)
        let len = hypot(toMouse.x, toMouse.y)
        let dir = len > 0.01 ? Vec3(x: toMouse.x / len, y: toMouse.y / len, z: 0) : Vec3(x: cos(bodyYaw), y: sin(bodyYaw), z: 0)
        let basePos = dir * 32.0 + Vec3(x: 0, y: 0, z: 36.0)
        particles.append(
            CatParticle(
                kind: .pawSpark,
                position: basePos,
                progress: 0,
                scale: behavior == .pawBoth ? 1.32 : 1.05,
                alpha: 1.0,
                rotation: elapsedTime * 2.0
            )
        )
    }

    private mutating func emitPeriodicParticles(deltaTime dt: TimeInterval) {
        particleSpawnTimer += dt

        switch behaviorState {
        case .sleep:
            let zCount = particles.filter { $0.kind == .sleepZ }.count
            if zCount < 3 && particleSpawnTimer >= 0.58 {
                particleSpawnTimer = 0
                let tierScale = 0.68 + Double(particleSpawnIndex % 3) * 0.28
                particleSpawnIndex += 1
                particles.append(
                    CatParticle(
                        kind: .sleepZ,
                        position: Vec3(x: 18.0 * cos(headYaw), y: 18.0 * sin(headYaw), z: 36.0),
                        progress: 0,
                        scale: tierScale,
                        alpha: 1.0,
                        rotation: 0
                    )
                )
            }
        case .purr:
            let heartCount = particles.filter { $0.kind == .heart }.count
            if heartCount < 3 && particleSpawnTimer >= 0.42 {
                particleSpawnTimer = 0
                let sideSign = (particleSpawnIndex % 2 == 0) ? 1.0 : -1.0
                particleSpawnIndex += 1
                let headSide = Vec3(x: -sin(headYaw), y: cos(headYaw), z: 0) * (24.0 * sideSign)
                particles.append(
                    CatParticle(
                        kind: .heart,
                        position: headSide + Vec3(x: 0, y: 0, z: 50.0),
                        progress: 0,
                        scale: 0.95,
                        alpha: 1.0,
                        rotation: sideSign * 0.14
                    )
                )
            }
        case .dizzy:
            let starCount = particles.filter { $0.kind == .star }.count
            if starCount < 5 {
                particles.removeAll { $0.kind == .star }
                for index in 0..<5 {
                    let angle = Double(index) * (.pi * 2.0 / 5.0)
                    particles.append(
                        CatParticle(
                            kind: .star,
                            position: Vec3(x: cos(angle) * 28.0, y: sin(angle) * 28.0, z: 56.0),
                            progress: 0,
                            scale: 0.92,
                            alpha: 1.0,
                            rotation: angle
                        )
                    )
                }
            }
        default:
            particleSpawnTimer = 0.5
        }
    }

    private mutating func updateParticles(deltaTime dt: TimeInterval) {
        var i = 0
        while i < particles.count {
            var p = particles[i]
            switch p.kind {
            case .sleepZ:
                p.progress += dt / 1.75
                p.position.x += dt * 8.0
                p.position.z += dt * 20.0
                p.scale += dt * 0.22
                p.alpha = sin(min(1.0, p.progress) * .pi)
            case .heart:
                p.progress += dt / 1.25
                p.position.x += sin(p.progress * .pi * 3.0) * dt * 12.0
                p.position.z += dt * 28.0
                p.scale = 0.85 + p.progress * 0.30
                p.alpha = 1.0 - max(0, (p.progress - 0.55) / 0.45)
            case .star:
                if behaviorState != .dizzy {
                    p.progress += dt / 0.25
                    p.alpha = max(0, 1.0 - p.progress)
                } else {
                    p.rotation += dt * 4.5
                    let headPos = pose.skeleton.head
                    p.position.x = headPos.x + cos(p.rotation) * 28.0
                    p.position.y = headPos.y + sin(p.rotation) * 28.0
                    p.position.z = headPos.z + 25.0 + sin(p.rotation * 2.0) * 2.5
                    p.alpha = 1.0
                }
            case .pawSpark:
                p.progress += dt / 0.34
                p.scale += dt * 1.4
                p.alpha = max(0.0, 1.0 - p.progress)
            }

            if p.progress >= 1.0 {
                particles.remove(at: i)
            } else {
                particles[i] = p
                i += 1
            }
        }
    }
}
