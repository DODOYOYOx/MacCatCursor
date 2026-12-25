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

    @Test("Stationary timeline transitions ~1s -> sit, ~1.8s -> waitThinking, ~3s -> lieDown -> sleep and wakes immediately")
    func stationaryEvolutionAndThreeTierPowerSaving() {
        let mouse = CGPoint(x: 400, y: 400)
        let config = MotionConfiguration(
            restingDelay: 0.45,
            sitDelay: 1.0,
            waitThinkingDelay: 1.8,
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

        // Cross 1.8s -> .waitThinking, .resting
        for _ in 0..<16 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .waitThinking)
        #expect(state.refreshTier == .resting)

        // Cross 3.0s -> .lieDown first
        for _ in 0..<25 {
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
            pawActionDuration: 0.30,
            pawBothActionDuration: 0.30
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

    @Test("All four palettes maintain warm-white sticker contrast and Obsidian uses clean amber orb + #414141 rim line")
    func appearancePalettesMaintainContrast() {
        #expect(CatPaletteID.allCases.count == 4)
        #expect(CatPaletteID.allCases.first == .obsidian)

        for palette in CatPaletteID.allCases {
            let colors = palette.colors
            #expect(colors.stickerBorder == CatPaletteID.warmStickerWhite)
            #expect(abs(colors.stickerBorder.r - 246.0 / 255.0) < 0.002)
            #expect(abs(colors.stickerBorder.b - 243.0 / 255.0) < 0.002)
            let maxChannel = max(colors.baseCoat.r, max(colors.baseCoat.g, colors.baseCoat.b))
            // Base coat must stay distinctly separated from #F6F6F3 warm-white die-cut backing
            #expect(maxChannel <= 0.965)
            #expect(colors.outerRimTint.a > 0 && colors.outerRimTint.a <= 0.35)
        }

        let obsidian = CatPaletteID.obsidian.colors
        #expect(obsidian.baseCoat.r < 0.15 && obsidian.baseCoat.g < 0.15 && obsidian.baseCoat.b < 0.20)
        #expect(obsidian.eyeStyle == .cleanAmberOrb)
        #expect(obsidian.eyeIris != nil)
        #expect(abs(obsidian.occlusionArc.r - 65.0 / 255.0) < 0.01)

        #expect(CatPaletteID.smokyBlue.colors.eyeIris != nil)
        #expect(CatPaletteID.smokyBlue.colors.eyeStyle == .pupilWithEyelid)
        #expect(CatPaletteID.apricotCream.colors.eyeStyle == .pupilWithEyelid)
        #expect(CatPaletteID.calicoRagdoll.colors.eyeStyle == .pupilWithEyelid)
    }

    // MARK: - Phase 4 Proportions & 12-Action Matrix

    @Test("Refactored proportions: 1.6-1.8x head-to-torso ratio, tall outward ears, short stubby legs, and 2.5:1 conical tail")
    func refactoredCatProportions() {
        var state = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            blinkIntervalGenerator: { _ in 20.0 }
        )
        let standPose = state.stepActive(mouseLocation: CGPoint(x: 400, y: 400), deltaTime: 0.016)
        let sk = standPose.skeleton

        // 1. Big round head: headWidth / torsoWidth in [1.6, 1.8]
        let standTorsoWidth = sk.torsoRadius * 2.0
        let standRatio = sk.headWidth / standTorsoWidth
        #expect(standRatio >= 1.60 && standRatio <= 1.80)

        // Sitting widens torso slightly while staying balanced
        state.setPreviewAction(.sit)
        for _ in 0..<25 {
            state.stepActive(mouseLocation: CGPoint(x: 400, y: 400), deltaTime: 0.03)
        }
        let sitSk = state.pose.skeleton
        #expect(sitSk.torsoRadius > sk.torsoRadius)
        let sitRatio = sitSk.headWidth / (sitSk.torsoRadius * 2.0)
        #expect(sitRatio >= 1.55 && sitRatio <= 1.80)

        // 2. Tall pointed ears (48-58% of head height) tilted outward (12-16 deg)
        let headHeight = sk.headRadius * 2.0
        let leftBaseMid = (sk.leftEar.baseOuter + sk.leftEar.baseInner) * 0.5
        let earVec = sk.leftEar.tip - leftBaseMid
        let earHeightAlongUp = earVec.dot(sk.headUp)
        let earTiltOutward = earVec.dot(sk.headLeft)
        let earTiltDeg = atan2(earTiltOutward, earHeightAlongUp) * 180.0 / .pi
        let earHeightRatio = earVec.length / headHeight
        #expect(earHeightRatio >= 0.48 && earHeightRatio <= 0.58)
        #expect(earTiltDeg >= 12.0 && earTiltDeg <= 16.0)

        // 3. Short stubby legs <= 0.5 * headWidth; back leg thicker than front leg; plump paws
        #expect(sk.frontLegLength <= sk.headWidth * 0.5)
        #expect(sk.backLegLength <= sk.headWidth * 0.5)
        #expect(sk.backLeftLeg.upperRadius > sk.frontLeftLeg.upperRadius)
        #expect(sk.frontLeftLeg.pawRadius >= 2.8 && sk.backLeftLeg.pawRadius >= 3.0)

        // 4. Tapered tail: total length 1.3-1.8x trunk length, ~2.5:1 root-to-tip radius ratio
        let trunkLength = (sk.neck - sk.rump).length
        var tailLength = 0.0
        for i in 1..<sk.tailPoints.count {
            tailLength += (sk.tailPoints[i] - sk.tailPoints[i - 1]).length
        }
        let tailTrunkRatio = tailLength / trunkLength
        #expect(tailTrunkRatio >= 1.3 && tailTrunkRatio <= 1.8)
        let taperRatio = sk.tailRadii.first! / sk.tailRadii.last!
        #expect(abs(taperRatio - 2.5) < 0.05)
    }

    @Test("Drag pounce activates past threshold, wakes power saving, and exits on mouseUp or timeout")
    func dragPounceLifecycleAndPowerSaving() {
        var mouse = CGPoint(x: 350, y: 350)
        let config = MotionConfiguration(
            restingDelay: 0.25,
            sitDelay: 0.5,
            lieDownDelay: 1.5,
            blinkIntervalRange: 20.0...20.0,
            dragPounceThreshold: 10.0,
            dragPounceTimeout: 0.30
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
        #expect(state.refreshTier == .sleeping)

        // Mouse down + drag past threshold wakes cat and transitions into dragPounce
        mouse.x += 18.0
        let pouncePose = state.stepActive(
            mouseLocation: mouse,
            deltaTime: 0.016,
            events: [.leftClick, .mouseDragged(deltaX: 18.0, deltaY: 0.0)]
        )
        #expect(state.behaviorState == .dragPounce)
        #expect(state.isDragPounceActive)
        #expect(state.refreshTier == .active)
        // Front chest lowered below rump in dragPounce
        #expect(pouncePose.skeleton.chest.z < pouncePose.skeleton.rump.z)

        // MouseUp exits dragPounce cleanly
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [.mouseUp])
        #expect(!state.isDragPounceActive)
        #expect(state.behaviorState != .dragPounce)

        // Re-enter dragPounce and verify safety timeout exits if mouseUp is missed
        mouse.y += 16.0
        state.stepActive(
            mouseLocation: mouse,
            deltaTime: 0.016,
            events: [.mouseDragged(deltaX: 0.0, deltaY: 16.0)]
        )
        #expect(state.behaviorState == .dragPounce)
        for _ in 0..<25 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        }
        #expect(!state.isDragPounceActive)

        // Allows power saving to resume once idle
        for _ in 0..<50 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.refreshTier == .sleeping)
    }

    @Test("Meow wakes power saving, exposes open meow mouth, and restores resting after 1.1s")
    func meowTriggerAndAutoRecovery() {
        let mouse = CGPoint(x: 300, y: 300)
        let config = MotionConfiguration(
            restingDelay: 0.25,
            sitDelay: 0.6,
            lieDownDelay: 1.5,
            blinkIntervalRange: 20.0...20.0
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )
        #expect(config.pawActionDuration == 0.42)
        #expect(config.pawBothActionDuration == 0.52)
        #expect(config.rollActionDuration == 0.64)
        #expect(config.meowActionDuration == 1.10)
        #expect(config.purrActionDuration == 2.60)
        #expect(config.dizzyActionDuration == 3.60)

        // Sleep first
        for _ in 0..<50 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.refreshTier == .sleeping)

        // Wake via meow event
        let wake = state.pollSleep(mouseLocation: mouse, deltaTime: 0.05, events: [.meow])
        #expect(wake.shouldWake)
        #expect(wake.wakeReason == .inputEvent)

        let meowPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        #expect(state.behaviorState == .meow)
        #expect(meowPose.skeleton.expression == .meow)
        #expect(state.refreshTier == .active)

        // Advance past 1.10s meow duration -> finishes cleanly and resumes stationary power saving
        for _ in 0..<24 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(!state.isActionPlaying)
        #expect(state.behaviorState != .meow)

        for _ in 0..<45 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.refreshTier == .sleeping)
    }

    @Test("Belly-up dizzy, compact ball roll, high paw swipe, and particle counts across states")
    func bellyUpDizzyBallRollHighPawAndParticles() {
        let mouse = CGPoint(x: 420, y: 420)
        var state = MotionState(
            initialMouseLocation: mouse,
            blinkIntervalGenerator: { _ in 20.0 }
        )

        // 1. Dizzy: belly-up (bodyRoll ~ pi), all 4 paws raised, 5 orbiting stars
        state.setPreviewAction(.dizzy)
        var dizzyPose: CatPose!
        for _ in 0..<20 {
            dizzyPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        }
        #expect(state.behaviorState == .dizzy)
        #expect(abs(abs(dizzyPose.skeleton.bodyRoll) - .pi) < 0.25)
        #expect(dizzyPose.skeleton.frontLeftLeg.paw.z > dizzyPose.skeleton.frontLeftLeg.root.z)
        #expect(dizzyPose.skeleton.backRightLeg.paw.z > dizzyPose.skeleton.backRightLeg.root.z)
        #expect(dizzyPose.particles.filter { $0.kind == .star }.count == 5)

        // 2. Roll: spine compresses into a compact wool ball mid-roll
        state.setPreviewAction(nil)
        let normalSpan = (state.stepActive(mouseLocation: mouse, deltaTime: 0.016).skeleton.chest - state.pose.skeleton.rump).length
        state.setPreviewAction(.roll)
        var minSpan = Double.greatestFiniteMagnitude
        for _ in 0..<20 {
            let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
            if p.skeleton.behaviorState == .roll {
                minSpan = min(minSpan, (p.skeleton.chest - p.skeleton.rump).length)
            }
        }
        #expect(minSpan < normalSpan * 0.72)

        // 3. High pawLeft swipe: left paw raises high above resting floor
        state.setPreviewAction(.pawLeft)
        var peakPawZ = 0.0
        for _ in 0..<20 {
            let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
            peakPawZ = max(peakPawZ, p.skeleton.frontLeftLeg.paw.z)
        }
        #expect(peakPawZ > 11.5)

        // 4. Purr: emits up to 3 hearts and holds happy ^ ^ expression
        state.setPreviewAction(.purr)
        for _ in 0..<80 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.025)
        }
        #expect(state.pose.skeleton.expression == .happy)
        #expect(state.pose.particles.filter { $0.kind == .heart }.count == 3)

        // 5. Sleep: emits up to 3 progressively larger Z particles
        state.setPreviewAction(.sleep)
        for _ in 0..<80 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.025)
        }
        let zCount = state.pose.particles.filter { $0.kind == .sleepZ }.count
        #expect(zCount >= 1 && zCount <= 3)

        // 6. WaitThinking preview stays active and upright
        state.setPreviewAction(.waitThinking)
        let waitPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        #expect(waitPose.skeleton.behaviorState == .waitThinking)
        #expect(state.refreshTier == .active)
        #expect(ActionPreviewKind.allCases.count == 13)
    }
}
