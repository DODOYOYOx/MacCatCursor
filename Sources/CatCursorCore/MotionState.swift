import CoreGraphics
import Foundation

/// Configuration parameters controlling smooth cursor following, head motion,
/// blinking cadence, and power-saving standby behavior.
public struct MotionConfiguration: Sendable, Equatable {
    /// Offset from the cursor tip (in global Cocoa screen coordinates) so the cat
    /// never obscures the pointer hotspot.
    public var followOffset: CGPoint
    /// Exponential smoothing rate (1/s) for position tracking.
    public var followRate: Double
    /// Exponential smoothing rate (1/s) for gaze direction and head tilt.
    public var lookFollowRate: Double
    /// Maximum head tilt angle in radians.
    public var maxHeadTiltRadians: Double
    /// Horizontal velocity multiplier used to derive subtle head tilt.
    public var tiltVelocityScale: Double
    /// Upper clamp for a single active frame delta time (seconds).
    public var maxDeltaTime: Double
    /// Distance (pt) below which the cat position is considered converged.
    public var positionConvergenceEpsilon: Double
    /// Vector magnitude below which gaze offset is considered converged.
    public var lookConvergenceEpsilon: Double
    /// Minimum cursor movement (pt) considered active user motion.
    public var movementDetectionEpsilon: Double
    /// Stationary + converged duration (seconds) required before entering idle standby.
    public var idleDelay: TimeInterval
    /// Random interval range (seconds) between natural blinks.
    public var blinkIntervalRange: ClosedRange<TimeInterval>
    /// Duration (seconds) of eyelid closure.
    public var blinkCloseDuration: TimeInterval
    /// Duration (seconds) eyelids remain closed.
    public var blinkHoldDuration: TimeInterval
    /// Duration (seconds) of eyelid reopening.
    public var blinkOpenDuration: TimeInterval
    /// Subtle gaze weight toward the cursor tip when settled at rest.
    public var idleGazeWeight: Double

    public init(
        followOffset: CGPoint = CGPoint(x: 28, y: -28),
        followRate: Double = 16.0,
        lookFollowRate: Double = 14.0,
        maxHeadTiltRadians: Double = 0.15,
        tiltVelocityScale: Double = 0.0018,
        maxDeltaTime: Double = 0.1,
        positionConvergenceEpsilon: Double = 0.15,
        lookConvergenceEpsilon: Double = 0.015,
        movementDetectionEpsilon: Double = 0.25,
        idleDelay: TimeInterval = 0.5,
        blinkIntervalRange: ClosedRange<TimeInterval> = 2.8...5.2,
        blinkCloseDuration: TimeInterval = 0.065,
        blinkHoldDuration: TimeInterval = 0.030,
        blinkOpenDuration: TimeInterval = 0.095,
        idleGazeWeight: Double = 0.38
    ) {
        self.followOffset = followOffset
        self.followRate = followRate
        self.lookFollowRate = lookFollowRate
        self.maxHeadTiltRadians = maxHeadTiltRadians
        self.tiltVelocityScale = tiltVelocityScale
        self.maxDeltaTime = maxDeltaTime
        self.positionConvergenceEpsilon = positionConvergenceEpsilon
        self.lookConvergenceEpsilon = lookConvergenceEpsilon
        self.movementDetectionEpsilon = movementDetectionEpsilon
        self.idleDelay = idleDelay
        self.blinkIntervalRange = blinkIntervalRange
        self.blinkCloseDuration = blinkCloseDuration
        self.blinkHoldDuration = blinkHoldDuration
        self.blinkOpenDuration = blinkOpenDuration
        self.idleGazeWeight = idleGazeWeight
    }

    public var totalBlinkDuration: TimeInterval {
        blinkCloseDuration + blinkHoldDuration + blinkOpenDuration
    }
}

/// Activity state for power-saving scheduling.
public enum MotionActivityMode: String, Sendable, Equatable {
    /// High-frequency `CADisplayLink` active rendering.
    case active
    /// Low-frequency timer polling `NSEvent.mouseLocation` and blink countdown without redraws.
    case idle
}

/// Reason why the state machine transitioned out of idle standby.
public enum WakeReason: String, Sendable, Equatable {
    case mouseMoved
    case blinkDue
}

/// Result of a low-frequency idle poll tick.
public struct IdlePollResult: Sendable, Equatable {
    public let shouldWake: Bool
    public let wakeReason: WakeReason?

    public init(shouldWake: Bool, wakeReason: WakeReason?) {
        self.shouldWake = shouldWake
        self.wakeReason = wakeReason
    }
}

/// Snapshot of the cat's rendered pose for a given frame.
public struct CatPose: Sendable, Equatable {
    /// Smoothed cat center in global Cocoa screen coordinates (can be negative on secondary screens).
    public var position: CGPoint
    /// Normalized gaze/head bias vector with components in `[-1, 1]`.
    public var lookOffset: CGPoint
    /// Head roll angle in radians.
    public var headTilt: Double
    /// Eyelid openness in `[0, 1]` where `1` is wide open and `0` is closed.
    public var eyeOpenness: Double
    /// Continuous phase in radians used for gentle tail sway.
    public var tailPhase: Double
    /// Normalized speed energy in `[0, 1]`.
    public var movementSpeed: Double

    public init(
        position: CGPoint,
        lookOffset: CGPoint = .zero,
        headTilt: Double = 0,
        eyeOpenness: Double = 1,
        tailPhase: Double = 0,
        movementSpeed: Double = 0
    ) {
        self.position = position
        self.lookOffset = lookOffset
        self.headTilt = headTilt
        self.eyeOpenness = eyeOpenness
        self.tailPhase = tailPhase
        self.movementSpeed = movementSpeed
    }
}

/// Pure, testable state machine for cursor following, gaze/head tilt,
/// natural blinking, and automatic idle power-saving.
public struct MotionState: Sendable {
    public let configuration: MotionConfiguration
    public private(set) var pose: CatPose
    public private(set) var activityMode: MotionActivityMode
    public private(set) var lastMouseLocation: CGPoint
    public private(set) var timeUntilNextBlink: TimeInterval
    public private(set) var idleAccumulator: TimeInterval

    private var blinkElapsed: TimeInterval?
    private let blinkIntervalGenerator: @Sendable (ClosedRange<TimeInterval>) -> TimeInterval

    public var isBlinking: Bool {
        blinkElapsed != nil
    }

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
        let initialTarget = Self.targetPosition(for: initialMouseLocation, offset: configuration.followOffset)
        let initialLook = Self.restingLookOffset(
            for: initialMouseLocation,
            position: initialTarget,
            idleGazeWeight: configuration.idleGazeWeight
        )
        self.pose = CatPose(position: initialTarget, lookOffset: initialLook)
        self.activityMode = .active
        self.timeUntilNextBlink = blinkIntervalGenerator(configuration.blinkIntervalRange)
        self.idleAccumulator = 0
        self.blinkElapsed = nil
    }

    /// Computes the follow target for a cursor position without clamping coordinates to `>= 0`.
    public static func targetPosition(for mouseLocation: CGPoint, offset: CGPoint) -> CGPoint {
        CGPoint(x: mouseLocation.x + offset.x, y: mouseLocation.y + offset.y)
    }

    /// Immediately aligns the cat with the supplied cursor position and wakes to active mode.
    public mutating func snap(to mouseLocation: CGPoint) {
        lastMouseLocation = mouseLocation
        let target = Self.targetPosition(for: mouseLocation, offset: configuration.followOffset)
        pose.position = target
        pose.lookOffset = restingLookOffset(for: mouseLocation, position: target)
        pose.headTilt = 0
        pose.movementSpeed = 0
        idleAccumulator = 0
        activityMode = .active
    }

    /// Forces an immediate blink transition (primarily useful for deterministic testing or wake events).
    public mutating func triggerBlink() {
        blinkElapsed = 0
        pose.eyeOpenness = 1.0
        idleAccumulator = 0
        activityMode = .active
    }

    /// Advances active animation by `deltaTime` seconds using the current global cursor position.
    @discardableResult
    public mutating func stepActive(mouseLocation: CGPoint, deltaTime: TimeInterval) -> CatPose {
        let dt = min(max(deltaTime, 0), configuration.maxDeltaTime)

        let mouseDelta = hypot(
            mouseLocation.x - lastMouseLocation.x,
            mouseLocation.y - lastMouseLocation.y
        )
        let mouseMoved = mouseDelta > configuration.movementDetectionEpsilon
        lastMouseLocation = mouseLocation

        let target = Self.targetPosition(for: mouseLocation, offset: configuration.followOffset)
        let dx = target.x - pose.position.x
        let dy = target.y - pose.position.y

        let posAlpha = dt > 0 ? (1.0 - exp(-configuration.followRate * dt)) : 0.0
        let stepX = dx * posAlpha
        let stepY = dy * posAlpha
        pose.position.x += stepX
        pose.position.y += stepY

        let remainingDistance = hypot(target.x - pose.position.x, target.y - pose.position.y)
        let speedX = dt > 0 ? stepX / dt : 0.0
        let speedY = dt > 0 ? stepY / dt : 0.0
        let speed = hypot(speedX, speedY)
        pose.movementSpeed = min(1.0, speed / 900.0)

        let desiredLook = desiredLookOffset(
            mouseLocation: mouseLocation,
            position: pose.position,
            remainingDelta: CGPoint(x: target.x - pose.position.x, y: target.y - pose.position.y),
            speed: speed
        )
        let desiredTilt = clamp(
            -speedX * configuration.tiltVelocityScale,
            min: -configuration.maxHeadTiltRadians,
            max: configuration.maxHeadTiltRadians
        )

        let lookAlpha = dt > 0 ? (1.0 - exp(-configuration.lookFollowRate * dt)) : 0.0
        pose.lookOffset.x += (desiredLook.x - pose.lookOffset.x) * lookAlpha
        pose.lookOffset.y += (desiredLook.y - pose.lookOffset.y) * lookAlpha
        pose.headTilt += (desiredTilt - pose.headTilt) * lookAlpha

        pose.tailPhase += dt * (1.8 + pose.movementSpeed * 4.5)
        if pose.tailPhase > .pi * 200 {
            pose.tailPhase.formTruncatingRemainder(dividingBy: .pi * 2)
        }

        advanceBlink(deltaTime: dt)

        let positionConverged = remainingDistance <= configuration.positionConvergenceEpsilon
        let lookDistance = hypot(desiredLook.x - pose.lookOffset.x, desiredLook.y - pose.lookOffset.y)
        let lookConverged = lookDistance <= configuration.lookConvergenceEpsilon
            && abs(desiredTilt - pose.headTilt) <= 0.005

        if !mouseMoved && positionConverged && lookConverged && !isBlinking {
            idleAccumulator += dt
            if idleAccumulator >= configuration.idleDelay {
                pose.position = target
                pose.lookOffset = desiredLook
                pose.headTilt = desiredTilt
                pose.movementSpeed = 0
                activityMode = .idle
            } else {
                activityMode = .active
            }
        } else {
            idleAccumulator = 0
            activityMode = .active
        }

        return pose
    }

    /// Evaluates cursor movement and blink countdown while in power-saving idle mode.
    /// Does not trigger redraws unless `shouldWake` is `true`.
    public mutating func pollIdle(mouseLocation: CGPoint, deltaTime: TimeInterval) -> IdlePollResult {
        let dt = max(deltaTime, 0)
        let mouseDelta = hypot(
            mouseLocation.x - lastMouseLocation.x,
            mouseLocation.y - lastMouseLocation.y
        )
        if mouseDelta > configuration.movementDetectionEpsilon {
            lastMouseLocation = mouseLocation
            idleAccumulator = 0
            activityMode = .active
            return IdlePollResult(shouldWake: true, wakeReason: .mouseMoved)
        }

        timeUntilNextBlink -= dt
        if timeUntilNextBlink <= 0 {
            blinkElapsed = 0
            pose.eyeOpenness = 1.0
            idleAccumulator = 0
            activityMode = .active
            return IdlePollResult(shouldWake: true, wakeReason: .blinkDue)
        }

        activityMode = .idle
        return IdlePollResult(shouldWake: false, wakeReason: nil)
    }

    // MARK: - Private Helpers

    private mutating func advanceBlink(deltaTime dt: TimeInterval) {
        if let elapsed = blinkElapsed {
            let nextElapsed = elapsed + dt
            let closeDur = configuration.blinkCloseDuration
            let holdDur = configuration.blinkHoldDuration
            let openDur = configuration.blinkOpenDuration
            let total = closeDur + holdDur + openDur

            if nextElapsed >= total {
                blinkElapsed = nil
                pose.eyeOpenness = 1.0
                timeUntilNextBlink = blinkIntervalGenerator(configuration.blinkIntervalRange)
            } else {
                blinkElapsed = nextElapsed
                if nextElapsed < closeDur {
                    let t = closeDur > 0 ? nextElapsed / closeDur : 1.0
                    pose.eyeOpenness = 1.0 - smoothstep(t)
                } else if nextElapsed < closeDur + holdDur {
                    pose.eyeOpenness = 0.0
                } else {
                    let t = openDur > 0 ? (nextElapsed - closeDur - holdDur) / openDur : 1.0
                    pose.eyeOpenness = smoothstep(t)
                }
            }
        } else {
            pose.eyeOpenness = 1.0
            timeUntilNextBlink -= dt
            if timeUntilNextBlink <= 0 {
                blinkElapsed = 0
                // Evaluate immediately so zero-overhang transitions stay continuous
                advanceBlink(deltaTime: 0)
            }
        }
    }

    private func desiredLookOffset(
        mouseLocation: CGPoint,
        position: CGPoint,
        remainingDelta: CGPoint,
        speed: Double
    ) -> CGPoint {
        let resting = restingLookOffset(for: mouseLocation, position: position)
        let dist = hypot(remainingDelta.x, remainingDelta.y)
        guard dist > 0.5 || speed > 18.0 else {
            return resting
        }

        let inv = dist > 0.0001 ? (1.0 / dist) : 0.0
        let motionScale = min(1.0, max(dist / 32.0, speed / 450.0))
        let motionLook = CGPoint(
            x: remainingDelta.x * inv * motionScale,
            y: remainingDelta.y * inv * motionScale
        )
        let blend = min(1.0, motionScale)
        let x = clamp(resting.x * (1.0 - blend) + motionLook.x * blend, min: -1.0, max: 1.0)
        let y = clamp(resting.y * (1.0 - blend) + motionLook.y * blend, min: -1.0, max: 1.0)
        return CGPoint(x: x, y: y)
    }

    private func restingLookOffset(for mouseLocation: CGPoint, position: CGPoint) -> CGPoint {
        Self.restingLookOffset(
            for: mouseLocation,
            position: position,
            idleGazeWeight: configuration.idleGazeWeight
        )
    }

    private static func restingLookOffset(
        for mouseLocation: CGPoint,
        position: CGPoint,
        idleGazeWeight: Double
    ) -> CGPoint {
        let dx = mouseLocation.x - position.x
        let dy = mouseLocation.y - position.y
        let dist = hypot(dx, dy)
        guard dist > 0.001 else { return .zero }
        return CGPoint(
            x: max(-1.0, min(1.0, (dx / dist) * idleGazeWeight)),
            y: max(-1.0, min(1.0, (dy / dist) * idleGazeWeight))
        )
    }

    private func smoothstep(_ t: Double) -> Double {
        let x = clamp(t, min: 0.0, max: 1.0)
        return x * x * (3.0 - 2.0 * x)
    }

    private func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.max(lower, Swift.min(upper, value))
    }
}
