import SwiftUI
import XCTest
@testable import Vibeduck

/// Pins the Phase A animation kit: what each pose changes, what Reduce Motion
/// falls back to, which shipped duck paths it draws, and when the stage is
/// allowed to run frames at all.
final class DuckStageTests: XCTestCase {

    private let allStates = DuckState.allCases

    // MARK: - Pose mapping, agent look

    /// The agent look wears the fedora in every state and carries the narrowed
    /// eye, with the per-state transforms from the brief.
    func testAgentPresetPerState() {
        for state in allStates {
            let pose = DuckPose.preset(state, hat: true)
            XCTAssertEqual(pose.hatOpacity, 1, "\(state) must wear the hat in agent look")
            XCTAssertEqual(pose.hatScaleX, 1, accuracy: 1e-9)
            XCTAssertEqual(pose.hatScaleY, 1, accuracy: 1e-9)
        }

        let idle = DuckPose.preset(.idle, hat: true)
        XCTAssertEqual(idle.lean, 0)
        XCTAssertEqual(idle.bodyRotation, 0)
        XCTAssertEqual(idle.bodyScaleX, 1)
        XCTAssertEqual(idle.bodyScaleY, 1)
        XCTAssertEqual(idle.eyeScaleY, 1)
        XCTAssertEqual(idle.slyEye, 1)
        XCTAssertEqual(idle.hatOffsetY, 0)
        XCTAssertEqual(idle.brimRotation, 0)

        let working = DuckPose.preset(.working, hat: true)
        XCTAssertEqual(working.lean, 4)
        XCTAssertEqual(working.bodyRotation, 1.5, accuracy: 1e-9)
        XCTAssertEqual(working.eyeScaleY, 1.05, accuracy: 1e-9)
        XCTAssertEqual(working.hatOffsetY, 4)
        XCTAssertEqual(working.slyEye, 1)

        let success = DuckPose.preset(.success, hat: true)
        XCTAssertEqual(success.offsetY, -2)
        XCTAssertEqual(success.brimRotation, -5)
        XCTAssertEqual(success.eyeScaleY, 1.08, accuracy: 1e-9)
        XCTAssertEqual(success.slyEye, 1)

        let fail = DuckPose.preset(.fail, hat: true)
        XCTAssertEqual(fail.lean, -3)
        XCTAssertEqual(fail.bodyRotation, -3)
        XCTAssertEqual(fail.bodyScaleX, 1.04, accuracy: 1e-9)
        XCTAssertEqual(fail.bodyScaleY, 0.94, accuracy: 1e-9)
        XCTAssertEqual(fail.eyeScaleY, 0.55, accuracy: 1e-9)
        XCTAssertEqual(fail.hatOffsetY, 14)
        XCTAssertEqual(fail.brimRotation, 14)
        XCTAssertEqual(fail.hatRotation, -6)
        XCTAssertEqual(fail.slyEye, 0.65, accuracy: 1e-9)

        let sleeping = DuckPose.preset(.sleeping, hat: true)
        XCTAssertEqual(sleeping.lean, -2)
        XCTAssertEqual(sleeping.bodyScaleX, 1.03, accuracy: 1e-9)
        XCTAssertEqual(sleeping.bodyScaleY, 0.96, accuracy: 1e-9)
        XCTAssertEqual(sleeping.eyeScaleY, 0.12, accuracy: 1e-9)
        XCTAssertEqual(sleeping.slyEye, 0, "a shut eye hides the narrowed one too")
        XCTAssertEqual(sleeping.hatOffsetY, 10)
        XCTAssertEqual(sleeping.brimRotation, 8)

        let sneaking = DuckPose.preset(.sneaking, hat: true)
        XCTAssertEqual(sneaking.lean, 8)
        XCTAssertEqual(sneaking.bodyScaleX, 1.06, accuracy: 1e-9)
        XCTAssertEqual(sneaking.bodyScaleY, 0.90, accuracy: 1e-9)
        XCTAssertEqual(sneaking.eyeScaleY, 1)
        XCTAssertEqual(sneaking.slyEye, 1)
        XCTAssertEqual(sneaking.hatOffsetY, 12)
        XCTAssertEqual(sneaking.brimRotation, 6)
    }

    /// Six states must read as six different poses, not one pose with six names.
    func testEveryAgentPresetIsDistinct() {
        let poses = allStates.map { DuckPose.preset($0, hat: true) }
        for i in poses.indices {
            for j in poses.indices where j > i {
                XCTAssertNotEqual(poses[i], poses[j],
                                  "\(allStates[i]) and \(allStates[j]) draw the same pose")
            }
        }
    }

    // MARK: - Pose mapping, standard look

    /// The standard look never wears the fedora and never narrows the eye; a
    /// crouch squeezes the round eye instead.
    func testStandardPresetWearsNoHatAndKeepsTheRoundEye() {
        for state in allStates {
            let pose = DuckPose.preset(state, hat: false)
            XCTAssertEqual(pose.hatOpacity, 0, "\(state) must not wear the hat in standard look")
            XCTAssertEqual(pose.hatOffsetY, -320, "the unworn hat keeps its rest lift")
            XCTAssertEqual(pose.slyEye, 0, "\(state) must keep the round eye in standard look")
        }
        XCTAssertEqual(DuckPose.preset(.sneaking, hat: false).eyeScaleY, 0.45, accuracy: 1e-9)
        XCTAssertEqual(DuckPose.preset(.sleeping, hat: false).eyeScaleY, 0.12, accuracy: 1e-9)
    }

    // MARK: - Reduce Motion

    /// Reduce Motion keeps the element (folded body, shut eye, worn hat) but
    /// removes every transform that would move: lean, body rotation, brim tip
    /// and hat rotation all sit at zero.
    func testReduceMotionHoldsEveryTransformAtRest() {
        for state in allStates {
            let pose = DuckPose.preset(state, hat: true, reduceMotion: true)
            XCTAssertEqual(pose.lean, 0, "\(state) must not lean under Reduce Motion")
            XCTAssertEqual(pose.bodyRotation, 0, "\(state) must not rotate under Reduce Motion")
            XCTAssertEqual(pose.brimRotation, 0, "\(state) must not tip the brim under Reduce Motion")
            XCTAssertEqual(pose.hatRotation, 0, "\(state) must not rotate the hat under Reduce Motion")
        }

        let fail = DuckPose.preset(.fail, hat: true, reduceMotion: true)
        XCTAssertEqual(fail.eyeScaleY, 0.6, accuracy: 1e-9)
        XCTAssertEqual(fail.hatOffsetY, 10)
        XCTAssertEqual(fail.bodyScaleY, 0.94, accuracy: 1e-9,
                       "the folded body is the pose, not movement")

        let success = DuckPose.preset(.success, hat: true, reduceMotion: true)
        XCTAssertEqual(success.offsetY, 0, "no hop under Reduce Motion")
    }

    // MARK: - The arming moment

    /// The fedora arms from the mark's unworn rest onto the head: the preset
    /// lands it at the worn spot, and the geometry that orients it is the
    /// shipped one (10 degree forward tilt, head-apex pivots).
    func testArmingStartsUnwornAndLandsOnThePreset() {
        let unworn = DuckPose()
        XCTAssertEqual(unworn.hatOffsetY, -320, "the arming starts this far above the head")
        XCTAssertEqual(unworn.hatOpacity, 0)
        XCTAssertEqual(unworn.hatRotation, -16)

        XCTAssertEqual(DuckPose.preset(.idle, hat: true).hatOffsetY, 0)
        XCTAssertEqual(DuckPose.preset(.idle, hat: true).hatOpacity, 1)

        XCTAssertEqual(DuckGeometry.hatTilt, 10)
        XCTAssertEqual(DuckGeometry.hatPivot.x, 505 / 768, accuracy: 1e-9)
        XCTAssertEqual(DuckGeometry.hatPivot.y, 215 / 768, accuracy: 1e-9)
        XCTAssertEqual(DuckGeometry.brimPivot.x, 507 / 768, accuracy: 1e-9)
        XCTAssertEqual(DuckGeometry.brimPivot.y, 215 / 768, accuracy: 1e-9)
    }

    // MARK: - Props

    func testStatesPickTheModeProp() {
        XCTAssertEqual(DuckState.idle.suggestedProp(agent: true), DuckProp.none)
        XCTAssertEqual(DuckState.idle.suggestedProp(agent: false), DuckProp.none)
        XCTAssertEqual(DuckState.working.suggestedProp(agent: true), DuckProp.crate)
        XCTAssertEqual(DuckState.working.suggestedProp(agent: false), DuckProp.puzzle)
        XCTAssertEqual(DuckState.success.suggestedProp(agent: true), DuckProp.none)
        XCTAssertEqual(DuckState.fail.suggestedProp(agent: true), DuckProp.badgeAlert)
        XCTAssertEqual(DuckState.sleeping.suggestedProp(agent: true), DuckProp.zzz)
        XCTAssertEqual(DuckState.sneaking.suggestedProp(agent: true), DuckProp.crate)
    }

    // MARK: - Loops and one-shots

    func testLoopsAndOneShotLengths() {
        XCTAssertEqual(Set(allStates.filter(\.loops)),
                       Set([DuckState.working, .sleeping, .sneaking]))
        XCTAssertEqual(DuckState.success.oneShotDuration, 0.65)
        XCTAssertEqual(DuckState.fail.oneShotDuration, 0.45)
        XCTAssertNil(DuckState.idle.oneShotDuration)
        XCTAssertNil(DuckState.working.oneShotDuration)
        XCTAssertNil(DuckState.sleeping.oneShotDuration)
        XCTAssertNil(DuckState.sneaking.oneShotDuration)
    }

    func testEveryStateSettlesOnATokenAndFadesUnderReduceMotion() {
        XCTAssertEqual(DuckState.success.settleAnimation(reduceMotion: false), Theme.Motion.bouncy)
        XCTAssertEqual(DuckState.fail.settleAnimation(reduceMotion: false), Theme.Motion.snappy)
        for state in allStates {
            XCTAssertEqual(state.settleAnimation(reduceMotion: true), Theme.Motion.fade,
                           "\(state) must cross-fade under Reduce Motion")
        }
    }

    func testTheStageCyclesMatchTheBrief() {
        XCTAssertEqual(DuckStageTiming.cycle(.working), 1.2)
        XCTAssertEqual(DuckStageTiming.cycle(.sleeping), 3.2)
        XCTAssertEqual(DuckStageTiming.cycle(.sneaking), 0.4)
        XCTAssertEqual(DuckStageTiming.cycle(.idle), 6.0)
        XCTAssertEqual(DuckStageTiming.sleepBreath, 3.2)
        XCTAssertEqual(DuckStageTiming.sneakingStride, 0.4)
        XCTAssertEqual(DuckStageTiming.blinkEvery, 6.0)
        XCTAssertEqual(DuckStageTiming.blinkClosed, 0.06)
    }

    // MARK: - Gating

    /// No frames when the stage is hidden, inactive, reduced, or showing a
    /// one-shot state: the timeline must be paused in each case.
    func testHiddenInactiveOrReducedStageNeverRunsFrames() {
        XCTAssertFalse(DuckStageTiming.timelinePaused(state: .working, visible: true, active: true,
                                                      reduceMotion: false, progress: nil))
        XCTAssertTrue(DuckStageTiming.timelinePaused(state: .working, visible: false, active: true,
                                                     reduceMotion: false, progress: nil),
                      "a hidden window must pause the loop")
        XCTAssertTrue(DuckStageTiming.timelinePaused(state: .working, visible: true, active: false,
                                                     reduceMotion: false, progress: nil),
                      "a covered or closed stage must pause the loop")
        XCTAssertTrue(DuckStageTiming.timelinePaused(state: .working, visible: true, active: true,
                                                     reduceMotion: true, progress: nil),
                      "Reduce Motion must pause the loop")
        for state in [DuckState.idle, .success, .fail] {
            XCTAssertTrue(DuckStageTiming.timelinePaused(state: state, visible: true, active: true,
                                                         reduceMotion: false, progress: nil),
                          "\(state) has no loop to run")
        }
        for state in [DuckState.sleeping, .sneaking] {
            XCTAssertFalse(DuckStageTiming.timelinePaused(state: state, visible: true, active: true,
                                                          reduceMotion: false, progress: nil))
        }
    }

    /// A sneaking duck that follows a progress moves only when the progress
    /// does: it never runs a loop of its own.
    func testProgressBoundSneakDoesNotLoop() {
        XCTAssertFalse(DuckStageTiming.runsLoop(state: .sneaking, progress: 0.4))
        XCTAssertTrue(DuckStageTiming.timelinePaused(state: .sneaking, visible: true, active: true,
                                                     reduceMotion: false, progress: 0.4))
        XCTAssertTrue(DuckStageTiming.runsLoop(state: .sneaking, progress: nil))
    }

    /// The idle blink runs on a visible, active, motion-allowed idle stage only.
    func testBlinkRunsOnlyOnAVisibleIdleStage() {
        XCTAssertTrue(DuckStageTiming.blinkRuns(state: .idle, visible: true, active: true,
                                                reduceMotion: false))
        XCTAssertFalse(DuckStageTiming.blinkRuns(state: .idle, visible: false, active: true,
                                                 reduceMotion: false))
        XCTAssertFalse(DuckStageTiming.blinkRuns(state: .idle, visible: true, active: false,
                                                 reduceMotion: false))
        XCTAssertFalse(DuckStageTiming.blinkRuns(state: .idle, visible: true, active: true,
                                                 reduceMotion: true))
        XCTAssertFalse(DuckStageTiming.blinkRuns(state: .success, visible: true, active: true,
                                                 reduceMotion: false))
    }

    // MARK: - Path provenance

    /// Every layer the stage draws is one of the shipped shapes, whose path is
    /// exactly the SVG data `DuckPaths` holds. No pose invents a path.
    func testStageShapesAreTheShippedPaths() {
        let rect = CGRect(x: 0, y: 0, width: DuckGeometry.canvas, height: DuckGeometry.canvas)
        XCTAssertEqual(DuckBodyShape().path(in: rect), DuckPaths.scaled(DuckPaths.body, to: rect))
        XCTAssertEqual(DuckEyeShape().path(in: rect).boundingRect,
                       DuckPaths.scaled(Path(ellipseIn: CGRect(x: 471.6, y: 265.4,
                                                               width: 57.2, height: 57.2)),
                                        to: rect).boundingRect)
        XCTAssertEqual(DuckSlyEyeShape().path(in: rect), DuckPaths.scaled(DuckPaths.slyEye, to: rect))
        XCTAssertEqual(DuckCrownShape().path(in: rect), DuckPaths.scaled(DuckPaths.crown, to: rect))
        XCTAssertEqual(DuckBandShape().path(in: rect), DuckPaths.scaled(DuckPaths.band, to: rect))
        XCTAssertEqual(DuckBrimShape().path(in: rect), DuckPaths.scaled(DuckPaths.brim, to: rect))
        XCTAssertEqual(DuckGeometry.canvas, 768)
    }

    /// A pose is a transform of the shipped layers, so the kit's two new files
    /// may not declare a shape or parse SVG of their own.
    func testTheKitAddsNoPathsOfItsOwn() throws {
        for file in ["Sources/Features/AgentMode/DuckStage.swift",
                     "Sources/Features/AgentMode/DuckStageView.swift",
                     "Sources/Features/AgentMode/DuckStageDemo.swift"] {
            let text = try sourceText(file)
            XCTAssertFalse(text.contains(": Shape"), "\(file) must not declare a new Shape")
            XCTAssertFalse(text.contains("SVGPath.path("), "\(file) must not parse its own path")
            XCTAssertFalse(text.contains("Path {"), "\(file) must not hand-draw a Path")
        }
        let stage = try sourceText("Sources/Features/AgentMode/DuckStageView.swift")
        XCTAssertTrue(stage.contains("DuckArt(pose:"), "the stage must render the shipped art")
        XCTAssertTrue(stage.contains("DuckPose.preset("), "the stage must move the preset")
    }

    // MARK: - Performance and accessibility guard

    /// The stage must read the window's visibility, pause its timeline, and stay
    /// out of VoiceOver and the hit-test path.
    func testStageGatesOnVisibilityAndHidesItself() throws {
        let stage = try sourceText("Sources/Features/AgentMode/DuckStageView.swift")
        XCTAssertTrue(stage.contains("WindowVisibilityReader"))
        XCTAssertTrue(stage.contains("TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: paused)"))
        XCTAssertTrue(stage.contains(".accessibilityHidden(true)"))
        XCTAssertTrue(stage.contains(".allowsHitTesting(false)"))
        XCTAssertTrue(stage.contains("DuckStageTiming.timelinePaused"))
    }

    // MARK: - Helpers

    private func sourceText(_ relativePath: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }
}
