import Foundation

// MARK: - Tolerant decoding helper

extension KeyedDecodingContainer {
    /// Decodes a value, falling back to `fallback` when the key is missing or malformed.
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

// MARK: - Timer types

enum Phase: String, Codable {
    case work, shortBreak, longBreak

    var label: String {
        switch self {
        case .work: return "Focus"
        case .shortBreak: return "Short break"
        case .longBreak: return "Long break"
        }
    }

    var hint: String {
        switch self {
        case .work: return "Deep work. One thing at a time."
        case .shortBreak: return "Stretch, breathe, look away from the screen."
        case .longBreak: return "Step away. You earned this."
        }
    }
}

enum TimerStatus: String, Codable {
    case idle, running, paused
}

struct TimerSettings: Codable, Equatable {
    var workMinutes = 25
    var shortBreakMinutes = 5
    var longBreakMinutes = 15
    /// A long break follows every N completed focus sessions.
    var longBreakInterval = 4
    var autoStartBreaks = false
    var autoStartWork = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        workMinutes = c.value(.workMinutes, 25)
        shortBreakMinutes = c.value(.shortBreakMinutes, 5)
        longBreakMinutes = c.value(.longBreakMinutes, 15)
        longBreakInterval = c.value(.longBreakInterval, 4)
        autoStartBreaks = c.value(.autoStartBreaks, false)
        autoStartWork = c.value(.autoStartWork, false)
    }

    /// Clamp every field into a sane range so bad input can never break the timer.
    func sanitized() -> TimerSettings {
        var s = self
        s.workMinutes = min(max(s.workMinutes, 1), 600)
        s.shortBreakMinutes = min(max(s.shortBreakMinutes, 1), 60)
        s.longBreakMinutes = min(max(s.longBreakMinutes, 1), 120)
        s.longBreakInterval = min(max(s.longBreakInterval, 1), 12)
        return s
    }

    func seconds(for phase: Phase) -> Int {
        switch phase {
        case .work: return workMinutes * 60
        case .shortBreak: return shortBreakMinutes * 60
        case .longBreak: return longBreakMinutes * 60
        }
    }
}

struct Snapshot: Equatable {
    var phase: Phase
    var status: TimerStatus
    var remainingSecs: Int
    var totalSecs: Int
    /// Completed focus sessions in the current set (0..<interval).
    var completedInSet: Int
    var interval: Int

    var progress: Double {
        totalSecs > 0 ? Double(totalSecs - remainingSecs) / Double(totalSecs) : 0
    }
}

struct Transition: Equatable {
    var finished: Phase
    var next: Phase
    var status: TimerStatus
    var completedFocus: Bool
    var focusMinutes: Int
}

// MARK: - Preferences

/// Same keys as the previous Tauri app, so an existing data file keeps working.
struct Preferences: Codable, Equatable {
    var notificationsEnabled = true
    var minimizeToTray = true          // kept so old files round-trip; the panel has no window to close
    /// Hide the panel when a focus session starts, bring it back when it ends.
    var quietFocus = false
    /// Accelerator string such as "CommandOrControl+Alt+P". Empty disables it.
    var globalShortcut = "CommandOrControl+Alt+P"
    var dailyGoal = 4
    var theme = "night"                // night | light | contrast
    var reducedMotion = false
    var accentColor = "teal"           // teal | purple | orange | pink | blue
    var ambientSound = "off"           // off | rain | forest | pad | cafe | white | brown
    var ambientVolume = 0.5
    var ambientDuringBreaks = false
    var showTimeInMenuBar = true       // new in the Swift version

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        notificationsEnabled = c.value(.notificationsEnabled, true)
        minimizeToTray = c.value(.minimizeToTray, true)
        quietFocus = c.value(.quietFocus, false)
        globalShortcut = c.value(.globalShortcut, "CommandOrControl+Alt+P")
        dailyGoal = c.value(.dailyGoal, 4)
        theme = c.value(.theme, "night")
        reducedMotion = c.value(.reducedMotion, false)
        accentColor = c.value(.accentColor, "teal")
        ambientSound = c.value(.ambientSound, "off")
        ambientVolume = c.value(.ambientVolume, 0.5)
        ambientDuringBreaks = c.value(.ambientDuringBreaks, false)
        showTimeInMenuBar = c.value(.showTimeInMenuBar, true)
    }

    func sanitized() -> Preferences {
        var p = self
        p.dailyGoal = min(max(p.dailyGoal, 1), 20)
        p.ambientVolume = min(max(p.ambientVolume, 0), 1)
        p.globalShortcut = p.globalShortcut.trimmingCharacters(in: .whitespaces)
        if ThemeID(rawValue: p.theme) == nil { p.theme = "night" }
        if AccentID(rawValue: p.accentColor) == nil { p.accentColor = "teal" }
        if AmbientKind(rawValue: p.ambientSound) == nil { p.ambientSound = "off" }
        return p
    }
}

// MARK: - History

struct DayStat: Codable, Equatable {
    /// Local date formatted as yyyy-MM-dd.
    var date: String
    var focusMinutes = 0
    var sessions = 0

    init(date: String, focusMinutes: Int = 0, sessions: Int = 0) {
        self.date = date
        self.focusMinutes = focusMinutes
        self.sessions = sessions
    }
}

struct Session: Codable, Equatable {
    var date: String
    var task: String
    var minutes: Int
    var finishedAt: String
}

/// A to-do item that can be picked for focus sessions. (Named TaskItem to avoid Swift's `Task`.)
struct TaskItem: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var createdAt: String
    var completed: Bool
}

struct TaskTotal: Equatable {
    var task: String
    var minutes: Int
}
