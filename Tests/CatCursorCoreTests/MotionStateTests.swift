import CoreGraphics
import Testing
@testable import CatCursorCore

@Suite("MotionStateTests")
struct MotionStateTests {
    @Test("Exponential smoothing is frame-rate independent and converges with follow offset")
    func exponentialSmoothingFrameRateIndependence() {
        let config = MotionConfiguration(
            followOffset: CGPoint(x: 28, y: -28),
            followRate: 16.0,
            idleDelay: 0.5
        )
        let startMouse = CGPoint(x: 100, y: 100)
        let targetMouse = CGPoint(x: 500, y: 340)

        var thirtyFps = MotionState(
            initialMouseLocation: startMouse,
            configuration: config,
            blinkIntervalGenerator: { _ in 4.0 }
        )
        var sixtyFps = MotionState(
            initialMouseLocation: startMouse,
            configuration: config,
            blinkIntervalGenerator: { _ in 4.0 }
        )

        // Advance 0.25 seconds at 30 Hz vs 60 Hz (with non-clamped dt <= maxDeltaTime)
        for _ in 0..<8 {
            thirtyFps.stepActive(mouseLocation: targetMouse, deltaTime: 1.0 / 30.0)
        }
        for _ in 0..<16 {
            sixtyFps.stepActive(mouseLocation: targetMouse, deltaTime: 1.0 / 60.0)
        }

        // Exact analytical solution for exponential decay is frame-rate independent
        #expect(abs(thirtyFps.pose.position.x - sixtyFps.pose.position.x) < 0.001)
        #expect(abs(thirtyFps.pose.position.y - sixtyFps.pose.position.y) < 0.001)

        // Continue until convergence
        for _ in 0..<60 {
            sixtyFps.stepActive(mouseLocation: targetMouse, deltaTime: 1.0 / 60.0)
        }

        let expectedCenter = MotionState.targetPosition(for: targetMouse, offset: config.followOffset)
        #expect(abs(sixtyFps.pose.position.x - expectedCenter.x) < 0.1)
        #expect(abs(sixtyFps.pose.position.y - expectedCenter.y) < 0.1)
    }

    @Test("Negative coordinates across secondary displays are preserved without clamping")
    func multiScreenNegativeCoordinates() {
        let start = CGPoint(x: -1440, y: -520)
        let destination = CGPoint(x: -960, y: -180)
        var state = MotionState(
            initialMouseLocation: start,
            blinkIntervalGenerator: { _ in 4.0 }
        )

        #expect(state.pose.position.x < 0)
        #expect(state.pose.position.y < 0)

        for _ in 0..<90 {
            state.stepActive(mouseLocation: destination, deltaTime: 1.0 / 60.0)
        }

        let expected = MotionState.targetPosition(for: destination, offset: state.configuration.followOffset)
        #expect(abs(state.pose.position.x - expected.x) < 0.1)
        #expect(abs(state.pose.position.y - expected.y) < 0.1)
        #expect(state.pose.position.x < 0)
        #expect(state.pose.position.y < 0)
    }

    @Test("Look vector and head tilt respond to horizontal motion direction and settle at rest")
    func lookDirectionAndHeadTilt() {
        var state = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            blinkIntervalGenerator: { _ in 5.0 }
        )

        // Move sharply right
        for _ in 0..<4 {
            state.stepActive(mouseLocation: CGPoint(x: 800, y: 400), deltaTime: 1.0 / 60.0)
        }
        #expect(state.pose.lookOffset.x > 0.2)
        #expect(state.pose.headTilt < 0)
        #expect(abs(state.pose.headTilt) <= state.configuration.maxHeadTiltRadians + 0.0001)

        // Move sharply left
        for _ in 0..<8 {
            state.stepActive(mouseLocation: CGPoint(x: 100, y: 400), deltaTime: 1.0 / 60.0)
        }
        #expect(state.pose.lookOffset.x < -0.2)
        #expect(state.pose.headTilt > 0)

        // Settle at rest
        for _ in 0..<120 {
            state.stepActive(mouseLocation: CGPoint(x: 100, y: 400), deltaTime: 1.0 / 60.0)
        }
        #expect(abs(state.pose.headTilt) < 0.005)
    }

    @Test("Blink state machine closes and reopens eyelids on schedule")
    func blinkCycleProgression() {
        let config = MotionConfiguration(
            blinkIntervalRange: 3.0...3.0,
            blinkCloseDuration: 0.06,
            blinkHoldDuration: 0.04,
            blinkOpenDuration: 0.10
        )
        var state = MotionState(
            initialMouseLocation: CGPoint(x: 200, y: 200),
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        // Advance 2.95s without blinking
        for _ in 0..<59 {
            state.stepActive(mouseLocation: CGPoint(x: 200, y: 200), deltaTime: 0.05)
        }
        #expect(!state.isBlinking)
        #expect(state.pose.eyeOpenness == 1.0)

        // Cross the 3.0s threshold
        state.stepActive(mouseLocation: CGPoint(x: 200, y: 200), deltaTime: 0.06)
        #expect(state.isBlinking)

        // Advance into hold phase (0.06 < elapsed < 0.10)
        state.stepActive(mouseLocation: CGPoint(x: 200, y: 200), deltaTime: 0.07)
        #expect(state.isBlinking)
        #expect(state.pose.eyeOpenness == 0.0)

        // Advance past open phase (total 0.20s)
        state.stepActive(mouseLocation: CGPoint(x: 200, y: 200), deltaTime: 0.08)
        state.stepActive(mouseLocation: CGPoint(x: 200, y: 200), deltaTime: 0.08)
        #expect(!state.isBlinking)
        #expect(state.pose.eyeOpenness == 1.0)
        #expect(state.timeUntilNextBlink > 2.5)
    }

    @Test("Power-saving idle mode activates after 0.5s stationary and wakes on mouse move or blink")
    func idleTransitionAndWakeReasons() {
        let mouse = CGPoint(x: 300, y: 300)
        let config = MotionConfiguration(
            idleDelay: 0.5,
            blinkIntervalRange: 3.0...3.0
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { _ in 3.0 }
        )

        // Stay stationary for 0.4s (< 0.5s): should still be active
        for _ in 0..<8 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.activityMode == .active)

        // Advance past 0.5s stationary threshold -> enters idle
        for _ in 0..<4 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.activityMode == .idle)

        // Idle poll with stationary mouse and time left before blink -> stays idle
        let stayIdle = state.pollIdle(mouseLocation: mouse, deltaTime: 0.5)
        #expect(!stayIdle.shouldWake)
        #expect(stayIdle.wakeReason == nil)
        #expect(state.activityMode == .idle)

        // Idle poll when mouse moves -> wakes immediately
        let wakeMove = state.pollIdle(mouseLocation: CGPoint(x: 310, y: 300), deltaTime: 0.08)
        #expect(wakeMove.shouldWake)
        #expect(wakeMove.wakeReason == .mouseMoved)
        #expect(state.activityMode == .active)

        // Re-enter idle, then advance idle timer past blink deadline -> wakes for blink
        for _ in 0..<60 {
            state.stepActive(mouseLocation: CGPoint(x: 310, y: 300), deltaTime: 0.05)
        }
        #expect(state.activityMode == .idle)

        let wakeBlink = state.pollIdle(
            mouseLocation: CGPoint(x: 310, y: 300),
            deltaTime: state.timeUntilNextBlink + 0.01
        )
        #expect(wakeBlink.shouldWake)
        #expect(wakeBlink.wakeReason == .blinkDue)
        #expect(state.activityMode == .active)
        #expect(state.isBlinking)
    }
}
