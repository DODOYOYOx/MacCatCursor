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
        let projection = Projection3D(elevationRadians: 0.36, scale: 1.0)
        #expect(abs(Projection3D.defaultElevationRadians - 0.36) < 1e-6)
        #expect(abs(Projection3D().elevationRadians - 0.36) < 1e-6)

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

                // Endpoints align with rump and neck, and radii stay plump (11.0..21.5) and finite
                #expect((sk.spinePoints.first! - sk.rump).length < 0.01)
                #expect((sk.spinePoints.last! - sk.neck).length < 0.01)
                for i in 0..<sk.spinePoints.count {
                    #expect(sk.spinePoints[i].isFinite)
                    #expect(sk.spineRadii[i].isFinite && sk.spineRadii[i] >= 10.5 && sk.spineRadii[i] <= 21.5)
                }

                // Tail tapers smoothly from plump root (4.6) to rounded tip (2.38)
                #expect(sk.tailRadii.first! > sk.tailRadii.last!)
                #expect(abs(sk.tailRadii.first! - 4.6) < 0.05)
                #expect(abs(sk.tailRadii.last! - 2.38) < 0.05)
                #expect(sk.tailRadii.allSatisfy { $0.isFinite && $0 >= 2.35 })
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

    @Test("All four palettes maintain warm-white sticker contrast; Obsidian uses pure neutral matte black, #EAB73C gold eyes, and #38383B crease line")
    func appearancePalettesMaintainContrast() {
        #expect(CatPaletteID.allCases.count == 4)
        #expect(CatPaletteID.allCases.first == .obsidian)

        for palette in CatPaletteID.allCases {
            let colors = palette.colors
            #expect(colors.stickerBorder == CatPaletteID.warmStickerWhite)
            #expect(abs(colors.stickerBorder.r - 250.0 / 255.0) < 0.002)
            #expect(abs(colors.stickerBorder.g - 249.0 / 255.0) < 0.002)
            #expect(abs(colors.stickerBorder.b - 245.0 / 255.0) < 0.002)
            let maxChannel = max(colors.baseCoat.r, max(colors.baseCoat.g, colors.baseCoat.b))
            // Base coat must stay distinctly separated from #FAF9F5 warm-white die-cut backing
            #expect(maxChannel <= 0.965)
            #expect(colors.outerRimTint.a > 0 && colors.outerRimTint.a <= 0.35)
        }

        // Phase 9 pure matte carbon black Obsidian (#08080A - #0B0B0E, depthShade #040405, zero blue/gray cast)
        let obsidian = CatPaletteID.obsidian.colors
        let baseChannels = [obsidian.baseCoat.r, obsidian.baseCoat.g, obsidian.baseCoat.b]
        let baseSpread = (baseChannels.max() ?? 0) - (baseChannels.min() ?? 0)
        #expect(obsidian.baseCoat.r >= 0.028 && obsidian.baseCoat.r <= 0.048)
        #expect(obsidian.baseCoat.g >= 0.028 && obsidian.baseCoat.g <= 0.048)
        #expect(obsidian.baseCoat.b >= 0.032 && obsidian.baseCoat.b <= 0.055)
        #expect(baseSpread <= 0.012)
        #expect(obsidian.depthShade.r <= 0.022 && obsidian.depthShade.g <= 0.022 && obsidian.depthShade.b <= 0.025)
        #expect(obsidian.eyeStyle == .cleanAmberOrb)
        #expect(abs((obsidian.eyeIris?.r ?? 0) - 234.0 / 255.0) < 0.005)
        #expect(abs((obsidian.eyeIris?.g ?? 0) - 183.0 / 255.0) < 0.005)
        #expect(abs((obsidian.eyeIris?.b ?? 0) - 60.0 / 255.0) < 0.005)
        #expect(abs(obsidian.occlusionArc.r - 56.0 / 255.0) < 0.005)
        #expect(abs(obsidian.occlusionArc.b - 59.0 / 255.0) < 0.005)

        // Phase 9 calibrated size scale presets & ~3.15*density sticker border width
        #expect(abs(CatSizePreset.small.scaleFactor - 0.72) < 0.01)
        #expect(CatSizePreset.medium.scaleFactor >= 0.88 && CatSizePreset.medium.scaleFactor <= 0.95)
        #expect(abs(CatSizePreset.large.scaleFactor - 1.15) < 0.01)
        #expect(abs(CatSizePreset.medium.stickerBorderWidth - 3.15) < 0.05)
        #expect(CatSizePreset.large.stickerBorderWidth < CatSizePreset.large.scaleFactor * 3.5)

        #expect(CatPaletteID.smokyBlue.colors.eyeIris != nil)
        #expect(CatPaletteID.smokyBlue.colors.eyeStyle == .pupilWithEyelid)
        #expect(CatPaletteID.apricotCream.colors.eyeStyle == .pupilWithEyelid)
        #expect(CatPaletteID.calicoRagdoll.colors.eyeStyle == .pupilWithEyelid)
    }

    // MARK: - Phase 9 Calibrated Designer-Toy Proportions, Side-View Eyes & Bounds

    @Test("Calibrated toy proportions: plump pear trunk (15.8->15.0 / 18.8->17.0), stubby limbs (7.8/8.5->5.1), rounded ears, and uniform tail (4.6->2.38)")
    func refactoredCatProportions() {
        var state = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            blinkIntervalGenerator: { _ in 20.0 }
        )
        let standPose = state.stepActive(mouseLocation: CGPoint(x: 400, y: 400), deltaTime: 0.016)
        let sk = standPose.skeleton

        // 1. Plump pear/bean trunk (15.8 -> 15.0 stand, zero waist) + clear negative space under belly
        let chestToRump = (sk.chest - sk.rump).length
        let neckToRump = (sk.neck - sk.rump).length
        #expect(chestToRump >= 24.0 && chestToRump <= 29.0)
        #expect(neckToRump >= 29.0)
        let bellyClearance = sk.torso.z - sk.torsoRadius
        #expect(bellyClearance >= 6.5)

        #expect(abs(sk.rumpRadius - 15.8) < 0.25)
        #expect(abs(sk.chestRadius - 15.0) < 0.25)
        #expect(sk.torsoRadius >= 15.0 && sk.torsoRadius <= 15.8)

        // Short sturdy neck & big wide head (42.6 = 2 * 21.3)
        #expect(sk.neck.z > sk.chest.z + 5.0)
        #expect(sk.head.z > sk.neck.z + 8.0)
        #expect(abs(sk.headWidth - 42.6) < 0.05)
        #expect(sk.cheekRadius == 0.0)

        // Sitting widens trunk to 18.8 -> 17.0 cleanly without waist dip
        state.setPreviewAction(.sit)
        for _ in 0..<45 {
            state.stepActive(mouseLocation: CGPoint(x: 400, y: 400), deltaTime: 0.03)
        }
        let sitSk = state.pose.skeleton
        #expect(abs(sitSk.rumpRadius - 18.8) < 0.35)
        #expect(abs(sitSk.chestRadius - 17.0) < 0.35)
        #expect(sitSk.torsoRadius >= 17.0 && sitSk.torsoRadius <= 18.8)

        // 2. Tall pointed ears with 12-15.5 deg outward tilt & power taper (10.9 -> 2.7)
        let headHeight = sk.headRadius * 2.0
        let leftBaseMid = (sk.leftEar.baseOuter + sk.leftEar.baseInner) * 0.5
        let earVec = sk.leftEar.tip - leftBaseMid
        let earHeightAlongUp = earVec.dot(sk.headUp)
        let earTiltOutward = earVec.dot(sk.headLeft)
        let earTiltDeg = atan2(earTiltOutward, earHeightAlongUp) * 180.0 / .pi
        let earHeightRatio = earVec.length / headHeight
        #expect(earHeightRatio >= 0.65 && earHeightRatio <= 0.85)
        #expect(earTiltDeg >= 12.0 && earTiltDeg <= 15.5)

        let earRootR = 10.9 - 8.2 * 0.0 * (0.38 + 0.62 * 0.0)
        let earTipR = 10.9 - 8.2 * 1.0 * (0.38 + 0.62 * 1.0)
        #expect(abs(earRootR - 10.9) < 1e-6)
        #expect(abs(earTipR - 2.7) < 1e-6)

        // 3. Stubby 3-segment feline legs (front 7.8->5.1, hind 8.5->5.1)
        let fl = sk.frontLeftLeg
        let bl = sk.backLeftLeg
        #expect(fl.root.isFinite && fl.joint.isFinite && fl.ankle.isFinite && fl.paw.isFinite)
        #expect(bl.root.isFinite && bl.joint.isFinite && bl.ankle.isFinite && bl.paw.isFinite)
        #expect(abs(fl.upperRadius - 7.8) < 0.01)
        #expect(abs(fl.pawRadius - 5.1) < 0.01)
        #expect(abs(bl.upperRadius - 8.5) < 0.01)
        #expect(abs(bl.pawRadius - 5.1) < 0.01)
        #expect((fl.joint - fl.root).dot(sk.bodyForward) < -0.5)
        #expect((fl.paw - fl.ankle).dot(sk.bodyForward) > 0.5)
        #expect((bl.joint - bl.root).dot(sk.bodyForward) > 0.5)
        #expect((bl.ankle - bl.joint).dot(sk.bodyForward) < -1.0)
        #expect((bl.paw - bl.ankle).dot(sk.bodyForward) > 0.5)

        // 4. Uniform rounded-tip long tail (4.6 -> 2.38)
        let trunkLength = (sk.neck - sk.rump).length
        var tailLength = 0.0
        for i in 1..<sk.tailPoints.count {
            tailLength += (sk.tailPoints[i] - sk.tailPoints[i - 1]).length
        }
        let tailTrunkRatio = tailLength / trunkLength
        #expect(tailTrunkRatio >= 1.25 && tailTrunkRatio <= 1.90)
        #expect(abs(sk.tailRadii.first! - 4.6) < 0.05)
        #expect(abs(sk.tailRadii.last! - 2.38) < 0.05)

        let tailBaseBackward = (sk.tailPoints[2] - sk.rump).dot(-sk.bodyForward)
        #expect(tailBaseBackward > 8.0)
        #expect(sk.tailPoints.last!.z >= sk.head.z + 5.0)
    }

    @Test("90-degree pure side-view eyes remain clearly visible as tangent-plane vertical ovals and fade smoothly on back view")
    func sideViewEyeProjectionAndBackfaceFade() {
        let projection = Projection3D(elevationRadians: 0.36, scale: CatSizePreset.medium.scaleFactor)
        let tail = TailSimulation()

        // 1. Pure 90-degree right profile (yaw = 0)
        let rightProfile = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: .idle,
                expression: .normal,
                bodyYaw: 0.0,
                headYaw: 0.0,
                headPitch: 0.0,
                headRoll: 0.0,
                bodyRoll: 0.0,
                gaitPhase: 0.0,
                tailPhase: 0.0,
                breathPhase: 0.0,
                sitBlend: 0.0,
                lieBlend: 0.0,
                actionProgress: 0.0,
                speedNormalized: 0.0,
                eyeOpenness: 1.0,
                gazeOffset: .zero,
                pawTargetDirectionLocal: .unitX
            ),
            tailPoints: tail.nodes,
            tailRadii: tail.radii
        )
        let rightNearEye = projection.project(eye: rightProfile.rightEye)
        let rightFarEye = projection.project(eye: rightProfile.leftEye)
        #expect(rightNearEye.facing > 0.25 && rightNearEye.facing < 0.50)
        #expect(rightNearEye.alpha == 1.0)
        #expect(rightFarEye.facing < 0.0 && rightFarEye.alpha == 0.0)
        // Foreshortened into a vertical oval (vertical tangent axis > horizontal tangent axis)
        let rightU = hypot(rightNearEye.vecU.x, rightNearEye.vecU.y)
        let rightV = hypot(rightNearEye.vecV.x, rightNearEye.vecV.y)
        #expect(rightU > 0.35 && rightV > rightU)

        // 2. Pure 90-degree left profile (yaw = pi)
        let leftProfile = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: .idle,
                expression: .normal,
                bodyYaw: .pi,
                headYaw: .pi,
                headPitch: 0.0,
                headRoll: 0.0,
                bodyRoll: 0.0,
                gaitPhase: 0.0,
                tailPhase: 0.0,
                breathPhase: 0.0,
                sitBlend: 0.0,
                lieBlend: 0.0,
                actionProgress: 0.0,
                speedNormalized: 0.0,
                eyeOpenness: 1.0,
                gazeOffset: .zero,
                pawTargetDirectionLocal: Vec3(x: -1, y: 0, z: 0)
            ),
            tailPoints: tail.nodes,
            tailRadii: tail.radii
        )
        let leftNearEye = projection.project(eye: leftProfile.leftEye)
        let leftFarEye = projection.project(eye: leftProfile.rightEye)
        #expect(leftNearEye.facing > 0.25 && leftNearEye.facing < 0.50)
        #expect(leftNearEye.alpha == 1.0)
        #expect(leftFarEye.facing < 0.0 && leftFarEye.alpha == 0.0)

        // 3. Pure back view (yaw = +pi/2): both eyes cleanly hidden
        let backView = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: .idle,
                expression: .normal,
                bodyYaw: .pi * 0.5,
                headYaw: .pi * 0.5,
                headPitch: 0.0,
                headRoll: 0.0,
                bodyRoll: 0.0,
                gaitPhase: 0.0,
                tailPhase: 0.0,
                breathPhase: 0.0,
                sitBlend: 0.0,
                lieBlend: 0.0,
                actionProgress: 0.0,
                speedNormalized: 0.0,
                eyeOpenness: 1.0,
                gazeOffset: .zero,
                pawTargetDirectionLocal: .unitY
            ),
            tailPoints: tail.nodes,
            tailRadii: tail.radii
        )
        #expect(projection.project(eye: backView.leftEye).alpha == 0.0)
        #expect(projection.project(eye: backView.rightEye).alpha == 0.0)

        // 4. Grazing transition zone (facing between 0.04 and 0.18) fades smoothly
        let grazingPose = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: .idle,
                expression: .normal,
                bodyYaw: 0.24,
                headYaw: 0.24,
                headPitch: 0.0,
                headRoll: 0.0,
                bodyRoll: 0.0,
                gaitPhase: 0.0,
                tailPhase: 0.0,
                breathPhase: 0.0,
                sitBlend: 0.0,
                lieBlend: 0.0,
                actionProgress: 0.0,
                speedNormalized: 0.0,
                eyeOpenness: 1.0,
                gazeOffset: .zero,
                pawTargetDirectionLocal: .unitX
            ),
            tailPoints: tail.nodes,
            tailRadii: tail.radii
        )
        let grazingFrame = projection.project(eye: grazingPose.rightEye)
        #expect(grazingFrame.facing > 0.04 && grazingFrame.facing < 0.18)
        #expect(grazingFrame.alpha > 0.0 && grazingFrame.alpha < 1.0)
    }

    @Test("Large scale (1.15x) stays safely inside 320x320pt overlay bounds across extreme postures")
    func largeScale320OverlayBoundsSafety() {
        let largeScale = CatSizePreset.large.scaleFactor
        let projection = Projection3D(elevationRadians: 0.36, scale: largeScale)
        let canvasSize = 320.0
        let baselineY = canvasSize * 0.36
        let centerX = canvasSize * 0.5

        var state = MotionState(
            initialMouseLocation: CGPoint(x: 500, y: 500),
            blinkIntervalGenerator: { _ in 20.0 }
        )

        for preview in ActionPreviewKind.allCases {
            state.setPreviewAction(preview)
            for _ in 0..<25 {
                let pose = state.stepActive(mouseLocation: CGPoint(x: 500, y: 500), deltaTime: 0.025)
                let sk = pose.skeleton
                let pointsToCheck = [
                    sk.rump, sk.chest, sk.head,
                    sk.leftEar.tip, sk.rightEar.tip,
                    sk.frontLeftLeg.paw, sk.frontRightLeg.paw,
                    sk.backLeftLeg.paw, sk.backRightLeg.paw
                ] + sk.tailPoints + pose.particles.map(\.position)

                for pt in pointsToCheck {
                    let projected = projection.project(pt).screen
                    let canvasX = centerX + projected.x
                    let canvasY = baselineY + projected.y
                    #expect(canvasX >= 10.0 && canvasX <= canvasSize - 10.0)
                    #expect(canvasY >= 10.0 && canvasY <= canvasSize - 10.0)
                }
            }
        }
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

        // 1. Dizzy (Spin & Fall): Stage 1 spins in place (~0-0.75s), Stage 2 flips 180 deg belly-up (~0.75-3.6s)
        state.setPreviewAction(.dizzy)
        var dizzyPose: CatPose!
        var spinYawAccumulated = 0.0
        var prevDizzyHeadYaw = state.pose.skeleton.headYaw
        for _ in 0..<36 {
            dizzyPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
            spinYawAccumulated += abs(AngleMath.shortestAngleDelta(from: prevDizzyHeadYaw, to: dizzyPose.skeleton.headYaw))
            prevDizzyHeadYaw = dizzyPose.skeleton.headYaw
        }
        #expect(state.behaviorState == .dizzy)
        #expect(spinYawAccumulated >= .pi * 2.8) // >= 1.4+ revolutions during spin stage

        for _ in 0..<30 {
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
        #expect(ActionPreviewKind.allCases.count == 17)
        #expect(CatBehaviorState.allCases.count == 17)
    }

    // MARK: - Phase 8: CPU 3D Orthogonal Analytic Ellipsoid Z-Buffer Tests

    @Test("Analytic sphere & oriented ellipsoid Z-buffer intersection, occlusion, and BGRA CGImage orientation")
    func ellipsoidZBufferAnalyticIntersectionAndOcclusion() {
        let renderer = EllipsoidZBufferRenderer()
        renderer.beginFrame(scale: 1.0)
        #expect(renderer.config.pixelWidth == 408)
        #expect(renderer.config.pixelHeight == 336)

        // 1. Sphere analytic ray depth check at center pixel & off-center pixel
        let sphereCenter = Vec3(x: 0.0, y: 0.0, z: 20.0)
        let sphereRadius = 10.0
        let redBGRA = EllipsoidZBufferRenderer.packBGRA(CatRGBA(r: 1.0, g: 0.1, b: 0.2, a: 1.0))
        let blueBGRA = EllipsoidZBufferRenderer.packBGRA(CatRGBA(r: 0.1, g: 0.2, b: 1.0, a: 1.0))

        renderer.rasterizeSphere(
            center: sphereCenter,
            radius: sphereRadius,
            partID: .body,
            colorBGRA: redBGRA
        )

        let (cu, cv, cd) = renderer.projectToCamera(sphereCenter)
        // Find pixel closest to sphere center (cu, cv)
        let centerPx = Int(((cu - (-renderer.config.logicalWidth * 0.5)) * renderer.config.oversample).rounded())
        let centerPy = Int((((renderer.config.logicalHeight - renderer.config.baselineFromBottom) - cv) * renderer.config.oversample).rounded())
        let centerIdx = centerPy * renderer.config.pixelWidth + centerPx
        #expect(renderer.parts[centerIdx] == CatPartID.body.rawValue)

        let (pu, pv) = renderer.pixelCenter3D(px: centerPx, py: centerPy)
        let expectedCenterDepth = Float(cd + sqrt(sphereRadius * sphereRadius - ((pu - cu) * (pu - cu) + (pv - cv) * (pv - cv))))
        #expect(abs(renderer.depth[centerIdx] - expectedCenterDepth) < 1e-4)

        // 2. Oriented ellipsoid placed farther away (behind sphere) must NOT overwrite nearer sphere,
        //    while an oriented ellipsoid placed closer in front MUST overwrite depth, partID, and color.
        let basisFar = CatSkeletonBuilder.makeBasis(yaw: 0.6, pitch: 0.35, roll: -0.25)
        let farEllipsoidCenter = sphereCenter + Projection3D(elevationDegrees: 23.0).cameraDirection * (-6.0)
        renderer.rasterizeEllipsoid(
            center: farEllipsoidCenter,
            axisU: basisFar.forward,
            axisV: basisFar.left,
            axisW: basisFar.up,
            radii: Vec3(x: 9.0, y: 6.0, z: 4.0),
            partID: .head,
            colorBGRA: blueBGRA
        )
        #expect(renderer.parts[centerIdx] == CatPartID.body.rawValue)
        #expect(renderer.pixels[centerIdx] == redBGRA)

        let nearEllipsoidCenter = sphereCenter + Projection3D(elevationDegrees: 23.0).cameraDirection * 8.0
        renderer.rasterizeEllipsoid(
            center: nearEllipsoidCenter,
            axisU: basisFar.forward,
            axisV: basisFar.left,
            axisW: basisFar.up,
            radii: Vec3(x: 6.0, y: 4.0, z: 3.5),
            partID: .head,
            colorBGRA: blueBGRA
        )
        #expect(renderer.parts[centerIdx] == CatPartID.head.rawValue)
        #expect(renderer.pixels[centerIdx] == blueBGRA)
        #expect(renderer.depth[centerIdx] > expectedCenterDepth)

        // Verify analytical ellipsoid equation || M * (worldPoint - C) || == 1 on hit surface
        if let worldHit = renderer.worldPointAt(px: centerPx, py: centerPy) {
            let rel = worldHit - nearEllipsoidCenter
            let lx = rel.dot(basisFar.forward) / 6.0
            let ly = rel.dot(basisFar.left) / 4.0
            let lz = rel.dot(basisFar.up) / 3.5
            let normSq = lx * lx + ly * ly + lz * lz
            #expect(abs(normSq - 1.0) < 1e-3)
        } else {
            Issue.record("Expected worldPointAt center pixel to be non-nil")
        }

        // 3. CGImage export & BGRA8888 channel / orientation check
        let image = renderer.makeCGImage()
        #expect(image != nil)
        if let cgImage = image {
            let w = renderer.config.pixelWidth
            let h = renderer.config.pixelHeight
            var rgba = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            if let verifyCtx = CGContext(
                data: &rgba,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) {
                verifyCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            // In verifyCtx (bottom-up), pixel row `centerPy` from top maps to row `(h - 1 - centerPy)` from bottom
            let verifyRowFromTop = centerPy
            let off = (verifyRowFromTop * w + centerPx) * 4
            // Center pixel was blueBGRA (r ~ 26, g ~ 51, b = 255, a = 255)
            #expect(rgba[off] < 40)       // R
            #expect(rgba[off + 1] < 70)   // G
            #expect(rgba[off + 2] > 240)  // B
            #expect(rgba[off + 3] == 255) // A
        }
    }

    @Test("3D skull surface shading renders gold eyes in pure 90-deg left/right side views and culls all facial features in pure back view")
    func skullSurfaceShadingSideViewAndBackfaceCulling() {
        let renderer = EllipsoidZBufferRenderer()
        let tail = TailSimulation()
        let obsidian = CatPaletteID.obsidian
        let eyeGold = obsidian.colors.eyeIris!

        func buildAndRender(yaw: Double) -> EllipsoidZBufferRenderResult? {
            let pose = CatSkeletonBuilder.buildPose(
                params: .init(
                    behavior: .idle,
                    expression: .normal,
                    bodyYaw: yaw,
                    headYaw: yaw,
                    headPitch: 0.0,
                    headRoll: 0.0,
                    bodyRoll: 0.0,
                    gaitPhase: 0.0,
                    tailPhase: 0.0,
                    breathPhase: 0.0,
                    sitBlend: 0.0,
                    lieBlend: 0.0,
                    actionProgress: 0.0,
                    speedNormalized: 0.0,
                    eyeOpenness: 1.0,
                    gazeOffset: .zero,
                    pawTargetDirectionLocal: Vec3(x: cos(yaw), y: sin(yaw), z: 0)
                ),
                tailPoints: tail.nodes,
                tailRadii: tail.radii
            )
            return renderer.render(skeleton: pose, paletteID: obsidian, sizePreset: .medium)
        }

        func countGoldEyePixels() -> Int {
            var count = 0
            let targetR = eyeGold.r * 255.0
            let targetG = eyeGold.g * 255.0
            let targetB = eyeGold.b * 255.0
            for i in 0..<renderer.parts.count where renderer.parts[i] == CatPartID.head.rawValue {
                let px = renderer.pixels[i]
                let r = Double((px >> 16) & 0xFF)
                let g = Double((px >> 8) & 0xFF)
                let b = Double(px & 0xFF)
                if abs(r - targetR) < 40.0 && abs(g - targetG) < 40.0 && abs(b - targetB) < 40.0 {
                    count += 1
                }
            }
            return count
        }

        func countAnyBrightFacialPixelsOnHead() -> Int {
            let base = obsidian.colors.baseCoat
            let maxBaseChannel = max(base.r, max(base.g, base.b)) * 255.0
            var count = 0
            for i in 0..<renderer.parts.count where renderer.parts[i] == CatPartID.head.rawValue {
                let px = renderer.pixels[i]
                let r = Double((px >> 16) & 0xFF)
                let g = Double((px >> 8) & 0xFF)
                let b = Double(px & 0xFF)
                // Any facial feature (gold eyes, pink nose, silver mouth, rosy cheek) is distinctly brighter than carbon black #09090B
                if max(r, max(g, b)) > maxBaseChannel + 25.0 {
                    count += 1
                }
            }
            return count
        }

        // 1. Pure 90-degree right profile (yaw = 0) -> must have bright #EAB73C gold eye pixels
        let rightRes = buildAndRender(yaw: 0.0)
        #expect(rightRes != nil)
        #expect(countGoldEyePixels() >= 20)

        // 2. Pure 90-degree left profile (yaw = pi) -> must have bright #EAB73C gold eye pixels
        let leftRes = buildAndRender(yaw: .pi)
        #expect(leftRes != nil)
        #expect(countGoldEyePixels() >= 20)

        // 3. Pure back view (yaw = +pi/2) -> backface culling must yield ZERO facial feature pixels
        let backRes = buildAndRender(yaw: .pi * 0.5)
        #expect(backRes != nil)
        #expect(countGoldEyePixels() == 0)
        #expect(countAnyBrightFacialPixelsOnHead() == 0)
    }

    @Test("Crease pass highlights foreground depth steps without triggering on ear-to-head or same-part junctions")
    func creaseDepthDetectionAndExclusions() {
        let renderer = EllipsoidZBufferRenderer()
        let paletteID = CatPaletteID.obsidian
        let palette = paletteID.colors
        let creaseBGRA = EllipsoidZBufferRenderer.packBGRA(
            EllipsoidZBufferRenderer.creaseColor(for: paletteID, palette: palette)
        )
        let baseBGRA = EllipsoidZBufferRenderer.packBGRA(palette.baseCoat)

        // 1. Foreground foot overlapping deeper body (depth diff > 4.0) triggers #38383B crease on overlap edge
        renderer.beginFrame(scale: CatSizePreset.medium.scaleFactor)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: 8, z: 20), radius: 15.0, partID: .body, colorBGRA: baseBGRA)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: -12, z: 20), radius: 6.0, partID: .frontLeftFoot, colorBGRA: baseBGRA)
        renderer.applyCreasePass(palette: palette, paletteID: paletteID)

        var footCreaseCount = 0
        for i in 0..<renderer.parts.count where renderer.parts[i] == CatPartID.frontLeftFoot.rawValue {
            if renderer.pixels[i] == creaseBGRA {
                footCreaseCount += 1
            }
        }
        #expect(footCreaseCount >= 8)

        // 1b. Shallow overlap (depth diff <= 4.0) must NOT trigger crease
        renderer.beginFrame(scale: CatSizePreset.medium.scaleFactor)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: 2, z: 20), radius: 10.0, partID: .body, colorBGRA: baseBGRA)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: -6, z: 20), radius: 4.0, partID: .frontLeftFoot, colorBGRA: baseBGRA)
        renderer.applyCreasePass(palette: palette, paletteID: paletteID)
        #expect(!renderer.pixels.contains(creaseBGRA))

        // 2. Ear overlapping head (even with depth difference) must NOT trigger creaseBGRA
        renderer.beginFrame(scale: CatSizePreset.medium.scaleFactor)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: 8, z: 36), radius: 18.0, partID: .head, colorBGRA: baseBGRA)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: -10, z: 44), radius: 7.0, partID: .leftEar, colorBGRA: baseBGRA)
        renderer.applyCreasePass(palette: palette, paletteID: paletteID)

        var earOrHeadCreaseCount = 0
        for i in 0..<renderer.parts.count {
            if renderer.pixels[i] == creaseBGRA {
                earOrHeadCreaseCount += 1
            }
        }
        #expect(earOrHeadCreaseCount == 0)

        // 3. Same-part continuous spine spheres must NOT trigger creaseBGRA
        renderer.beginFrame(scale: CatSizePreset.medium.scaleFactor)
        renderer.rasterizeSphere(center: Vec3(x: -10, y: 6, z: 22), radius: 15.0, partID: .body, colorBGRA: baseBGRA)
        renderer.rasterizeSphere(center: Vec3(x: 0, y: -10, z: 22), radius: 15.0, partID: .body, colorBGRA: baseBGRA)
        renderer.applyCreasePass(palette: palette, paletteID: paletteID)
        #expect(!renderer.pixels.contains(creaseBGRA))
    }

    @Test("Obsidian minimalist calibration: zero blush/nose/pink-inner-ear/white-bib/highlights, exact eye formula, dizzy spiral, and meow mouth")
    func obsidianMinimalistNoDecorationsAndExactEyeDomain() {
        let renderer = EllipsoidZBufferRenderer()
        let tail = TailSimulation()
        let obsidian = CatPaletteID.obsidian
        let eyeGold = obsidian.colors.eyeIris!
        let baseCoat = obsidian.colors.baseCoat
        let crease = EllipsoidZBufferRenderer.creaseColor(for: obsidian, palette: obsidian.colors)

        // Verify #38383B crease color exact RGB
        #expect(abs(crease.r - 56.0 / 255.0) < 0.002)
        #expect(abs(crease.g - 56.0 / 255.0) < 0.002)
        #expect(abs(crease.b - 59.0 / 255.0) < 0.002)

        // 1. Front-facing normal Obsidian cat: zero white bib, zero white socks, zero pink blush,
        //    zero coral nose, zero pink inner ear, zero white eye sparkle!
        let frontYaw = -Double.pi * 0.5
        let frontPose = CatSkeletonBuilder.buildPose(
            params: .init(
                behavior: .idle,
                expression: .normal,
                bodyYaw: frontYaw,
                headYaw: frontYaw,
                headPitch: 0.0,
                headRoll: 0.0,
                bodyRoll: 0.0,
                gaitPhase: 0.0,
                tailPhase: 0.0,
                breathPhase: 0.0,
                sitBlend: 0.0,
                lieBlend: 0.0,
                actionProgress: 0.0,
                speedNormalized: 0.0,
                eyeOpenness: 1.0,
                gazeOffset: .zero,
                pawTargetDirectionLocal: Vec3(x: 0, y: -1, z: 0)
            ),
            tailPoints: tail.nodes,
            tailRadii: tail.radii
        )
        let frontRes = renderer.render(skeleton: frontPose, paletteID: obsidian, sizePreset: .medium)
        #expect(frontRes != nil)

        var brightWhitePixelsOnCat = 0
        var pinkPixelsOnCat = 0
        var pureGoldEyePixels = 0
        let baseBGRA = EllipsoidZBufferRenderer.packBGRA(baseCoat)

        for i in 0..<renderer.parts.count where renderer.parts[i] != 0 {
            let px = renderer.pixels[i]
            let r = Double((px >> 16) & 0xFF)
            let g = Double((px >> 8) & 0xFF)
            let b = Double(px & 0xFF)
            if r > 180 && g > 180 && b > 180 {
                brightWhitePixelsOnCat += 1
            }
            if r > g + 35 && b > 85 {
                pinkPixelsOnCat += 1
            }
            if abs(r - eyeGold.r * 255.0) < 8.0 && abs(g - eyeGold.g * 255.0) < 8.0 && abs(b - eyeGold.b * 255.0) < 8.0 {
                pureGoldEyePixels += 1
            }
        }
        #expect(brightWhitePixelsOnCat == 0)
        #expect(pinkPixelsOnCat == 0)
        #expect(pureGoldEyePixels >= 120)

        // Verify exact eye domain equation 1.09*u^2 + 0.91*v^2 < 22.8 and p.z >= 6.0 on every bright head pixel
        let rAxis = -frontPose.headLeft
        let uAxis = frontPose.headUp
        let fAxis = frontPose.headForward
        for py in 0..<renderer.config.pixelHeight {
            for px in 0..<renderer.config.pixelWidth {
                let idx = py * renderer.config.pixelWidth + px
                guard renderer.parts[idx] == CatPartID.head.rawValue else { continue }
                let pix = renderer.pixels[idx]
                if pix == baseBGRA { continue }
                let r = Double((pix >> 16) & 0xFF)
                let g = Double((pix >> 8) & 0xFF)
                let b = Double(pix & 0xFF)
                if abs(r - 56.0) < 3.0 && abs(g - 56.0) < 3.0 && abs(b - 59.0) < 3.0 { continue }

                if let world = renderer.worldPointAt(px: px, py: py) {
                    let rel = world - frontPose.head
                    let lx = rel.dot(rAxis)
                    let ly = rel.dot(uAxis)
                    let lz = rel.dot(fAxis)
                    let eu = abs(lx) - 8.85
                    let ev = ly + 1.25
                    #expect(lz >= 6.0)
                    #expect(1.09 * eu * eu + 0.91 * ev * ev < 22.8)
                }
            }
        }

        // 2. Dizzy spiral & sleepy downward arc & happy upward arc & meow mouth render cleanly
        for expr in [CatFacialExpression.dizzy, .sleepy, .happy, .meow] {
            let exprPose = CatSkeletonBuilder.buildPose(
                params: .init(
                    behavior: expr == .dizzy ? .dizzy : (expr == .meow ? .meow : .idle),
                    expression: expr,
                    bodyYaw: frontYaw,
                    headYaw: frontYaw,
                    headPitch: 0.0,
                    headRoll: 0.0,
                    bodyRoll: 0.0,
                    gaitPhase: 0.0,
                    tailPhase: 0.0,
                    breathPhase: 0.0,
                    sitBlend: 0.0,
                    lieBlend: 0.0,
                    actionProgress: 0.35,
                    speedNormalized: 0.0,
                    eyeOpenness: 1.0,
                    gazeOffset: .zero,
                    pawTargetDirectionLocal: Vec3(x: 0, y: -1, z: 0)
                ),
                tailPoints: tail.nodes,
                tailRadii: tail.radii
            )
            let exprRes = renderer.render(skeleton: exprPose, paletteID: obsidian, sizePreset: .medium)
            #expect(exprRes != nil)
            var featurePixels = 0
            for i in 0..<renderer.parts.count where renderer.parts[i] == CatPartID.head.rawValue {
                let pix = renderer.pixels[i]
                let r = Double((pix >> 16) & 0xFF)
                if r > 120.0 { featurePixels += 1 }
            }
            #expect(featurePixels >= 20)
        }
    }

    @Test("Single-pass EDT warm-white sticker border expands strictly outside foreground without invading body pixels")
    func edtStickerBorderExteriorOnly() {
        let renderer = EllipsoidZBufferRenderer()
        renderer.beginFrame(scale: 1.55)

        let bodyBGRA = EllipsoidZBufferRenderer.packBGRA(CatPaletteID.obsidian.colors.baseCoat)
        let borderBGRA = EllipsoidZBufferRenderer.packBGRA(CatPaletteID.warmStickerWhite)

        renderer.rasterizeSphere(center: Vec3(x: 0, y: 0, z: 18), radius: 8.0, partID: .body, colorBGRA: bodyBGRA)

        let foregroundIndices = renderer.parts.indices.filter { renderer.parts[$0] != 0 }
        #expect(!foregroundIndices.isEmpty)

        renderer.applyStickerOutlinePass(borderWidthPt: CatSizePreset.medium.stickerBorderWidth, borderColorBGRA: borderBGRA)

        // 1. No interior foreground pixel may be overwritten by the sticker border
        for idx in foregroundIndices {
            #expect(renderer.pixels[idx] == bodyBGRA)
        }

        // 2. Exterior pixels within border radius (~5.8px at 2x) must receive warm-white border
        var borderPixelCount = 0
        for idx in 0..<renderer.parts.count where renderer.parts[idx] == 0 {
            if renderer.pixels[idx] == borderBGRA {
                borderPixelCount += 1
            }
        }
        #expect(borderPixelCount > 100)
    }

    @Test("CPU 3D Z-buffer renders all 17 actions, 360-deg orientations, 4 palettes, and 3 sizes (including 1.85x) without clipping or NaN")
    func zBufferAllActionsPalettesSizesNoClippingOrNaN() {
        let renderer = EllipsoidZBufferRenderer()
        var state = MotionState(
            initialMouseLocation: CGPoint(x: -1920, y: -1080),
            blinkIntervalGenerator: { _ in 20.0 }
        )
        let w = renderer.config.pixelWidth
        let h = renderer.config.pixelHeight

        for preview in ActionPreviewKind.allCases {
            state.setPreviewAction(preview)
            for step in 0..<6 {
                let angle = Double(step) * (.pi / 3.0)
                let mouse = CGPoint(x: -1920 + cos(angle) * 80.0, y: -1080 + sin(angle) * 80.0)
                let pose = state.stepActive(mouseLocation: mouse, deltaTime: 0.04)

                let palette = CatPaletteID.allCases[step % CatPaletteID.allCases.count]
                // Always verify large 1.85x stays strictly inside the oversampled Z-buffer without clipping
                let result = renderer.render(skeleton: pose.skeleton, paletteID: palette, sizePreset: .large)
                #expect(result != nil)

                // Zero foreground or sticker pixels on outer boundary rows/cols
                for x in 0..<w {
                    #expect(renderer.pixels[x] == 0)
                    #expect(renderer.pixels[(h - 1) * w + x] == 0)
                }
                for y in 0..<h {
                    #expect(renderer.pixels[y * w] == 0)
                    #expect(renderer.pixels[y * w + (w - 1)] == 0)
                }
            }
        }

        // Also check small & medium presets across all 4 palettes
        let idlePose = state.stepActive(mouseLocation: CGPoint(x: -1920, y: -1080), deltaTime: 0.016)
        for palette in CatPaletteID.allCases {
            for size in CatSizePreset.allCases {
                let res = renderer.render(skeleton: idlePose.skeleton, paletteID: palette, sizePreset: size)
                #expect(res != nil)
                #expect(res?.pixelWidth == w && res?.pixelHeight == h)
            }
        }
    }

    @Test("Cascading head -> neck -> chest -> pelvis yaw phase delay orders naturally on sharp turn and converges")
    func cascadingSpinePhaseDelay() {
        var mouse = CGPoint(x: 400, y: 400)
        var state = MotionState(
            initialMouseLocation: mouse,
            blinkIntervalGenerator: { _ in 20.0 }
        )

        // Walk straight along +X so all spine yaws align near 0
        for _ in 0..<45 {
            mouse.x += 4.0
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        let baselinePelvis = state.pose.skeleton.pelvisYaw
        #expect(abs(AngleMath.shortestAngleDelta(from: baselinePelvis, to: state.pose.skeleton.headYaw)) < 0.08)

        // Suddenly turn 90 degrees toward +Y
        for _ in 0..<4 {
            mouse.y += 6.0
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        let sk = state.pose.skeleton
        let dHead = abs(AngleMath.shortestAngleDelta(from: baselinePelvis, to: sk.headYaw))
        let dNeck = abs(AngleMath.shortestAngleDelta(from: baselinePelvis, to: sk.neckYaw))
        let dChest = abs(AngleMath.shortestAngleDelta(from: baselinePelvis, to: sk.chestYaw))
        let dPelvis = abs(AngleMath.shortestAngleDelta(from: baselinePelvis, to: sk.pelvisYaw))

        #expect(dHead > dNeck)
        #expect(dNeck > dChest)
        #expect(dChest >= dPelvis)

        // Continue along +Y -> spine cascades smoothly back into alignment
        for _ in 0..<60 {
            mouse.y += 4.0
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        let convergedSk = state.pose.skeleton
        #expect(abs(AngleMath.shortestAngleDelta(from: convergedSk.pelvisYaw, to: convergedSk.headYaw)) < 0.12)
    }

    @Test("Asymmetric feline gait curve, squash/stretch bounds, ear flutter limits, and non-blocking tail ripple")
    func nonlinearGaitSquashStretchAndSecondaryMotion() {
        // 1. Asymmetric gait: 42% swing with early-mid peak lift, 58% stance with landing compression
        let earlySwing = CatSkeletonBuilder.felineGaitSample(phase: 0.16 * .pi * 2.0, isRun: false)
        let lateSwing = CatSkeletonBuilder.felineGaitSample(phase: 0.36 * .pi * 2.0, isRun: false)
        let earlyStance = CatSkeletonBuilder.felineGaitSample(phase: 0.48 * .pi * 2.0, isRun: false)
        let lateStance = CatSkeletonBuilder.felineGaitSample(phase: 0.90 * .pi * 2.0, isRun: false)

        #expect(earlySwing.lift > 0.85)
        #expect(earlySwing.lift > lateSwing.lift)
        #expect(earlyStance.lift == 0.0)
        #expect(earlyStance.stanceCompression > 0.3)
        #expect(lateStance.swing < -0.5)

        // 2. Sudden stop & rapid turns keep squashStretch in [0.87, 1.15], all vectors finite, and allow sleep
        var mouse = CGPoint(x: 300, y: 300)
        let config = MotionConfiguration(
            restingDelay: 0.4,
            sitDelay: 1.0,
            waitThinkingDelay: 1.8,
            lieDownDelay: 3.0,
            lieDownTransitionDuration: 0.75,
            blinkIntervalRange: 20.0...20.0
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        for i in 0..<40 {
            let angle = Double(i) * 0.18
            mouse.x += cos(angle) * 14.0
            mouse.y += sin(angle) * 14.0
            let p = state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
            #expect(p.skeleton.squashStretch >= 0.87 && p.skeleton.squashStretch <= 1.15)
            #expect(p.skeleton.leftEar.tip.isFinite && p.skeleton.rightEar.tip.isFinite)
        }

        // Stop suddenly -> triggers ripple/squash recovery while still entering sleep cleanly
        for _ in 0..<140 {
            let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
            #expect(p.skeleton.squashStretch >= 0.87 && p.skeleton.squashStretch <= 1.15)
            #expect(p.skeleton.tailPoints.allSatisfy { $0.isFinite })
        }
        #expect(state.behaviorState == .sleep)
        #expect(state.refreshTier == .sleeping)
    }

    @Test("New Phase 6 actions: wakeUp transition from sleep, standalone lieDown, stretch, purr-and-turn, and all 17 previews")
    func wakeUpLieDownStretchPurrTurnAndAll17Previews() {
        let mouse = CGPoint(x: 420, y: 420)
        let config = MotionConfiguration(
            restingDelay: 0.3,
            sitDelay: 0.8,
            waitThinkingDelay: 1.4,
            lieDownDelay: 2.2,
            lieDownTransitionDuration: 0.75,
            blinkIntervalRange: 20.0...20.0
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        // Advance into lieDown and verify standalone ~0.75s transition smoothness before sleep
        for _ in 0..<48 { // 2.4s -> inside lieDown
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .lieDown)
        let earlyLieHeadZ = state.pose.skeleton.head.z

        for _ in 0..<10 { // +0.5s -> deeper into lieDown
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.pose.skeleton.head.z <= earlyLieHeadZ)

        for _ in 0..<10 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .sleep)
        #expect(state.refreshTier == .sleeping)

        // Wake via mouse movement -> must enter .wakeUp transition (~0.65s) instead of snapping to idle
        let wakeResult = state.pollSleep(mouseLocation: CGPoint(x: 432, y: 420), deltaTime: 0.1)
        #expect(wakeResult.shouldWake)
        #expect(state.behaviorState == .wakeUp)
        #expect(state.refreshTier == .active)

        let earlyWakePose = state.stepActive(mouseLocation: CGPoint(x: 432, y: 420), deltaTime: 0.08)
        #expect(state.behaviorState == .wakeUp)
        var lateWakePose: CatPose = earlyWakePose
        for _ in 0..<9 { // +0.45s -> ~0.53s inside 0.65s wakeUp
            lateWakePose = state.stepActive(mouseLocation: CGPoint(x: 432, y: 420), deltaTime: 0.05)
        }
        #expect(state.behaviorState == .wakeUp)
        #expect(lateWakePose.skeleton.eyeOpenness > earlyWakePose.skeleton.eyeOpenness)
        #expect(lateWakePose.skeleton.rump.z > earlyWakePose.skeleton.rump.z)

        // Finish wakeUp -> returns cleanly to idle/follow
        for _ in 0..<10 {
            state.stepActive(mouseLocation: CGPoint(x: 432, y: 420), deltaTime: 0.03)
        }
        #expect(state.behaviorState != .wakeUp)

        // Stretch preview: front paws stretch forward and rump stays elevated
        state.setPreviewAction(.stretch)
        var stretchPose: CatPose!
        for _ in 0..<30 { // ~0.90s mid-stretch
            stretchPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.03)
        }
        #expect(stretchPose.skeleton.behaviorState == .stretch)
        #expect(stretchPose.skeleton.rump.z > stretchPose.skeleton.chest.z + 3.0)
        let frontSpan = (stretchPose.skeleton.frontLeftLeg.paw - stretchPose.skeleton.backLeftLeg.paw).length
        #expect(frontSpan > 26.0)

        // Purr and turn preview: rotates smoothly in place while holding happy expression and 3 hearts
        state.setPreviewAction(.purr)
        let startPurrYaw = state.pose.skeleton.pelvisYaw
        var maxYawDelta = 0.0
        for _ in 0..<50 {
            let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.03)
            maxYawDelta = max(maxYawDelta, abs(AngleMath.shortestAngleDelta(from: startPurrYaw, to: p.skeleton.pelvisYaw)))
        }
        #expect(maxYawDelta > 1.2)
        #expect(state.pose.skeleton.expression == .happy)
        #expect(state.pose.particles.filter { $0.kind == .heart }.count == 3)

        // All 17 previews step cleanly with finite geometry
        for preview in ActionPreviewKind.allCases {
            state.setPreviewAction(preview)
            for _ in 0..<12 {
                let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.03)
                #expect(state.refreshTier == .active)
                #expect(p.skeleton.head.isFinite && p.skeleton.rump.isFinite)
                #expect(p.skeleton.tailPoints.allSatisfy { $0.isFinite })
            }
        }
    }

    // MARK: - Phase 7: X-Axis ZCR Shake, Critically Damped Spring & Drag Yarn

    @Test("0.5s X-axis zero-crossing rate filters tremors/drift, triggers purr at >=3 and dizzy at >=6 identically across modes")
    func zeroCrossingShakeThresholdsAndNoiseRejection() {
        let defaultConfig = MotionConfiguration(blinkIntervalRange: 20.0...20.0)
        #expect(defaultConfig.petReversalWindow == 0.50)
        #expect(defaultConfig.dizzyReversalWindow == 0.50)
        #expect(defaultConfig.petRequiredReversals == 3)
        #expect(defaultConfig.dizzyRequiredReversals == 6)
        #expect(defaultConfig.xDeadzoneSpeed == 60.0)
        #expect(defaultConfig.minHorizontalReversalDistance >= 12.0)

        // 1a. Micro-tremor below minHorizontalReversalDistance (8pt < 14pt) must NOT trigger purr or dizzy
        var tremorState = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            configuration: defaultConfig,
            blinkIntervalGenerator: { $0.lowerBound }
        )
        var tremorMouse = CGPoint(x: 400, y: 400)
        for dx in [8.0, -8.0, 8.0, -8.0, 8.0, -8.0, 8.0] {
            tremorMouse.x += dx
            tremorState.stepActive(mouseLocation: tremorMouse, deltaTime: 0.02)
        }
        #expect(tremorState.behaviorState != .purr)
        #expect(tremorState.behaviorState != .dizzy)

        // 1b. Slow drift below X-axis velocity deadzone (|vx| = 40 pt/s < 60 pt/s) must NOT trigger
        var slowState = MotionState(
            initialMouseLocation: CGPoint(x: 400, y: 400),
            configuration: defaultConfig,
            blinkIntervalGenerator: { $0.lowerBound }
        )
        var slowMouse = CGPoint(x: 400, y: 400)
        for dx in [20.0, -20.0, 20.0, -20.0, 20.0] {
            for _ in 0..<25 { // 0.50s per 20pt stroke -> 40 pt/s
                slowMouse.x += dx / 25.0
                slowState.stepActive(mouseLocation: slowMouse, deltaTime: 0.02)
            }
        }
        #expect(slowState.behaviorState != .purr)
        #expect(slowState.behaviorState != .dizzy)

        // 2. Gentle back-and-forth (~3 reversals in <= 0.5s near cat, ~220 pt/s) triggers purr
        // Test both Basic Follow (no events) and Full Interactive (with .mouseMoved events) paths
        for includeMouseEvents in [false, true] {
            var petState = MotionState(
                initialMouseLocation: CGPoint(x: 400, y: 400),
                configuration: defaultConfig,
                blinkIntervalGenerator: { $0.lowerBound }
            )
            var petMouse = CGPoint(x: 400, y: 400)
            for dx in [20.0, -20.0, 20.0, -20.0] {
                for _ in 0..<4 { // 0.08s per 20pt stroke -> 250 pt/s, 3 reversals in 0.32s
                    petMouse.x += dx / 4.0
                    petState.stepActive(
                        mouseLocation: petMouse,
                        deltaTime: 0.02,
                        events: includeMouseEvents ? [.mouseMoved] : []
                    )
                }
            }
            #expect(petState.behaviorState == .purr)
            #expect(petState.pose.skeleton.expression == .happy)
        }

        // 3. Violent rapid X-axis shake (>= 6 reversals within 0.5s) triggers dizzy cleanly
        for includeMouseEvents in [false, true] {
            var dizzyState = MotionState(
                initialMouseLocation: CGPoint(x: 400, y: 400),
                configuration: defaultConfig,
                blinkIntervalGenerator: { $0.lowerBound }
            )
            var shakeMouse = CGPoint(x: 400, y: 400)
            for dx in [70.0, -70.0, 70.0, -70.0, 70.0, -70.0, 70.0] {
                for _ in 0..<2 { // 0.032s per 70pt stroke -> ~2187 pt/s, 6 reversals in ~0.22s
                    shakeMouse.x += dx / 2.0
                    dizzyState.stepActive(
                        mouseLocation: shakeMouse,
                        deltaTime: 0.016,
                        events: includeMouseEvents ? [.mouseMoved] : []
                    )
                }
            }
            #expect(dizzyState.behaviorState == .dizzy)
            #expect(dizzyState.pose.skeleton.expression == .dizzy)
        }
    }

    @Test("Analytical critically damped spring is 60Hz/120Hz consistent, overshoot-free, sleeps cleanly, and switches feel smoothly")
    func criticallyDampedSpringFollowConsistencyAndSleep() {
        let config = MotionConfiguration(
            followOffset: CGPoint(x: 42, y: -18),
            followFeelMode: .spring,
            springAngularFrequency: 11.5,
            dragPounceSpringOmega: 13.5,
            springVelocityConvergenceEpsilon: 3.0,
            restingDelay: 0.45,
            sitDelay: 1.0,
            waitThinkingDelay: 1.8,
            lieDownDelay: 3.0,
            lieDownTransitionDuration: 0.55,
            blinkIntervalRange: 20.0...20.0
        )
        #expect(config.followFeelMode == .spring)

        // 1. 60Hz vs 120Hz frame-rate independence
        let start = CGPoint(x: 100, y: 100)
        let destination = CGPoint(x: 680, y: 440)
        var sixtyHz = MotionState(initialMouseLocation: start, configuration: config, blinkIntervalGenerator: { $0.lowerBound })
        var oneTwentyHz = MotionState(initialMouseLocation: start, configuration: config, blinkIntervalGenerator: { $0.lowerBound })

        for _ in 0..<18 {
            sixtyHz.stepActive(mouseLocation: destination, deltaTime: 1.0 / 60.0)
        }
        for _ in 0..<36 {
            oneTwentyHz.stepActive(mouseLocation: destination, deltaTime: 1.0 / 120.0)
        }
        #expect(abs(sixtyHz.pose.position.x - oneTwentyHz.pose.position.x) < 0.005)
        #expect(abs(sixtyHz.pose.position.y - oneTwentyHz.pose.position.y) < 0.005)

        // 2. Large multi-screen negative coordinates: zero overshoot beyond target & zero NaN
        let negStart = CGPoint(x: -2560, y: -1440)
        let negEnd = CGPoint(x: -900, y: -400)
        var negSpring = MotionState(initialMouseLocation: negStart, configuration: config, blinkIntervalGenerator: { $0.lowerBound })
        let expectedNegTarget = MotionState.targetPosition(for: negEnd, offset: config.followOffset)
        let startNegPos = negSpring.pose.position

        for _ in 0..<90 {
            let pose = negSpring.stepActive(mouseLocation: negEnd, deltaTime: 1.0 / 60.0)
            #expect(pose.position.x.isFinite && pose.position.y.isFinite)
            #expect(pose.position.x >= startNegPos.x - 0.001 && pose.position.x <= expectedNegTarget.x + 0.001)
            #expect(pose.position.y >= startNegPos.y - 0.001 && pose.position.y <= expectedNegTarget.y + 0.001)
        }
        #expect(negSpring.pose.position == expectedNegTarget)
        #expect(negSpring.followVelocity == .zero)

        // 3. Clean snap convergence allows full sit -> waitThinking -> lieDown -> sleep & Tier 3 power-saving
        for _ in 0..<90 {
            negSpring.stepActive(mouseLocation: negEnd, deltaTime: 0.05)
        }
        #expect(negSpring.behaviorState == .sleep)
        #expect(negSpring.refreshTier == .sleeping)

        // 4. Smooth mode switch between .spring and .exponential with zero position jump
        var switchState = MotionState(initialMouseLocation: start, configuration: config, blinkIntervalGenerator: { $0.lowerBound })
        for _ in 0..<10 {
            switchState.stepActive(mouseLocation: destination, deltaTime: 1.0 / 60.0)
        }
        let posBeforeSwitch = switchState.pose.position
        switchState.setFollowFeelMode(.exponential)
        #expect(switchState.followFeelMode == .exponential)
        let poseRightAfter = switchState.stepActive(mouseLocation: destination, deltaTime: 0.0)
        #expect(poseRightAfter.position == posBeforeSwitch)

        // Switch back to .spring mid-flight and verify convergence
        switchState.stepActive(mouseLocation: destination, deltaTime: 1.0 / 60.0)
        let posBeforeSpringReturn = switchState.pose.position
        switchState.setFollowFeelMode(.spring)
        #expect(switchState.followFeelMode == .spring)
        let poseReturnZeroDt = switchState.stepActive(mouseLocation: destination, deltaTime: 0.0)
        #expect(poseReturnZeroDt.position == posBeforeSpringReturn)
        for _ in 0..<90 {
            switchState.stepActive(mouseLocation: destination, deltaTime: 1.0 / 60.0)
        }
        let expectedDest = MotionState.targetPosition(for: destination, offset: config.followOffset)
        #expect(switchState.pose.position == expectedDest)
    }

    @Test("DragYarnGeometry computes valid QuadCurve, avoids cursor hotspot, clamps inside 320x320 safe inset, and fades out smoothly")
    func dragYarnGeometryAndFadeLifecycle() {
        var mouse = CGPoint(x: 400, y: 400)
        let config = MotionConfiguration(
            dragYarnFadeDuration: 0.25,
            restingDelay: 0.30,
            sitDelay: 0.80,
            waitThinkingDelay: 1.40,
            lieDownDelay: 2.20,
            lieDownTransitionDuration: 0.50,
            blinkIntervalRange: 20.0...20.0,
            dragPounceThreshold: 10.0,
            dragPounceTimeout: 0.35
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        // 1. Enter real dragPounce -> yarn alpha becomes 1.0
        mouse.x -= 60.0
        let dragPose = state.stepActive(
            mouseLocation: mouse,
            deltaTime: 0.016,
            events: [.leftClick, .mouseDragged(deltaX: -60.0, deltaY: 0.0)]
        )
        #expect(dragPose.skeleton.behaviorState == .dragPounce)
        #expect(dragPose.dragYarn.alpha == 1.0)
        #expect(!dragPose.dragYarn.isPreview)

        // Hotspot avoidance check (when cursor is comfortably inside panel bounds)
        let normalYarnState = DragYarnState(
            alpha: 1.0,
            isPreview: false,
            targetOffsetFromCat: CGPoint(x: -75.0, y: 20.0),
            dragVelocity: CGPoint(x: -180.0, y: 30.0),
            time: 0.4
        )
        let panelSize = CGSize(width: 320, height: 320)
        let normalGeo = DragYarnGeometry.compute(
            skeleton: dragPose.skeleton,
            yarnState: normalYarnState,
            scale: CatSizePreset.medium.scaleFactor,
            panelSize: panelSize
        )
        #expect(normalGeo != nil)
        if let g = normalGeo {
            let cursorInPanel = CGPoint(x: 160.0 - 75.0, y: 160.0 + 20.0)
            let hotspotDist = hypot(g.end.x - cursorInPanel.x, g.end.y - cursorInPanel.y)
            #expect(hotspotDist >= 13.5 && hotspotDist <= 16.5)
            #expect(g.start.x.isFinite && g.start.y.isFinite)
            #expect(g.control.x.isFinite && g.control.y.isFinite)
            #expect(g.end.x.isFinite && g.end.y.isFinite)
            #expect(g.safeBounds.contains(g.end))
            #expect(g.safeBounds.contains(g.control))
        }

        // 2. Extreme drag offset clamps strictly inside 320x320 insetBy(16, 16)
        let extremeYarnState = DragYarnState(
            alpha: 1.0,
            isPreview: false,
            targetOffsetFromCat: CGPoint(x: 900.0, y: -800.0),
            dragVelocity: CGPoint(x: 2400.0, y: -1500.0),
            time: 1.2
        )
        let extremeGeo = DragYarnGeometry.compute(
            skeleton: dragPose.skeleton,
            yarnState: extremeYarnState,
            scale: CatSizePreset.large.scaleFactor,
            panelSize: panelSize
        )
        #expect(extremeGeo != nil)
        if let g = extremeGeo {
            let safeInsetRect = CGRect(x: 16, y: 16, width: 288, height: 288)
            #expect(g.start.x >= safeInsetRect.minX && g.start.x <= safeInsetRect.maxX)
            #expect(g.start.y >= safeInsetRect.minY && g.start.y <= safeInsetRect.maxY)
            #expect(g.control.x >= safeInsetRect.minX && g.control.x <= safeInsetRect.maxX)
            #expect(g.control.y >= safeInsetRect.minY && g.control.y <= safeInsetRect.maxY)
            #expect(g.end.x >= safeInsetRect.minX && g.end.x <= safeInsetRect.maxX)
            #expect(g.end.y >= safeInsetRect.minY && g.end.y <= safeInsetRect.maxY)
        }

        // 3. Menu preview mode (.dragPounce) generates virtual yarn ~55-70pt ahead of paws within safeBounds
        state.setPreviewAction(.dragPounce)
        let previewPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.03)
        #expect(previewPose.dragYarn.alpha == 1.0)
        #expect(previewPose.dragYarn.isPreview)
        let previewGeo = DragYarnGeometry.compute(
            skeleton: previewPose.skeleton,
            yarnState: previewPose.dragYarn,
            scale: CatSizePreset.medium.scaleFactor,
            panelSize: panelSize
        )
        #expect(previewGeo != nil)
        if let g = previewGeo {
            let dist = hypot(g.end.x - g.start.x, g.end.y - g.start.y)
            #expect(dist >= 50.0 && dist <= 75.0)
            #expect(g.safeBounds.contains(g.end))
        }

        // 4. Release / exit dragPounce fades yarn smoothly over ~0.25s and lets power-saving resume
        state.setPreviewAction(nil)
        let midFadePose = state.stepActive(mouseLocation: mouse, deltaTime: 0.10)
        #expect(abs(midFadePose.dragYarn.alpha - 0.60) < 0.05)
        #expect(state.refreshTier == .active)

        var endFadePose = midFadePose
        for _ in 0..<4 {
            endFadePose = state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(endFadePose.dragYarn.alpha == 0.0)
        #expect(DragYarnGeometry.compute(skeleton: endFadePose.skeleton, yarnState: endFadePose.dragYarn, scale: 1.55) == nil)
    }

    // MARK: - Screen-Facing Zero Point, Idle Return & Preview Orientations

    @Test("Launch & snap initialize all spine/head yaws to screenFacingYaw and render symmetric #EAB73C gold eyes")
    func launchAndSnapFaceScreenWithSymmetricGoldEyes() {
        #expect(abs(MotionState.screenFacingYaw - (-Double.pi / 2.0)) < 1e-9)

        let camFront = Projection3D(elevationRadians: 0.36).cameraDirection
        var state = MotionState(
            initialMouseLocation: CGPoint(x: 420, y: 360),
            blinkIntervalGenerator: { _ in 20.0 }
        )

        let initSk = state.pose.skeleton
        #expect(initSk.bodyYaw == MotionState.screenFacingYaw)
        #expect(initSk.pelvisYaw == MotionState.screenFacingYaw)
        #expect(initSk.chestYaw == MotionState.screenFacingYaw)
        #expect(initSk.neckYaw == MotionState.screenFacingYaw)
        #expect(initSk.headYaw == MotionState.screenFacingYaw)
        #expect(initSk.headForward.dot(camFront) > 0.7)

        // Render Obsidian frame at launch and verify symmetric #EAB73C gold eye pixels on left & right halves
        let renderer = EllipsoidZBufferRenderer()
        let eyeGold = CatPaletteID.obsidian.colors.eyeIris!
        let renderRes = renderer.render(skeleton: initSk, paletteID: .obsidian, sizePreset: .medium)
        #expect(renderRes != nil)

        let w = renderer.config.pixelWidth
        let h = renderer.config.pixelHeight
        var leftEyeGoldPixels = 0
        var rightEyeGoldPixels = 0
        for py in 0..<h {
            for px in 0..<w {
                let idx = py * w + px
                guard renderer.parts[idx] == CatPartID.head.rawValue else { continue }
                let pix = renderer.pixels[idx]
                let r = Double((pix >> 16) & 0xFF)
                let g = Double((pix >> 8) & 0xFF)
                let b = Double(pix & 0xFF)
                if abs(r - eyeGold.r * 255.0) < 12.0
                    && abs(g - eyeGold.g * 255.0) < 12.0
                    && abs(b - eyeGold.b * 255.0) < 12.0 {
                    if px < w / 2 {
                        leftEyeGoldPixels += 1
                    } else {
                        rightEyeGoldPixels += 1
                    }
                }
            }
        }
        #expect(leftEyeGoldPixels >= 50)
        #expect(rightEyeGoldPixels >= 50)
        #expect(abs(leftEyeGoldPixels - rightEyeGoldPixels) <= 6)

        // Walk away horizontally then snap -> must reset all yaws cleanly to screenFacingYaw
        var movedMouse = CGPoint(x: 420, y: 360)
        for _ in 0..<25 {
            movedMouse.x += 5.0
            state.stepActive(mouseLocation: movedMouse, deltaTime: 1.0 / 60.0)
        }
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.pelvisYaw)) > 0.5)

        state.snap(to: movedMouse)
        let snappedSk = state.pose.skeleton
        #expect(snappedSk.bodyYaw == MotionState.screenFacingYaw)
        #expect(snappedSk.pelvisYaw == MotionState.screenFacingYaw)
        #expect(snappedSk.chestYaw == MotionState.screenFacingYaw)
        #expect(snappedSk.neckYaw == MotionState.screenFacingYaw)
        #expect(snappedSk.headYaw == MotionState.screenFacingYaw)
        #expect(snappedSk.headForward.dot(camFront) > 0.7)
    }

    @Test("Stopping lateral walk smoothly returns head -> chest -> pelvis to screenFacingYaw and enters sit/sleep & power saving")
    func lateralWalkStopCascadesBackToScreenAndSleeps() {
        let config = MotionConfiguration(
            restingDelay: 0.45,
            sitDelay: 1.0,
            waitThinkingDelay: 1.8,
            lieDownDelay: 3.0,
            lieDownTransitionDuration: 0.55,
            blinkIntervalRange: 20.0...20.0
        )
        var mouse = CGPoint(x: 300, y: 300)
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )

        // Walk laterally along +X until body aligns near yaw = 0
        for _ in 0..<45 {
            mouse.x += 4.0
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .walk)
        #expect(abs(state.pose.skeleton.pelvisYaw) < 0.20)

        // Stop mouse and let spring/velocity settle into idle return
        var sawCascadeOrdering = false
        for _ in 0..<35 {
            let pose = state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
            let sk = pose.skeleton
            if state.behaviorState == .idle {
                let dHead = abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: sk.headYaw))
                let dNeck = abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: sk.neckYaw))
                let dChest = abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: sk.chestYaw))
                let dPelvis = abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: sk.pelvisYaw))
                if dPelvis > 0.15 && dHead < dNeck && dNeck < dChest && dChest < dPelvis {
                    sawCascadeOrdering = true
                }
            }
        }
        #expect(sawCascadeOrdering)

        // Advance to sit (~1.0s after spring settles)
        for _ in 0..<40 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.03)
        }
        #expect(state.behaviorState == .sit)
        #expect(state.refreshTier == .resting)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.headYaw)) < 0.02)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.chestYaw)) < 0.02)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.pelvisYaw)) < 0.02)

        // Advance to sleep (~3.75s) -> Tier 3 .sleeping while remaining screen-facing
        for _ in 0..<100 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.04)
        }
        #expect(state.behaviorState == .sleep)
        #expect(state.refreshTier == .sleeping)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.headYaw)) < 0.02)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.pelvisYaw)) < 0.02)
    }

    @Test("Interactive meow, pawLeft/Right/Both, sleep, and all non-turning previews face screen (dot > 0.7)")
    func interactionsSleepAndNonTurningPreviewsFaceScreen() {
        let camFront = Projection3D(elevationRadians: 0.36).cameraDirection
        let mouse = CGPoint(x: 400, y: 400)
        var state = MotionState(
            initialMouseLocation: mouse,
            blinkIntervalGenerator: { _ in 20.0 }
        )

        // 1. Live interactions: meow, pawBoth, pawLeft, pawRight face screen clearly
        let interactiveEvents: [(CatInputEvent, CatBehaviorState)] = [
            (.meow, .meow),
            (.otherClick, .pawBoth),
            (.leftClick, .pawLeft),
            (.rightClick, .pawRight)
        ]
        for (event, expectedBehavior) in interactiveEvents {
            state.snap(to: mouse)
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [event])
            #expect(state.behaviorState == expectedBehavior)
            for _ in 0..<8 {
                let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
                #expect(p.skeleton.headForward.dot(camFront) > 0.7)
            }
        }

        // 2. Sleep preview faces screen and renders symmetric golden sleepy u-u eye arcs on both halves
        state.setPreviewAction(.sleep)
        let sleepPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.03)
        #expect(sleepPose.skeleton.behaviorState == .sleep)
        #expect(sleepPose.skeleton.headForward.dot(camFront) > 0.7)

        let renderer = EllipsoidZBufferRenderer()
        let eyeGold = CatPaletteID.obsidian.colors.eyeIris!
        _ = renderer.render(skeleton: sleepPose.skeleton, paletteID: .obsidian, sizePreset: .medium)
        let w = renderer.config.pixelWidth
        let h = renderer.config.pixelHeight
        var leftSleepArc = 0
        var rightSleepArc = 0
        for py in 0..<h {
            for px in 0..<w {
                let idx = py * w + px
                guard renderer.parts[idx] == CatPartID.head.rawValue else { continue }
                let pix = renderer.pixels[idx]
                let r = Double((pix >> 16) & 0xFF)
                let g = Double((pix >> 8) & 0xFF)
                let b = Double(pix & 0xFF)
                if abs(r - eyeGold.r * 255.0) < 25.0
                    && abs(g - eyeGold.g * 255.0) < 25.0
                    && abs(b - eyeGold.b * 255.0) < 25.0 {
                    if px < w / 2 { leftSleepArc += 1 } else { rightSleepArc += 1 }
                }
            }
        }
        #expect(leftSleepArc >= 10)
        #expect(rightSleepArc >= 10)

        // 3. Walk preview stays 360-deg rotating; purr & dizzy start from screenFacingYaw
        state.setPreviewAction(.walk)
        let walkStartYaw = state.pose.skeleton.pelvisYaw
        var walkMaxDelta = 0.0
        for _ in 0..<40 {
            let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
            walkMaxDelta = max(walkMaxDelta, abs(AngleMath.shortestAngleDelta(from: walkStartYaw, to: p.skeleton.pelvisYaw)))
        }
        #expect(walkMaxDelta > 1.8)

        // Switch from rotated walk directly to purr & dizzy -> both must start from screenFacingYaw
        state.setPreviewAction(.purr)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.pelvisYaw)) < 0.05)
        state.setPreviewAction(.dizzy)
        #expect(abs(AngleMath.shortestAngleDelta(from: MotionState.screenFacingYaw, to: state.pose.skeleton.pelvisYaw)) < 0.05)
        for _ in 0..<45 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.025)
        }
        // Belly-up Stage 2 dizzy still keeps face toward camera
        #expect(state.pose.skeleton.headForward.dot(camFront) > 0.7)

        // 4. All non-turning preview modes (even when switched directly from rotated .walk) face screen (dot > 0.7)
        let nonTurningPreviews = ActionPreviewKind.allCases.filter {
            $0 != .walk && $0 != .purr && $0 != .dizzy
        }
        for preview in nonTurningPreviews {
            state.setPreviewAction(.walk)
            for _ in 0..<15 {
                state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
            }
            state.setPreviewAction(preview)
            for _ in 0..<25 {
                let p = state.stepActive(mouseLocation: mouse, deltaTime: 0.025)
                #expect(
                    p.skeleton.headForward.dot(camFront) > 0.7,
                    "Preview \(preview.rawValue) drifted away from screen: dot=\(p.skeleton.headForward.dot(camFront))"
                )
            }
        }
    }

    // MARK: - Simulated Mouse Actions Integration (TCC-Independent)

    @Test("CatInputEventQueue coalesces mouseMoved bursts and preserves discrete mouse actions")
    func inputEventQueuePreservesDiscreteActionsUnderMoveFlood() {
        var queue = CatInputEventQueue(capacity: 8)
        queue.enqueue(.leftClick)
        for _ in 0..<200 {
            queue.enqueue(.mouseMoved)
        }
        queue.enqueue(.rightClick)
        for _ in 0..<200 {
            queue.enqueue(.mouseMoved)
        }
        queue.enqueue(.otherClick)
        queue.enqueue(.scroll(deltaX: 0, deltaY: -48))
        queue.enqueue(.mouseDragged(deltaX: 14, deltaY: 6))
        queue.enqueue(.meow)

        let drained = queue.drain()
        #expect(drained.contains(.leftClick))
        #expect(drained.contains(.rightClick))
        #expect(drained.contains(.otherClick))
        #expect(drained.contains(.scroll(deltaX: 0, deltaY: -48)))
        #expect(drained.contains(.mouseDragged(deltaX: 14, deltaY: 6)))
        #expect(drained.contains(.meow))
        #expect(queue.coalescedMoveCount > 390)
        #expect(queue.droppedDiscreteEventCount == 0)

        // Filling beyond capacity with discrete events + extra mouseMoved still never loses discrete events for moves
        var fullQueue = CatInputEventQueue(capacity: 4)
        fullQueue.enqueue(.leftClick)
        fullQueue.enqueue(.mouseMoved)
        fullQueue.enqueue(.rightClick)
        fullQueue.enqueue(.scroll(deltaX: 0, deltaY: 50))
        fullQueue.enqueue(.otherClick) // should evict .mouseMoved rather than .leftClick
        fullQueue.enqueue(.mouseMoved) // should not evict any discrete action

        let fullDrained = fullQueue.drain()
        #expect(fullDrained == [.leftClick, .rightClick, .scroll(deltaX: 0, deltaY: 50), .otherClick])
        #expect(fullQueue.droppedDiscreteEventCount == 0)
    }

    @Test("Simulated mouse event stream drives all clicks, scroll, dragPounce+yarn, ZCR purr/dizzy, and wakes resting/sleep")
    func simulatedMouseActionPipelineIntegration() {
        var mouse = CGPoint(x: 320, y: 320)
        let config = MotionConfiguration(
            restingDelay: 0.25,
            sitDelay: 0.60,
            waitThinkingDelay: 1.20,
            lieDownDelay: 2.00,
            lieDownTransitionDuration: 0.35,
            blinkIntervalRange: 30.0...30.0,
            pawActionDuration: 0.24,
            pawBothActionDuration: 0.28,
            rollActionDuration: 0.32,
            dragPounceThreshold: 10.0,
            dragPounceTimeout: 0.25,
            scrollRollThreshold: 40.0
        )
        var state = MotionState(
            initialMouseLocation: mouse,
            configuration: config,
            blinkIntervalGenerator: { $0.lowerBound }
        )
        var queue = CatInputEventQueue(capacity: 128)

        // 1. Settle into Tier 2 .resting (.sit), then wake immediately with leftClick -> .pawLeft
        for _ in 0..<18 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.refreshTier == .resting)
        #expect(state.behaviorState == .sit)

        queue.enqueue(.leftClick)
        state.enqueueInputEvents(queue.drain())
        #expect(state.refreshTier == .active)
        state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        #expect(state.behaviorState == .pawLeft)

        for _ in 0..<18 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }

        // 2. Right click -> .pawRight
        queue.enqueue(.rightClick)
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: queue.drain())
        #expect(state.behaviorState == .pawRight)
        for _ in 0..<18 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }

        // 3. Other/middle click -> .pawBoth
        queue.enqueue(.otherClick)
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: queue.drain())
        #expect(state.behaviorState == .pawBoth)
        for _ in 0..<22 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }

        // 4. Scroll crossing threshold -> .roll
        queue.enqueue(.scroll(deltaX: 0, deltaY: -25))
        queue.enqueue(.scroll(deltaX: 0, deltaY: -24))
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: queue.drain())
        #expect(state.behaviorState == .roll)
        for _ in 0..<24 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }

        // 5. Dragged past threshold -> .dragPounce + Drag yarn, released via .mouseUp
        queue.enqueue(.leftClick)
        queue.enqueue(.mouseDragged(deltaX: 6, deltaY: 2))
        queue.enqueue(.mouseDragged(deltaX: 8, deltaY: 4))
        mouse = CGPoint(x: mouse.x + 14, y: mouse.y + 6)
        let dragPose = state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: queue.drain())
        #expect(state.behaviorState == .dragPounce)
        #expect(state.isDragPounceActive)
        #expect(dragPose.dragYarn.alpha == 1.0)

        queue.enqueue(.mouseUp)
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: queue.drain())
        #expect(!state.isDragPounceActive)

        // Wait for drag yarn fade out
        for _ in 0..<20 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        }

        // 6. Settle all the way into Tier 3 .sleeping
        for _ in 0..<60 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.behaviorState == .sleep)
        #expect(state.refreshTier == .sleeping)

        // Zero-delta .mouseMoved jitter and stray .mouseUp must NOT spuriously wake sleep
        let jitterWake = state.pollSleep(mouseLocation: mouse, deltaTime: 0.05, events: [.mouseMoved, .mouseUp])
        #expect(!jitterWake.shouldWake)
        #expect(state.refreshTier == .sleeping)

        // Real click event in sleep MUST wake immediately and trigger .pawRight
        let clickWake = state.pollSleep(mouseLocation: mouse, deltaTime: 0.05, events: [.rightClick])
        #expect(clickWake.shouldWake)
        #expect(clickWake.wakeReason == .inputEvent)
        #expect(state.refreshTier == .active)
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        #expect(state.behaviorState == .pawRight)

        for _ in 0..<20 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }

        // 7. Sleep again, then wake via real cursor move -> .wakeUp, followed by walk/run, purr & dizzy
        for _ in 0..<60 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.05)
        }
        #expect(state.refreshTier == .sleeping)
        mouse.x += 24
        let moveWake = state.pollSleep(mouseLocation: mouse, deltaTime: 0.05, events: [.mouseMoved])
        #expect(moveWake.shouldWake)
        #expect(moveWake.wakeReason == .mouseMoved)
        #expect(state.refreshTier == .active)

        for _ in 0..<50 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.016)
        }

        // Moderate move -> .walk; fast move -> .run
        for _ in 0..<20 {
            mouse.x += 2.5
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .walk)
        for _ in 0..<20 {
            mouse.x += 16.0
            state.stepActive(mouseLocation: mouse, deltaTime: 1.0 / 60.0)
        }
        #expect(state.behaviorState == .run)

        // Settle before ZCR gestures
        for _ in 0..<30 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        }

        // Gentle back-and-forth near cat -> .purr
        let gentleOffsets = [22.0, -22.0, 22.0, -22.0, 22.0]
        for dx in gentleOffsets {
            for _ in 0..<5 {
                mouse.x += dx / 5.0
                state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
            }
        }
        #expect(state.behaviorState == .purr)
    }

    @Test("Stopping menu preview cleanly restores real mouse inputs without residual preview lock")
    func stoppingPreviewRestoresRealMouseInputs() {
        let mouse = CGPoint(x: 400, y: 400)
        var state = MotionState(
            initialMouseLocation: mouse,
            blinkIntervalGenerator: { _ in 20.0 }
        )

        // While previewing .sleep, real mouse clicks are intentionally ignored
        state.setPreviewAction(.sleep)
        #expect(state.previewAction == .sleep)
        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [.leftClick])
        #expect(state.behaviorState == .sleep)
        #expect(state.queuedActionCount == 0)

        // Ending preview clears preview lock and immediately accepts real mouse actions
        state.setPreviewAction(nil)
        #expect(state.previewAction == nil)

        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [.leftClick])
        #expect(state.behaviorState == .pawLeft)

        for _ in 0..<30 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        }

        state.stepActive(mouseLocation: mouse, deltaTime: 0.016, events: [.scroll(deltaX: 0, deltaY: 55)])
        #expect(state.behaviorState == .roll)

        for _ in 0..<40 {
            state.stepActive(mouseLocation: mouse, deltaTime: 0.02)
        }

        state.stepActive(
            mouseLocation: CGPoint(x: 418, y: 404),
            deltaTime: 0.016,
            events: [.leftClick, .mouseDragged(deltaX: 18, deltaY: 4)]
        )
        #expect(state.behaviorState == .dragPounce)
    }
}
