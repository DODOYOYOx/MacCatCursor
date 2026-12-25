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

/// Menu-bar selectable action previews covering the complete 12-category action matrix.
public enum ActionPreviewKind: String, CaseIterable, Identifiable, Sendable, Equatable {
    case walk
    case run
    case sit
    case waitThinking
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

    public var displayName: String {
        switch self {
        case .walk: return "漫步转圈"
        case .run: return "奔跑追逐"
        case .sit: return "坐下"
        case .waitThinking: return "等待思考"
        case .sleep: return "蜷缩休息"
        case .pawLeft: return "左爪高拍"
        case .pawRight: return "右爪高拍"
        case .pawBoth: return "双爪高举"
        case .roll: return "翻滚毛球"
        case .dragPounce: return "拖拽扑伸"
        case .purr: return "轻抚呼噜"
        case .dizzy: return "四脚朝天晕倒"
        case .meow: return "喵叫气泡"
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
    public var followRate: Double
    public var yawFollowRate: Double
    public var headYawFollowRate: Double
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
    public var dragPounceThreshold: Double
    public var dragPounceTimeout: TimeInterval

    public var scrollRollThreshold: Double
    public var scrollDecayRate: Double

    public var petProximityRadius: Double
    public var petReversalWindow: TimeInterval
    public var petRequiredReversals: Int
    public var petSpeedRange: ClosedRange<Double>
    public var petCooldown: TimeInterval

    public var dizzyReversalWindow: TimeInterval
    public var dizzyRequiredReversals: Int
    public var dizzyMinSpeed: Double
    public var dizzyCooldown: TimeInterval

    public init(
        followOffset: CGPoint = CGPoint(x: 42, y: -18),
        followRate: Double = 14.0,
        yawFollowRate: Double = 11.0,
        headYawFollowRate: Double = 16.0,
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
        lieDownTransitionDuration: TimeInterval = 0.55,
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
        dragPounceThreshold: Double = 10.0,
        dragPounceTimeout: TimeInterval = 0.35,
        scrollRollThreshold: Double = 42.0,
        scrollDecayRate: Double = 4.5,
        petProximityRadius: Double = 150.0,
        petReversalWindow: TimeInterval = 0.90,
        petRequiredReversals: Int = 3,
        petSpeedRange: ClosedRange<Double> = 55.0...760.0,
        petCooldown: TimeInterval = 1.8,
        dizzyReversalWindow: TimeInterval = 0.75,
        dizzyRequiredReversals: Int = 4,
        dizzyMinSpeed: Double = 850.0,
        dizzyCooldown: TimeInterval = 2.4
    ) {
        self.followOffset = followOffset
        self.followRate = followRate
        self.yawFollowRate = yawFollowRate
        self.headYawFollowRate = headYawFollowRate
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
        self.dragPounceThreshold = dragPounceThreshold
        self.dragPounceTimeout = dragPounceTimeout
        self.scrollRollThreshold = scrollRollThreshold
        self.scrollDecayRate = scrollDecayRate
        self.petProximityRadius = petProximityRadius
        self.petReversalWindow = petReversalWindow
        self.petRequiredReversals = petRequiredReversals
        self.petSpeedRange = petSpeedRange
        self.petCooldown = petCooldown
        self.dizzyReversalWindow = dizzyReversalWindow
        self.dizzyRequiredReversals = dizzyRequiredReversals
        self.dizzyMinSpeed = dizzyMinSpeed
        self.dizzyCooldown = dizzyCooldown
    }
}

/// Complete frame output combining screen-space cat position, 3D skeleton pose, and active particles.
public struct CatPose: Sendable, Equatable {
    public var position: CGPoint
    public var skeleton: CatSkeletonPose
    public var particles: [CatParticle]

    public init(position: CGPoint, skeleton: CatSkeletonPose, particles: [CatParticle] = []) {
        self.position = position
        self.skeleton = skeleton
        self.particles = particles
    }
}

/// Pure, testable Phase 2 state machine driving 3D cat locomotion, stationary evolution,
/// global click/scroll/gesture reactions, action preview, and 3-tier power saving.
public struct MotionState: Sendable {
    private enum QueuedAction: Sendable, Equatable {
        case pawLeft
        case pawRight
        case pawBoth
        case roll(direction: Double)
        case meow

        var behavior: CatBehaviorState {
            switch self {
            case .pawLeft: return .pawLeft
            case .pawRight: return .pawRight
            case .pawBoth: return .pawBoth
            case .roll: return .roll
            case .meow: return .meow
            }
        }
    }

    private struct ActiveAction: Sendable {
        var behavior: CatBehaviorState
        var elapsed: TimeInterval
        var duration: TimeInterval
        var rollDirection: Double
        var sparkEmitted: Bool
    }

    private struct ReversalSample: Sendable {
        var timestamp: TimeInterval
        var speed: Double
        var distanceToCat: Double
    }

    public let configuration: MotionConfiguration
    public private(set) var pose: CatPose
    public private(set) var behaviorState: CatBehaviorState
    public private(set) var refreshTier: RefreshTier
    public private(set) var lastMouseLocation: CGPoint
    public private(set) var stationaryDuration: TimeInterval
    public private(set) var timeUntilNextBlink: TimeInterval
    public private(set) var previewAction: ActionPreviewKind?

    // Exposed for deterministic testing
    public private(set) var smoothedSpeed: Double = 0
    public private(set) var scrollAccumulator: Double = 0
    public private(set) var isDragPounceActive: Bool = false
    public var queuedActionCount: Int { actionQueue.count }

    public var isBlinking: Bool { blinkElapsed != nil }
    public var isActionPlaying: Bool { activeAction != nil }

    private var position: CGPoint
    private var bodyYaw: Double
    private var headYaw: Double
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

    private var tailSimulation: TailSimulation
    private var actionQueue: [QueuedAction] = []
    private var activeAction: ActiveAction?

    private var blinkElapsed: TimeInterval?
    private let blinkIntervalGenerator: @Sendable (ClosedRange<TimeInterval>) -> TimeInterval

    private var elapsedTime: TimeInterval = 0
    private var scrollCooldown: TimeInterval = 0
    private var petCooldown: TimeInterval = 0
    private var dizzyCooldown: TimeInterval = 0

    // Drag-pounce tracking
    private var isDragTracking: Bool = false
    private var dragAccumulatedDistance: Double = 0
    private var dragIdleElapsed: TimeInterval = 0
    private var dragEventThisStep: Bool = false

    // Gesture oscillation tracking
    private var gestureLastDirection: CGPoint?
    private var gestureSegmentDisplacement: CGPoint = .zero
    private var gestureSegmentDuration: TimeInterval = 0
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
        self.lastMouseLocation = initialMouseLocation

        let initialPos = Self.targetPosition(for: initialMouseLocation, offset: configuration.followOffset)
        self.position = initialPos
        self.bodyYaw = -.pi * 0.42 // Friendly 3/4 front-right facing at launch
        self.headYaw = Self.angleToward(from: initialPos, to: initialMouseLocation, fallback: self.bodyYaw)
        self.behaviorState = .idle
        self.refreshTier = .active
        self.stationaryDuration = 0
        self.timeUntilNextBlink = blinkIntervalGenerator(configuration.blinkIntervalRange)
        self.tailSimulation = TailSimulation()

        let tailRoot = CatSkeletonBuilder.tailRootPoint(
            bodyYaw: self.bodyYaw,
            sitBlend: 0,
            lieBlend: 0,
            elevationLift: 0,
            breathPhase: 0
        )
        let basis = CatSkeletonBuilder.makeBasis(yaw: self.bodyYaw, pitch: 0, roll: 0)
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
                bodyYaw: self.bodyYaw,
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
        gestureLastDirection = nil
        gestureSegmentDisplacement = .zero
        gestureSegmentDuration = 0
        isDragTracking = false
        dragAccumulatedDistance = 0
        isDragPounceActive = false
        dragIdleElapsed = 0
        dragEventThisStep = false
        headYaw = Self.angleToward(from: position, to: safeMouse, fallback: bodyYaw)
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

    /// Starts or stops a menu-bar action preview.
    public mutating func setPreviewAction(_ preview: ActionPreviewKind?) {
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
            previewAnchorPosition = position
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
            case .purr:
                activeAction = ActiveAction(
                    behavior: .purr,
                    elapsed: 0,
                    duration: configuration.purrActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false
                )
            case .dizzy:
                activeAction = ActiveAction(
                    behavior: .dizzy,
                    elapsed: 0,
                    duration: configuration.dizzyActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false
                )
            case .sit, .waitThinking:
                sitBlend = 1.0
                lieBlend = 0.0
            case .sleep:
                sitBlend = 0.0
                lieBlend = 1.0
            case .walk, .run, .dragPounce:
                sitBlend = 0.0
                lieBlend = 0.0
            }
        } else {
            previewAnchorPosition = nil
            bodyRoll = 0
        }
    }

    /// Enqueues global input events (e.g. from `CGEventTap`).
    public mutating func enqueueInputEvents(_ events: [CatInputEvent]) {
        guard !events.isEmpty else { return }
        if previewAction != nil {
            return
        }

        var woke = false
        for event in events {
            switch event {
            case .leftClick:
                enqueueQueuedAction(.pawLeft)
                woke = true
            case .rightClick:
                enqueueQueuedAction(.pawRight)
                woke = true
            case .otherClick:
                enqueueQueuedAction(.pawBoth)
                woke = true
            case .meow:
                enqueueQueuedAction(.meow)
                woke = true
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

        if woke {
            wakeFromStationaryIfNeeded()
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
            wakeFromStationaryIfNeeded()
        }

        // Follow cursor smoothly
        let prevPosition = position
        let target = Self.targetPosition(for: safeMouse, offset: configuration.followOffset)
        let dx = target.x - position.x
        let dy = target.y - position.y
        let posAlpha = dt > 0 ? (1.0 - exp(-configuration.followRate * dt)) : 0.0
        let stepX = dx * posAlpha
        let stepY = dy * posAlpha
        position.x += stepX
        position.y += stepY

        let remainingDistance = hypot(target.x - position.x, target.y - position.y)
        let instSpeed = dt > 0 ? hypot(stepX, stepY) / dt : 0.0
        let speedAlpha = dt > 0 ? (1.0 - exp(-14.0 * dt)) : 1.0
        smoothedSpeed += (instSpeed - smoothedSpeed) * speedAlpha
        if instSpeed < 0.5 && remainingDistance <= configuration.positionConvergenceEpsilon {
            smoothedSpeed = 0
        }

        // Hysteresis locomotion switching: idle <-> walk <-> run
        updateLocomotionMode(remainingDistance: remainingDistance)

        // Update facing yaw (body & head)
        updateOrientation(
            mouseLocation: safeMouse,
            targetDelta: CGPoint(x: target.x - prevPosition.x, y: target.y - prevPosition.y),
            remainingDistance: remainingDistance,
            deltaTime: dt
        )

        // Advance active action or pop from click/roll queue
        advanceActiveAction(deltaTime: dt, mouseLocation: safeMouse)

        // Determine final behavior state & stationary progression
        let isConverged = remainingDistance <= configuration.positionConvergenceEpsilon
        if let currentAction = activeAction {
            behaviorState = currentAction.behavior
            stationaryDuration = 0
            lieDownElapsed = 0
        } else if isDragPounceActive {
            behaviorState = .dragPounce
            stationaryDuration = 0
            lieDownElapsed = 0
        } else if mouseMoved || !isConverged || locomotionMode != .idle {
            behaviorState = locomotionMode
            stationaryDuration = 0
            lieDownElapsed = 0
        } else {
            // Stationary & converged & no active action playing
            if !isBlinking {
                stationaryDuration += dt
            }
            if stationaryDuration >= configuration.lieDownDelay {
                lieDownElapsed += dt
                if lieDownElapsed >= configuration.lieDownTransitionDuration {
                    behaviorState = .sleep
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

        // Smooth posture blends
        updatePostureBlends(deltaTime: dt)

        // Advance gait, tail, breathing, blink, particles
        advanceCyclesAndParticles(
            deltaTime: dt,
            worldDelta: CGPoint(x: position.x - prevPosition.x, y: position.y - prevPosition.y),
            mouseLocation: safeMouse
        )

        // Three-tier dynamic refresh mode:
        // Never sleep or drop to resting while an action, dragPounce, or blink is playing!
        if activeAction != nil || isDragPounceActive || isBlinking || mouseMoved || !isConverged || locomotionMode != .idle {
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
        if !events.isEmpty {
            enqueueInputEvents(events)
            wakeFromStationaryIfNeeded()
            refreshTier = .active
            return SleepPollResult(shouldWake: true, wakeReason: .inputEvent)
        }

        let safeMouse = CGPoint(
            x: mouseLocation.x.isFinite ? mouseLocation.x : lastMouseLocation.x,
            y: mouseLocation.y.isFinite ? mouseLocation.y : lastMouseLocation.y
        )
        let mouseDelta = hypot(safeMouse.x - lastMouseLocation.x, safeMouse.y - lastMouseLocation.y)
        if mouseDelta > configuration.movementDetectionEpsilon {
            lastMouseLocation = safeMouse
            wakeFromStationaryIfNeeded()
            refreshTier = .active
            return SleepPollResult(shouldWake: true, wakeReason: .mouseMoved)
        }

        // Gently advance sleeping breathing & sleep Z particles without leaving sleep
        elapsedTime += dt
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

        switch preview {
        case .walk:
            let radius = 48.0
            let omega = 1.45
            let angle = previewElapsed * omega
            let nextPos = CGPoint(x: anchor.x + cos(angle) * radius, y: anchor.y + sin(angle) * radius)
            let tangentYaw = AngleMath.normalizeAngle(angle + .pi * 0.5)
            position = nextPos
            bodyYaw = AngleMath.lerpAngle(from: bodyYaw, to: tangentYaw, t: min(1.0, dt * 10.0))
            headYaw = AngleMath.lerpAngle(from: headYaw, to: AngleMath.normalizeAngle(tangentYaw + 0.15), t: min(1.0, dt * 12.0))
            behaviorState = .walk
            smoothedSpeed = 120.0

        case .run:
            let radius = 58.0
            let omega = 3.1
            let angle = previewElapsed * omega
            let nextPos = CGPoint(x: anchor.x + cos(angle) * radius, y: anchor.y + sin(angle) * radius)
            let tangentYaw = AngleMath.normalizeAngle(angle + .pi * 0.5)
            position = nextPos
            bodyYaw = AngleMath.lerpAngle(from: bodyYaw, to: tangentYaw, t: min(1.0, dt * 12.0))
            headYaw = AngleMath.lerpAngle(from: headYaw, to: tangentYaw, t: min(1.0, dt * 14.0))
            behaviorState = .run
            smoothedSpeed = 480.0

        case .sit:
            position = anchor
            behaviorState = .sit
            smoothedSpeed = 0

        case .waitThinking:
            position = anchor
            behaviorState = .waitThinking
            smoothedSpeed = 0

        case .sleep:
            position = anchor
            behaviorState = .sleep
            smoothedSpeed = 0

        case .dragPounce:
            let radius = 42.0
            let omega = 1.65
            let angle = previewElapsed * omega
            let nextPos = CGPoint(x: anchor.x + cos(angle) * radius, y: anchor.y + sin(angle) * radius * 0.55)
            let dx = -sin(angle) * radius * omega
            let dy = cos(angle) * radius * 0.55 * omega
            let moveYaw = atan2(dy, dx)
            position = nextPos
            bodyYaw = AngleMath.lerpAngle(from: bodyYaw, to: moveYaw, t: min(1.0, dt * 10.0))
            headYaw = AngleMath.lerpAngle(from: headYaw, to: moveYaw, t: min(1.0, dt * 12.0))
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
                    sparkEmitted: false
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
                    sparkEmitted: false
                )
            }

        case .pawLeft, .pawRight, .pawBoth, .roll, .meow:
            position = anchor
            smoothedSpeed = 0
            if activeAction == nil {
                previewLoopCooldown -= dt
                if previewLoopCooldown <= 0 {
                    previewLoopCooldown = 0.55
                    switch preview {
                    case .pawLeft: startAction(.pawLeft)
                    case .pawRight: startAction(.pawRight)
                    case .pawBoth: startAction(.pawBoth)
                    case .roll: startAction(.roll(direction: 1.0))
                    case .meow: startAction(.meow)
                    default: break
                    }
                } else {
                    behaviorState = .idle
                }
            }
        }

        if let action = activeAction {
            behaviorState = action.behavior
        }
        advanceActiveAction(deltaTime: dt, mouseLocation: mouseLocation)
        updatePostureBlends(deltaTime: dt)
        advanceCyclesAndParticles(
            deltaTime: dt,
            worldDelta: CGPoint(x: position.x - prevPosition.x, y: position.y - prevPosition.y),
            mouseLocation: mouseLocation
        )
        refreshTier = .active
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

    private mutating func wakeFromStationaryIfNeeded() {
        stationaryDuration = 0
        lieDownElapsed = 0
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
        }

        activeAction = ActiveAction(
            behavior: queued.behavior,
            elapsed: 0,
            duration: duration,
            rollDirection: rollDir,
            sparkEmitted: false
        )
        sitBlend = 0
        lieBlend = 0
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
            // Flip 180 deg belly-up and wobble helplessly
            if previewAction == .dizzy {
                bodyRoll = .pi + sin(previewElapsed * 7.5) * 0.09
            } else {
                let flipIn = AngleMath.smoothstep(min(1.0, progress / 0.12))
                let flipOut = AngleMath.smoothstep(min(1.0, (1.0 - progress) / 0.12))
                let bellyHold = min(flipIn, flipOut)
                bodyRoll = bellyHold * .pi + sin(progress * .pi * 12.0) * 0.09 * bellyHold
            }
        case .pawLeft, .pawRight, .pawBoth:
            bodyRoll = 0
            if !action.sparkEmitted && progress >= 0.42 {
                action.sparkEmitted = true
                emitPawSpark(behavior: action.behavior, mouseLocation: mouseLocation)
            }
        default:
            bodyRoll = 0
        }

        if action.elapsed >= action.duration {
            activeAction = nil
            if previewAction != .dizzy {
                bodyRoll = 0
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

    private mutating func updateOrientation(
        mouseLocation: CGPoint,
        targetDelta: CGPoint,
        remainingDistance: Double,
        deltaTime dt: Double
    ) {
        let moveDist = hypot(targetDelta.x, targetDelta.y)
        let bodyAlpha = dt > 0 ? (1.0 - exp(-configuration.yawFollowRate * dt)) : 1.0
        let headAlpha = dt > 0 ? (1.0 - exp(-configuration.headYawFollowRate * dt)) : 1.0

        if moveDist > 1.2 && (locomotionMode == .walk || locomotionMode == .run) {
            let moveYaw = atan2(targetDelta.y, targetDelta.x)
            // Head leads the turn faster than the body
            headYaw = AngleMath.lerpAngle(from: headYaw, to: moveYaw, t: headAlpha)
            bodyYaw = AngleMath.lerpAngle(from: bodyYaw, to: moveYaw, t: bodyAlpha)
            headPitch = AngleMath.lerp(headPitch, 0.05, t: headAlpha)
        } else {
            // At rest or pawing, head gently tracks cursor direction relative to body
            let desiredHeadYaw = Self.angleToward(from: position, to: mouseLocation, fallback: bodyYaw)
            let diff = AngleMath.shortestAngleDelta(from: bodyYaw, to: desiredHeadYaw)
            if abs(diff) > 1.15 && activeAction == nil && behaviorState != .sleep {
                let partialBody = AngleMath.normalizeAngle(bodyYaw + diff * 0.35)
                bodyYaw = AngleMath.lerpAngle(from: bodyYaw, to: partialBody, t: bodyAlpha * 0.5)
            }
            let clampedNeckYaw = AngleMath.normalizeAngle(
                bodyYaw + AngleMath.clamp(AngleMath.shortestAngleDelta(from: bodyYaw, to: desiredHeadYaw), min: -1.15, max: 1.15)
            )
            headYaw = AngleMath.lerpAngle(from: headYaw, to: clampedNeckYaw, t: headAlpha)

            let cursorDist = hypot(mouseLocation.x - position.x, mouseLocation.y - position.y)
            let targetPitch = cursorDist > 1.0 ? AngleMath.clamp((mouseLocation.y - position.y) / 180.0, min: -0.18, max: 0.22) : 0.0
            headPitch = AngleMath.lerp(headPitch, targetPitch, t: headAlpha)
        }
        _ = remainingDistance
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

        // Update tail physics
        let tailRoot = CatSkeletonBuilder.tailRootPoint(
            bodyYaw: bodyYaw,
            sitBlend: sitBlend,
            lieBlend: lieBlend,
            elevationLift: 0,
            breathPhase: breathPhase
        )
        let basis = CatSkeletonBuilder.makeBasis(yaw: bodyYaw, pitch: sitBlend * 0.56 - lieBlend * 0.06, roll: bodyRoll)
        tailSimulation.step(
            root: tailRoot,
            bodyForward: basis.forward,
            bodyLeft: basis.left,
            bodyUp: basis.up,
            worldDelta: worldDelta,
            tailPhase: tailPhase,
            behavior: behaviorState,
            deltaTime: dt
        )

        // Spawn & advance particles
        emitPeriodicParticles(deltaTime: dt)
        updateParticles(deltaTime: dt)

        rebuildPose(mouseLocation: mouseLocation, deltaTime: dt)
    }

    private mutating func rebuildPose(mouseLocation: CGPoint, deltaTime dt: TimeInterval) {
        let speedNorm = AngleMath.clamp(smoothedSpeed / 650.0, min: 0.0, max: 1.0)
        let actionProgress: Double
        if let action = activeAction, action.duration > 0 {
            actionProgress = AngleMath.clamp(action.elapsed / action.duration, min: 0.0, max: 1.0)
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

        let toMouse = CGPoint(x: mouseLocation.x - position.x, y: mouseLocation.y - position.y)
        let toMouseLen = hypot(toMouse.x, toMouse.y)
        let pawDir: Vec3
        if toMouseLen > 0.01 {
            pawDir = Vec3(x: toMouse.x / toMouseLen, y: toMouse.y / toMouseLen, z: 0.12).normalized()
        } else {
            pawDir = Vec3(x: cos(bodyYaw), y: sin(bodyYaw), z: 0.12).normalized()
        }

        let skeleton = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: behaviorState,
                expression: expression,
                bodyYaw: bodyYaw,
                headYaw: headYaw,
                headPitch: headPitch,
                headRoll: headRoll,
                bodyRoll: bodyRoll,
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

        pose = CatPose(position: position, skeleton: skeleton, particles: particles)
        _ = dt
    }

    private mutating func advanceBlink(deltaTime dt: TimeInterval) {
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

    private mutating func processBackAndForthGesture(
        mouseDelta: CGPoint,
        mouseLocation: CGPoint,
        deltaTime dt: TimeInterval
    ) {
        let stepDist = hypot(mouseDelta.x, mouseDelta.y)
        let maxWindow = max(configuration.petReversalWindow, configuration.dizzyReversalWindow)

        reversalSamples.removeAll { elapsedTime - $0.timestamp > maxWindow }

        guard stepDist > configuration.movementDetectionEpsilon else {
            gestureSegmentDuration += dt
            if gestureSegmentDuration > 0.25 {
                gestureSegmentDisplacement = .zero
                gestureSegmentDuration = 0
                gestureLastDirection = nil
            }
            return
        }

        let stepDir = CGPoint(x: mouseDelta.x / stepDist, y: mouseDelta.y / stepDist)
        let prevSegDist = hypot(gestureSegmentDisplacement.x, gestureSegmentDisplacement.y)

        if let prevDir = gestureLastDirection {
            let dot = prevDir.x * stepDir.x + prevDir.y * stepDir.y
            if dot < -0.35 && prevSegDist >= 6.0 {
                let speed = gestureSegmentDuration > 0.001 ? (prevSegDist / gestureSegmentDuration) : 0.0
                let distToCat = hypot(mouseLocation.x - position.x, mouseLocation.y - position.y)
                reversalSamples.append(
                    ReversalSample(timestamp: elapsedTime, speed: speed, distanceToCat: distToCat)
                )
                gestureLastDirection = stepDir
                gestureSegmentDisplacement = mouseDelta
                gestureSegmentDuration = dt

                evaluateGestureTriggers()
                return
            }
        }

        gestureSegmentDisplacement.x += mouseDelta.x
        gestureSegmentDisplacement.y += mouseDelta.y
        gestureSegmentDuration += dt

        let segDist = hypot(gestureSegmentDisplacement.x, gestureSegmentDisplacement.y)
        if gestureLastDirection == nil && segDist >= 6.0 {
            gestureLastDirection = CGPoint(
                x: gestureSegmentDisplacement.x / segDist,
                y: gestureSegmentDisplacement.y / segDist
            )
        }
    }

    private mutating func evaluateGestureTriggers() {
        let recentDizzy = reversalSamples.filter {
            elapsedTime - $0.timestamp <= configuration.dizzyReversalWindow
        }
        if recentDizzy.count >= configuration.dizzyRequiredReversals && dizzyCooldown <= 0 {
            let peakSpeed = recentDizzy.map(\.speed).max() ?? 0
            let avgSpeed = recentDizzy.map(\.speed).reduce(0, +) / Double(recentDizzy.count)
            if peakSpeed >= configuration.dizzyMinSpeed || avgSpeed >= configuration.dizzyMinSpeed * 0.85 {
                dizzyCooldown = configuration.dizzyCooldown
                petCooldown = configuration.petCooldown
                reversalSamples.removeAll(keepingCapacity: true)
                actionQueue.removeAll(keepingCapacity: true)
                activeAction = ActiveAction(
                    behavior: .dizzy,
                    elapsed: 0,
                    duration: configuration.dizzyActionDuration,
                    rollDirection: 1,
                    sparkEmitted: false
                )
                wakeFromStationaryIfNeeded()
                return
            }
        }

        let recentPet = reversalSamples.filter {
            elapsedTime - $0.timestamp <= configuration.petReversalWindow
        }
        if recentPet.count >= configuration.petRequiredReversals && petCooldown <= 0 && activeAction == nil {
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
                    sparkEmitted: false
                )
                wakeFromStationaryIfNeeded()
            }
        }
    }

    private mutating func emitPawSpark(behavior: CatBehaviorState, mouseLocation: CGPoint) {
        let toMouse = CGPoint(x: mouseLocation.x - position.x, y: mouseLocation.y - position.y)
        let len = hypot(toMouse.x, toMouse.y)
        let dir = len > 0.01 ? Vec3(x: toMouse.x / len, y: toMouse.y / len, z: 0) : Vec3(x: cos(bodyYaw), y: sin(bodyYaw), z: 0)
        let basePos = dir * 18.0 + Vec3(x: 0, y: 0, z: 21.0)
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
                        position: Vec3(x: 10.5 * cos(headYaw), y: 10.5 * sin(headYaw), z: 22.0),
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
                let headSide = Vec3(x: -sin(headYaw), y: cos(headYaw), z: 0) * (12.0 * sideSign)
                particles.append(
                    CatParticle(
                        kind: .heart,
                        position: headSide + Vec3(x: 0, y: 0, z: 30.0),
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
                            position: Vec3(x: cos(angle) * 15.5, y: sin(angle) * 15.5, z: 32.0),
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
                p.position.x += dt * 4.8
                p.position.z += dt * 12.5
                p.scale += dt * 0.22
                p.alpha = sin(min(1.0, p.progress) * .pi)
            case .heart:
                p.progress += dt / 1.25
                p.position.x += sin(p.progress * .pi * 3.0) * dt * 7.5
                p.position.z += dt * 18.0
                p.scale = 0.85 + p.progress * 0.30
                p.alpha = 1.0 - max(0, (p.progress - 0.55) / 0.45)
            case .star:
                if behaviorState != .dizzy {
                    p.progress += dt / 0.25
                    p.alpha = max(0, 1.0 - p.progress)
                } else {
                    p.rotation += dt * 4.5
                    let headPos = pose.skeleton.head
                    p.position.x = headPos.x + cos(p.rotation) * 15.5
                    p.position.y = headPos.y + sin(p.rotation) * 15.5
                    p.position.z = headPos.z + 15.0 + sin(p.rotation * 2.0) * 1.6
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

    private static func angleToward(from: CGPoint, to: CGPoint, fallback: Double) -> Double {
        let dx = to.x - from.x
        let dy = to.y - from.y
        if hypot(dx, dy) < 1e-4 {
            return fallback
        }
        return atan2(dy, dx)
    }
}
