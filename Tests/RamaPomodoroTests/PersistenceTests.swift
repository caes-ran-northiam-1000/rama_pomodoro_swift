import XCTest
@testable import RamaPomodoro

final class PersistenceTests: XCTestCase {
    func testCsvEscapesCommasAndQuotes() {
        XCTAssertEqual(Persisted.csvEscape("a,b"), "\"a,b\"")
        XCTAssertEqual(Persisted.csvEscape("say \"hi\""), "\"say \"\"hi\"\"\"")
        XCTAssertEqual(Persisted.csvEscape("plain"), "plain")
    }

    func testStreakAndTaskTotals() {
        var p = Persisted()
        for _ in 0..<4 { p.recordFocus(minutes: 25, task: "Thesis") }
        XCTAssertEqual(p.streak(goal: 4), 1)
        XCTAssertEqual(p.streak(goal: 5), 0)
        XCTAssertEqual(p.taskTotals(days: 30, limit: 5).first?.minutes, 100)
    }

    func testPreferencesAreSanitized() {
        var prefs = Preferences()
        prefs.dailyGoal = 0; prefs.theme = "neon"; prefs.accentColor = "yellow"
        prefs.ambientSound = "thunder"; prefs.ambientVolume = 3
        let c = prefs.sanitized()
        XCTAssertEqual(c.dailyGoal, 1)
        XCTAssertEqual(c.theme, "night")
        XCTAssertEqual(c.accentColor, "teal")
        XCTAssertEqual(c.ambientSound, "off")
        XCTAssertEqual(c.ambientVolume, 1.0)
    }

    /// A data file written by the old Tauri app (no showTimeInMenuBar key, legacy "stats") must still load.
    func testLoadsFileWrittenByTauriVersion() throws {
        let json = """
        {"settings":{"workMinutes":30,"shortBreakMinutes":5,"longBreakMinutes":15,"longBreakInterval":4,
         "autoStartBreaks":false,"autoStartWork":false},
         "prefs":{"notificationsEnabled":true,"minimizeToTray":true,"quietFocus":false,
         "globalShortcut":"CommandOrControl+Alt+P","dailyGoal":4,"theme":"light","reducedMotion":false,
         "accentColor":"teal","ambientSound":"rain","ambientVolume":0.5,"ambientDuringBreaks":false},
         "sessions":[{"date":"2026-01-02","task":"Thesis","minutes":25,"finishedAt":"2026-01-02T10:00:00+05:45"}],
         "tasks":[{"id":"a","title":"Write","createdAt":"2026-01-01T00:00:00+05:45","completed":false}],
         "stats":[{"date":"2025-12-31","focusMinutes":50,"sessions":2}]}
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rama-\(UUID().uuidString).json")
        try json.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }

        let p = Persisted.load(from: url)
        XCTAssertEqual(p.settings.workMinutes, 30)
        XCTAssertEqual(p.prefs.theme, "light")
        XCTAssertEqual(p.prefs.ambientSound, "rain")
        XCTAssertTrue(p.prefs.showTimeInMenuBar)          // default for the new key
        XCTAssertEqual(p.sessions.count, 1)
        XCTAssertEqual(p.tasks.first?.title, "Write")
        XCTAssertEqual(p.legacyDays.first?.focusMinutes, 50)
    }

    func testSaveAndReload() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rama-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var p = Persisted()
        p.addTask("Plan week")
        p.recordFocus(minutes: 25, task: "Plan week")
        try p.save(to: url)
        XCTAssertEqual(Persisted.load(from: url), p)
    }

    func testAcceleratorParsing() {
        XCTAssertNotNil(Accelerator.parse("CommandOrControl+Alt+P"))
        XCTAssertNotNil(Accelerator.parse("Control+Shift+Space"))
        XCTAssertNil(Accelerator.parse("P"))                       // needs a modifier
        XCTAssertNil(Accelerator.parse("Command+Banana"))
    }
}
