import Foundation

/// Pure timer state machine (port of timer.rs). It never sleeps or schedules anything:
/// the store feeds it elapsed seconds, so it is easy to test and survives App Nap or sleep.
struct TimerEngine {
    private(set) var phase: Phase = .work
    private(set) var status: TimerStatus = .idle
    private(set) var remaining: Int
    /// Total completed focus sessions since launch.
    private var cycle = 0
    private(set) var settings: TimerSettings
    private var lastTick: Date?

    init(settings: TimerSettings) {
        let s = settings.sanitized()
        self.settings = s
        self.remaining = s.seconds(for: .work)
    }

    private var total: Int { settings.seconds(for: phase) }

    var snapshot: Snapshot {
        let interval = settings.longBreakInterval
        return Snapshot(phase: phase, status: status, remainingSecs: remaining, totalSecs: total,
                        completedInSet: cycle % interval, interval: interval)
    }

    mutating func start() {
        guard status != .running else { return }
        status = .running
        lastTick = Date()
    }

    mutating func pause() {
        guard status == .running else { return }
        status = .paused
        lastTick = nil
    }

    mutating func reset() {
        status = .idle
        lastTick = nil
        remaining = total
    }

    /// Skip the current phase without counting focus time.
    mutating func skip() -> Transition {
        advance(completed: false)
    }

    mutating func setSettings(_ new: TimerSettings) {
        settings = new.sanitized()
        remaining = status == .idle ? total : min(remaining, total)
    }

    /// Wall-clock tick. Whole seconds since the last tick are applied, so a late tick catches up.
    mutating func tick(now: Date = Date()) -> Transition? {
        guard status == .running else { return nil }
        guard let last = lastTick else { lastTick = now; return nil }
        let elapsed = Int(now.timeIntervalSince(last))
        guard elapsed >= 1 else { return nil }
        lastTick = last.addingTimeInterval(TimeInterval(elapsed))
        return advanceTime(by: elapsed)
    }

    /// Deterministic variant used by tests: apply `seconds` of running time.
    mutating func advanceTime(by seconds: Int) -> Transition? {
        guard status == .running else { return nil }
        remaining = max(0, remaining - seconds)
        return remaining == 0 ? advance(completed: true) : nil
    }

    private mutating func advance(completed: Bool) -> Transition {
        let finished = phase
        let focusMinutes = settings.workMinutes
        let completedFocus = completed && finished == .work
        if completedFocus { cycle += 1 }

        let next: Phase
        switch finished {
        case .work:
            next = (completedFocus && cycle % settings.longBreakInterval == 0) ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            next = .work
        }

        let auto = next == .work ? settings.autoStartWork : settings.autoStartBreaks
        phase = next
        remaining = total
        status = (auto && completed) ? .running : .idle
        lastTick = status == .running ? Date() : nil

        return Transition(finished: finished, next: next, status: status,
                          completedFocus: completedFocus, focusMinutes: focusMinutes)
    }
}
