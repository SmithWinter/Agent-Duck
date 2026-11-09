import Combine
import XCTest
@testable import Vibeduck

@MainActor
final class MenuBarIconStateTests: XCTestCase {
    /// The publishers the state reads, driven directly by each test.
    private final class Sources {
        let mode = CurrentValueSubject<AppMode, Never>(.standard)
        let needsAttention = CurrentValueSubject<Bool, Never>(false)
        let updateAvailable = CurrentValueSubject<Bool, Never>(false)
        let working = CurrentValueSubject<Bool, Never>(false)
        let reduceMotion = CurrentValueSubject<Bool, Never>(false)
    }

    private func makeState(_ sources: Sources, pulseInterval: TimeInterval = 0.6) -> MenuBarIconState {
        MenuBarIconState(
            mode: sources.mode.eraseToAnyPublisher(),
            needsAttention: sources.needsAttention.eraseToAnyPublisher(),
            updateAvailable: sources.updateAvailable.eraseToAnyPublisher(),
            working: sources.working.eraseToAnyPublisher(),
            reduceMotion: sources.reduceMotion.eraseToAnyPublisher(),
            pulseInterval: pulseInterval
        )
    }

    private func look(_ mode: AppMode, _ badge: MenuBarMark.Badge, dimmed: Bool = false) -> MenuBarMark.Look {
        MenuBarMark.Look(mode: mode, badge: badge, dimmed: dimmed)
    }

    // MARK: - Key mapping

    func testLookMapsEachCombinationToItsBadgeAndPulse() {
        let cases: [(name: String, mode: AppMode, attention: Bool, update: Bool, pulsing: Bool, dimmed: Bool, expected: MenuBarMark.Look)] = [
            ("standard, idle", .standard, false, false, false, false, look(.standard, .none)),
            ("agent, idle", .agent, false, false, false, false, look(.agent, .none)),
            ("standard, attention", .standard, true, false, false, false, look(.standard, .attention)),
            ("agent, attention", .agent, true, false, false, false, look(.agent, .attention)),
            ("standard, update", .standard, false, true, false, false, look(.standard, .update)),
            ("agent, update", .agent, false, true, false, false, look(.agent, .update)),
            ("attention beats update", .standard, true, true, false, false, look(.standard, .attention)),
            ("update hidden while pulsing", .standard, false, true, true, false, look(.standard, .none)),
            ("pulse low phase", .agent, false, false, true, true, look(.agent, .none, dimmed: true)),
            ("pulse high phase", .agent, true, false, true, false, look(.agent, .attention)),
            ("dimmed ignored when not pulsing", .standard, true, false, false, true, look(.standard, .attention)),
        ]
        for testCase in cases {
            let result = MenuBarIconState.look(
                mode: testCase.mode,
                needsAttention: testCase.attention,
                updateAvailable: testCase.update,
                pulsing: testCase.pulsing,
                dimmed: testCase.dimmed
            )
            XCTAssertEqual(result, testCase.expected, testCase.name)
        }
    }

    func testStateFollowsEachSource() {
        let sources = Sources()
        let state = makeState(sources)
        XCTAssertEqual(state.look, look(.standard, .none))

        sources.mode.send(.agent)
        XCTAssertEqual(state.look, look(.agent, .none))

        sources.needsAttention.send(true)
        XCTAssertEqual(state.look, look(.agent, .attention))

        sources.needsAttention.send(false)
        sources.updateAvailable.send(true)
        XCTAssertEqual(state.look, look(.agent, .update))

        sources.working.send(true)
        XCTAssertEqual(state.look, look(.agent, .none), "the update dot yields while the mark breathes")

        sources.reduceMotion.send(true)
        XCTAssertEqual(state.look, look(.agent, .update), "Reduce Motion holds the mark still and restores the dot")
    }

    // MARK: - Republishing

    func testRepeatedIdenticalInputsPublishOnce() {
        let sources = Sources()
        let state = makeState(sources)
        var published: [MenuBarMark.Look] = []
        let cancellable = state.$look.sink { published.append($0) }

        sources.needsAttention.send(true)
        sources.needsAttention.send(true)
        sources.needsAttention.send(true)
        sources.mode.send(.standard)
        sources.updateAvailable.send(false)
        sources.working.send(false)
        sources.reduceMotion.send(false)

        XCTAssertEqual(published, [look(.standard, .none), look(.standard, .attention)],
                       "only the first change to a new look is published")
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - Pulse timer

    func testPulseRunsOnlyWhileWorkingWithReduceMotionOff() {
        let sources = Sources()
        let state = makeState(sources)
        XCTAssertFalse(state.isPulsing)

        sources.working.send(true)
        XCTAssertTrue(state.isPulsing)

        sources.reduceMotion.send(true)
        XCTAssertFalse(state.isPulsing, "Reduce Motion stops the pulse while work continues")
        XCTAssertFalse(state.look.dimmed)

        sources.reduceMotion.send(false)
        XCTAssertTrue(state.isPulsing)

        sources.working.send(false)
        XCTAssertFalse(state.isPulsing)
        XCTAssertFalse(state.look.dimmed)
    }

    func testPulseAlternatesBetweenFullAndDimmedImages() {
        let sources = Sources()
        let state = makeState(sources, pulseInterval: 0.01)
        let full = look(.standard, .none)
        let dimmed = look(.standard, .none, dimmed: true)

        let sawDimmed = expectation(description: "pulse reaches the low phase")
        let cancellable = state.$look.sink { value in
            if value == dimmed { sawDimmed.fulfill() }
        }
        sources.working.send(true)
        wait(for: [sawDimmed], timeout: 2)

        XCTAssertNotIdentical(MenuBarMark.image(for: full), MenuBarMark.image(for: dimmed))

        var seenAfterStop: [MenuBarMark.Look] = []
        let afterStop = state.$look.sink { seenAfterStop.append($0) }
        sources.working.send(false)
        XCTAssertFalse(state.isPulsing)
        XCTAssertEqual(state.look, full)

        seenAfterStop.removeAll()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        XCTAssertTrue(seenAfterStop.isEmpty, "no pulse ticks after work ends")

        withExtendedLifetime(cancellable) {}
        withExtendedLifetime(afterStop) {}
    }

    // MARK: - Cached images

    func testImagesAreTheSameInstancePerLook() {
        let sources = Sources()
        let state = makeState(sources)
        sources.needsAttention.send(true)
        let first = state.image
        let second = state.image
        XCTAssertIdentical(first, second)

        for mode in [AppMode.standard, .agent] {
            for badge in MenuBarMark.Badge.allCases {
                for dimmed in [false, true] {
                    let look = look(mode, badge, dimmed: dimmed)
                    XCTAssertIdentical(MenuBarMark.image(for: look), MenuBarMark.image(for: look))
                }
            }
        }
    }

    func testTemplateFlagFollowsBadge() {
        XCTAssertTrue(MenuBarMark.image(for: look(.standard, .none)).isTemplate,
                      "the plain mark stays a template so the system tints it")
        XCTAssertFalse(MenuBarMark.image(for: look(.standard, .attention)).isTemplate,
                       "a colored dot cannot be a template")
        XCTAssertFalse(MenuBarMark.image(for: look(.agent, .update)).isTemplate)
        XCTAssertTrue(MenuBarMark.image(for: look(.agent, .none, dimmed: true)).isTemplate)
    }
}
