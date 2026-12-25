import CoreGraphics
import Foundation
import Testing
@testable import CatCursorCore

@Suite("MotionState & 3D Core Tests")
struct MotionStateTests {
    // MARK: - Locomotion, Multi-Screen & Hysteresis

    @Test("Exponential smoothing is frame-rate independent and converges with follow offset")
    func exponentialSmoothingFrameRateIndependence() {
        let config = MotionConfiguration(
            followOffset: CGPoint(x: 34, y: -32),
            followRate: 14.0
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

        for _ in 0..<8 {
            thirtyFps.stepActive(mouseLocation: targetMouse, deltaTime: 1.0 / 30.0)
        }
        for _ in 0..<16 {
            sixtyFps.stepActive(mouseLocation: targetMouse, deltaTime: 1.0 / 60.0)
        }

        #expect(abs(thirtyFps.pose.position.x - sixtyFps.pose.position.x) < 0.01)
        #expect(abs(thirtyFps.pose.position.y - sixtyFps.pose.position.y) < 0.01)

        for _ in 0..<90 {
            sixtyFps.stepActive(mouseLocation: targetMouse, deltaTime: 1.0 / 60.0)
        }

        let expectedCenter = MotionState.targetPosition(for: targetMouse, offset: config.followOffset)
        #expect(abs(sixtyFps.pose.position.x - expectedCenter.x) < 0.25)
        #expect(abs(sixtyFps.pose.position.y - expectedCenter.y) < 0.25)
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

        for _ in 0..<100 {
            state.stepActive(mouseLocation: destination, deltaTime: 1.0 / 60.0)
        }

        let expected = MotionState.targetPosition(for: destination, offset: state.configuration.followOffset)
        #expect(abs(state.pose.position.x - expected.x) < 0.25)
        #expect(abs(state.pose.position.y - expected.y) < 0.25)
        #expect(state.pose.position.x < 0)
        #expect(state.pose.position.y < 0)
    }

    @Test("Hysteresis prevents chatter at walk/run and idle/walk boundaries")
    func locomotionHysteresisAntiChatter() {
        let config = MotionConfiguration(
            followRate: 14.0,
            walkEnterSpeed: 30.0,
            walkExitSpeed: 10.0,
            runEnterSpeed: 340.0,
            runExitSpeed: 210.0
        )
        var mouse = CGPoint(x: 300, y: 300)
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { _ in 5.0 }
        )

        // Move smoothly at moderate speed (~150 pt/s -> between walkExit and runEnter) -> enters .walk
        for _ in 0..<25 {
            mouse.x += 2.5
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .walk)

        // Sprint fast (~900 pt/s -> above runEnterSpeed) -> enters .run
        for _ in 0..<25 {
            mouse.x += 15.0
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .run)

        // Drop speed into the hysteresis deadband (~260 pt/s, between runExit=210 and runEnter=340)
        // Must STAY in .run instead of fluttering back to .walk!
        for _ in 0..<25 {
            mouse.x += 4.5
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.smoothedSpeed > config.runExitSpeed)
        #expect(state.smoothedSpeed < config.runEnterSpeed)
        #expect(state.behaviorState == .run)

        // Slow well below runExitSpeed (~110 pt/s) -> drops cleanly to .walk
        for _ in 0..<40 {
            mouse.x += 1.8
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .walk)

        // Stop moving and settle -> drops cleanly to .idle
        for _ in 0..<45 {
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .idle)
    }

    // MARK: - Stationary Evolution & 3-Tier Power Saving

    @Test("Stationary timeline transitions ~1s -> sit, ~3s -> lieDown -> sleep and wakes immediately")
    func stationaryEvolutionAndThreeTierPowerSaving() {
        let mouse = CGPoint(x: 400, y: 400)
        let config = MotionConfiguration(
            restingDelay: 0.45,
            sitDelay: 1.0,
            lieDownDelay: 3.0,
            lieDownTransitionDuration: 0.55,
            blinkIntervalRange: 20.0...20.0 // keep blinks out of the stationary timeline
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        // 0.30s -> still .idle, .active
        for _ in 0..<6 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .idle)
        #expect(state.refreshTier == .active)

        // 0.60s -> .idle, enters .resting (~24fps)
        for _ in 0..<6 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .idle)
        #expect(state.refreshTier == .resting)

        // Cross 1.0s -> .sit, .resting
        for _ in 0..<10 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .sit)
        #expect(state.refreshTier == .resting)

        // Cross 3.0s -> .lieDown first
        for _ in 0..<41 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .lieDown)
        #expect(state.refreshTier == .resting)

        // Finish lieDown transition (0.55s) -> .sleep and Tier 3 .sleeping
        for _ in 0..<15 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .sleep)
        #expect(state.refreshTier == .sleeping)

        // Sleeping poll without movement stays in sleep
        let stayAsleep = state.pollSleep(mouseLocation: mouse, deltaTime: 0.12)
        #expect(!stayAsleep.shouldWake)
        #expect(state.refreshTier == .sleeping)

        // Sleeping poll with mouse movement wakes immediately to active
        let wakeMove = state.pollSleep(mouseLocation: CGPoint(x: 412, y: 400), deltaTime: 0.12)
        #expect(wakeMove.shouldWake)
        #expect(wakeMove.wakeReason == .mouseMoved)
        #expect(state.refreshTier == .active)
        #expect(state.behaviorState != .sleep)
    }

    // MARK: - Click Queue & Action Power-Saving Guard

    @Test("Rapid left/right/middle clicks are queued without loss and prevent premature sleep")
    func clickQueueAndNoPrematureSleepDuringAction() {
        let mouse = CGPoint(x: 300, y: 300)
        let config = MotionConfiguration(
            restingDelay: 0.25,
            sitDelay: 0.6,
            lieDownDelay: 1.5,
            blinkIntervalRange: 20.0...20.0,
            maxClickQueueSize: 4,
            pawActionDuration: 0.30
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        // Put cat to sleep first
        for _ in 0..<50 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .sleep)
        #expect(state.refreshTier == .sleeping)

        // Wake via pollSleep with a click event, then burst 3 rapid clicks
        let wakeResult = state.pollSleep(mouseLocation: mouse, deltaTime: 0.1, events: [.leftClick])
        #expect(wakeResult.shouldWake)
        #expect(wakeResult.wakeReason == .inputEvent)

        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [.rightClick, .otherClick])
        #expect(state.behaviorState == .pawLeft)
        #expect(state.queuedActionCount == 2)
        #expect(state.refreshTier == .active)

        // Advance through pawLeft (0.30s): should transition cleanly to pawRight, stay .active
        for _ in 0..<20 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }
        #expect(state.behaviorState == .pawRight)
        #expect(state.queuedActionCount == 1)
        #expect(state.refreshTier == .active)
        #expect(state.stationaryDuration == 0)

        // Advance through pawRight: transitions to pawBoth
        for _ in 0..<20 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }
        #expect(state.behaviorState == .pawBoth)
        #expect(state.queuedActionCount == 0)
        #expect(state.refreshTier == .active)

        // Finish pawBoth: returns to idle and only THEN begins stationary countdown
        for _ in 0..<22 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }
        #expect(!state.isActionPlaying)
        #expect(state.behaviorState == .idle)
        #expect(state.stationaryDuration < config.sitDelay)
    }

    // MARK: - Scroll Roll & Decay

    @Test("Scroll accumulator triggers 360-degree roll above threshold and decays over time")
    func scrollAccumulatorRollAndDecay() {
        let mouse = CGPoint(x: 250, y: 250)
        let config = MotionConfiguration(
            rollActionDuration: 0.60,
            scrollRollThreshold: 40.0,
            scrollDecayRate: 5.0
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { _ in 10.0 }
        )

        // Small scroll below threshold decays cleanly without triggering roll
        state.stepActive(mouseLocation: mouse, deltaTime: 0.02, events: [.scroll(deltaX: 0, deltaY: 18.0)])
        #expect(state.behaviorState != .roll)
        #expect(state.scrollAccumulator > 0)

        for _ in 0..<30 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.scrollAccumulator == 0)
        #expect(state.behaviorState != .roll)

        // Cumulative scroll crossing threshold triggers .roll and sweeps full 2*pi
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [
            .scroll(deltaX: 0, deltaY: 24.0),
            .scroll(deltaX: 0, deltaY: 22.0)
        ])
        #expect(state.behaviorState == .roll)
        #expect(state.scrollAccumulator == 0)

        var maxRollSeen = 0.0
        for _ in 0..<30 {
            let pose = state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
            maxRollSeen = max(maxRollSeen, abs(pose.skeleton.bodyRoll))
        }
        #expect(maxRollSeen > .pi)
    }

    // MARK: - Back-and-Forth Gestures: Gentle Petting vs Violent Shaking

    @Test("Gentle back-and-forth petting triggers purr while violent rapid shake triggers dizzy")
    func gestureDifferentiatesPurrFromDizzy() {
        let config = MotionConfiguration(
            blinkIntervalRange: 20.0...20.0,
            petProximityRadius: 150.0,
            petReversalWindow: 0.90,
            petRequiredReversals: 3,
            petSpeedRange: 50.0...760.0,
            dizzyReversalWindow: 0.75,
            dizzyRequiredReversals: 4,
            dizzyMinSpeed: 850.0
        )

        // 1. Gentle petting near the cat (~220 pt/s, 4 reversals)
        var petState = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )
        var petMouse = CGPoint(x: 400, y: 400)
        let gentleOffsets = [22.0, -22.0, 22.0, -22.0, 22.0]
        for dx in gentleOffsets {
            for _ in 0..<5 {
                petMouse.x += dx / 5.0
                petState.stepActive(mouseLocation: petMouse, deltaTime: 0.02)
            }
        }
        #expect(petState.behaviorState == .purr)
        #expect(petState.pose.skeleton.expression == .happy)

        // 2. Violent rapid shaking (~1800 pt/s, 5 reversals)
        var dizzyState = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )
        var shakeMouse = CGPoint(x: 400, y: 400)
        let violentOffsets = [90.0, -90.0, 90.0, -90.0, 90.0, -90.0]
        for dx in violentOffsets {
            for _ in 0..<2 {
                shakeMouse.x += dx / 2.0
                dizzyState.stepActive(mouseLocation: shakeMouse, deltaTime: 0.02)
            }
        }
        #expect(dizzyState.behaviorState == .dizzy)
        #expect(dizzyState.pose.skeleton.expression == .dizzy)
    }

    // MARK: - 2-Bone IK, Tail Physics, 360-deg Projection & NaN Safety

    @Test("2-bone analytic IK respects reach limits and avoids NaN on degenerate inputs")
    func analyticIKBoundarySafety() {
        let root = Vec3(x: 0, y: 0, z: 10)
        let l1 = 6.0
        let l2 = 5.5

        // Over-extended target
        let far = AnalyticIK.solveTwoBone(
            root: root,
            target: Vec3(x: 50, y: 0, z: 10),
            upperLength: l1,
            lowerLength: l2,
            poleDirection: Vec3(x: 0, y: 1, z: 0)
        )
        #expect(far.joint.isFinite)
        #expect(far.endEffector.isFinite)
        #expect(abs((far.endEffector - root).length - (l1 + l2)) < 0.05)

        // Collapsed target (root == target) + zero pole fallback
        let collapsed = AnalyticIK.solveTwoBone(
            root: root,
            target: root,
            upperLength: l1,
            lowerLength: l2,
            poleDirection: .zero
        )
        #expect(collapsed.joint.isFinite)
        #expect(collapsed.endEffector.isFinite)
        #expect(abs((collapsed.joint - root).length - l1) < 0.05)
    }

    @Test("10-segment physics tail preserves segment lengths and never clips below floor")
    func tailPhysicsLengthAndFloorConstraints() {
        var tail = TailSimulation(nodeCount: 10, segmentLength: 3.1)
        let root = Vec3(x: -10, y: 0, z: 4.0)
        let basis = CatSkeletonBuilder.makeBasis(yaw: 0, pitch: 0, roll: 0)

        tail.reset(
            root: root,
            bodyForward: basis.forward,
            bodyLeft: basis.left,
            bodyUp: basis.up,
            tailPhase: 0,
            behavior: .lieDown
        )

        for stepIdx in 0..<60 {
            let phase = Double(stepIdx) * 0.1
            tail.step(
                root: root,
                bodyForward: basis.forward,
                bodyLeft: basis.left,
                bodyUp: basis.up,
                worldDelta: CGPoint(x: 3.0, y: -1.5),
                tailPhase: phase,
                behavior: stepIdx < 30 ? .run : .sleep,
                deltaTime: 1.0 / 60.0
            )

            #expect(tail.nodes.count == 10)
            for i in 0..<tail.nodes.count {
                #expect(tail.nodes[i].isFinite)
                #expect(tail.nodes[i].z >= tail.radii[i] - 0.001)
                if i > 0 {
                    let segLen = (tail.nodes[i] - tail.nodes[i - 1]).length
                    #expect(abs(segLen - tail.segmentLength) < 0.05)
                }
            }
        }
    }

    @Test("3D projection and skeleton remain finite across all yaw angles, zero vectors, and extreme coordinates")
    func projection360AndExtremeCoordinateSafety() {
        let projection = Projection3D(elevationDegrees: 23.0, scale: 1.0)

        // Front vs Back facing dot product sanity
        let frontDot = projection.facingDot(Vec3(x: 0, y: -1, z: 0))
        let backDot = projection.facingDot(Vec3(x: 0, y: 1, z: 0))
        #expect(frontDot > 0.5)
        #expect(backDot < -0.5)
        #expect(projection.facingDot(.zero) == 0)

        // Sweep full 360-degree yaw + NaN/Inf resilience in MotionState
        var state = MotionState(
            initialMouseLocation: CGPoint(x: -3840, y: -2160),
            blinkIntervalGenerator: { _ in 4.0 }
        )

        for deg in stride(from: 0.0, to: 360.0, by: 30.0) {
            let rad = deg * .pi / 180.0
            let target = CGPoint(x: -2000 + cos(rad) * 300, y: -1000 + sin(rad) * 300)
            let pose = state.stepActive(mouseLocation: target, deltaTime: 1.0 / 60.0)
            #expect(pose.position.x.isFinite && pose.position.y.isFinite)
            #expect(pose.skeleton.head.isFinite)
            #expect(pose.skeleton.rump.isFinite)
            #expect(pose.skeleton.frontLeftLeg.paw.isFinite)
            #expect(pose.skeleton.backRightLeg.joint.isFinite)
            let projHead = projection.project(pose.skeleton.head)
            #expect(projHead.screen.x.isFinite && projHead.screen.y.isFinite && projHead.viewDepth.isFinite)
        }

        // Inject NaN mouse & zero deltaTime safely
        let nanPose = state.stepActive(
            mouseLocation: CGPoint(x: Double.nan, y: Double.infinity),
            deltaTime: 0,
            events: [.scroll(deltaX: Double.nan, deltaY: Double.infinity)]
        )
        #expect(nanPose.position.x.isFinite && nanPose.position.y.isFinite)
        #expect(nanPose.skeleton.head.isFinite)
        #expect(nanPose.skeleton.spinePoints.count == 10)
        #expect(nanPose.skeleton.spinePoints.allSatisfy { $0.isFinite })
    }

    @Test("High-density spine interpolation and tapered tail remain smooth and finite across all action previews")
    func denseSpineAndTaperedTailAcrossPreviews() {
        var state = MotionState(
            initialMouseLocation: CGPoint(x: 500, y: 500),
            blinkIntervalGenerator: { _ in 10.0 }
        )

        for preview in ActionPreviewKind.allCases {
            state.setPreviewAction(preview)
            for _ in 0..<15 {
                let pose = state.stepActive(mouseLocation: CGPoint(x: 500, y: 500), deltaTime: 1.0 / 60.0)
                let sk = pose.skeleton
                #expect(sk.spinePoints.count == 10)
                #expect(sk.spineRadii.count == 10)
                #expect(sk.tailPoints.count == 10)
                #expect(sk.tailRadii.count == 10)
                #expect(sk.bodyForward.isFinite && sk.bodyLeft.isFinite && sk.bodyUp.isFinite)

                // Endpoints align with rump and neck, and radii stay plump and finite
                #expect((sk.spinePoints.first! - sk.rump).length < 0.01)
                #expect((sk.spinePoints.last! - sk.neck).length < 0.01)
                for i in 0..<sk.spinePoints.count {
                    #expect(sk.spinePoints[i].isFinite)
                    #expect(sk.spineRadii[i].isFinite && sk.spineRadii[i] >= 5.5 && sk.spineRadii[i] <= 10.0)
                }

                // Tail tapers smoothly from plump root to rounded tip
                #expect(sk.tailRadii.first! > sk.tailRadii.last!)
                #expect(sk.tailRadii.allSatisfy { $0.isFinite && $0 >= 1.8 })
            }
        }

        // Degenerate spine fallback check
        let degenerate = CatSkeletonBuilder.buildDenseSpine(
            rump: Vec3(x: Double.nan, y: 0, z: 0),
            torso: .zero,
            chest: .zero,
            neck: .zero,
            rumpRadius: 8.0,
            torsoRadius: 8.0,
            chestRadius: 8.0,
            neckRadius: 6.5,
            sampleCount: 10
        )
        #expect(degenerate.points.count == 10)
        #expect(degenerate.points.allSatisfy { $0.isFinite })
        #expect(degenerate.radii.allSatisfy { $0.isFinite && $0 > 1.0 })
    }

    @Test("All three palettes maintain visual contrast from white sticker border and misty blue uses amber iris")
    func appearancePalettesMaintainContrast() {
        for palette in CatPaletteID.allCases {
            let colors = palette.colors
            let maxChannel = max(colors.baseCoat.r, max(colors.baseCoat.g, colors.baseCoat.b))
            // Base coat must stay distinctly warmer/darker than pure #FFFFFF die-cut backing
            #expect(maxChannel <= 0.975)
            #expect(colors.outerRimTint.a > 0 && colors.outerRimTint.a <= 0.35)
        }
        #expect(CatPaletteID.smokyBlue.colors.eyeIris != nil)
    }
}
