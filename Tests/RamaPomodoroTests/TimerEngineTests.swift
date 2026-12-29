import XCTest
@testable import RamaPomodoro

final class TimerEngineTests: XCTestCase {
    private func fast() -> TimerSettings {
        var s = TimerSettings()
        s.workMinutes = 1; s.shortBreakMinutes = 1; s.longBreakMinutes = 2; s.longBreakInterval = 2
        return s
    }

    private func runPhase(_ e: inout TimerEngine) -> Transition? {
        e.start()
        let total = e.snapshot.totalSecs
        var last: Transition?
        for _ in 0..<total { last = e.advanceTime(by: 1) }
        return last
    }

    func testIdleTimerDoesNotTick() {
        var e = TimerEngine(settings: fast())
        XCTAssertNil(e.advanceTime(by: 1))
        XCTAssertEqual(e.snapshot.remainingSecs, 60)
    }

    func testPauseStopsTicking() {
        var e = TimerEngine(settings: fast())
        e.start()
        _ = e.advanceTime(by: 1)
        e.pause()
        XCTAssertNil(e.advanceTime(by: 1))
        XCTAssertEqual(e.snapshot.remainingSecs, 59)
    }

    func testFocusThenShortBreakThenLongBreakCycle() throws {
        var e = TimerEngine(settings: fast())

        let t1 = try XCTUnwrap(runPhase(&e))
        XCTAssertEqual(t1.finished, .work)
        XCTAssertEqual(t1.next, .shortBreak)
        XCTAssertTrue(t1.completedFocus)
        XCTAssertEqual(t1.focusMinutes, 1)

        let t2 = try XCTUnwrap(runPhase(&e))
        XCTAssertEqual(t2.finished, .shortBreak)
        XCTAssertEqual(t2.next, .work)
        XCTAssertFalse(t2.completedFocus)

        // Second completed focus hits the interval of 2 -> long break.
        let t3 = try XCTUnwrap(runPhase(&e))
        XCTAssertEqual(t3.next, .longBreak)
        XCTAssertEqual(e.snapshot.completedInSet, 0)
    }

    func testSkippingFocusDoesNotCount() {
        var e = TimerEngine(settings: fast())
        let t = e.skip()
        XCTAssertFalse(t.completedFocus)
        XCTAssertEqual(e.snapshot.completedInSet, 0)
        XCTAssertEqual(e.snapshot.phase, .shortBreak)
    }

    func testSettingsAreClamped() {
        var s = TimerSettings()
        s.workMinutes = 0; s.shortBreakMinutes = 999; s.longBreakMinutes = 0; s.longBreakInterval = 0
        let c = s.sanitized()
        XCTAssertEqual(c.workMinutes, 1)
        XCTAssertEqual(c.shortBreakMinutes, 60)
        XCTAssertEqual(c.longBreakMinutes, 1)
        XCTAssertEqual(c.longBreakInterval, 1)
    }

    func testAutoStartBreaksRunsNextPhase() {
        var s = fast()
        s.autoStartBreaks = true
        var e = TimerEngine(settings: s)
        _ = runPhase(&e)
        XCTAssertEqual(e.snapshot.status, .running)
        XCTAssertEqual(e.snapshot.phase, .shortBreak)
    }

    func testLateTickCatchesUp() {
        var e = TimerEngine(settings: fast())
        e.start()
        let t = e.tick(now: Date().addingTimeInterval(90))     // app was asleep for 90 s
        XCTAssertEqual(t?.finished, .work)
    }
}
