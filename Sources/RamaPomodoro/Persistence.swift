import Foundation

// MARK: - Date helpers

enum DayKey {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func string(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ key: String) -> Date? { formatter.date(from: key) }
    static var today: String { string(Date()) }
}

private let isoFormatter: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    f.timeZone = .current
    return f
}()

func isoNow() -> String { isoFormatter.string(from: Date()) }

// MARK: - Persisted store

struct Persisted: Codable, Equatable {
    static let maxSessions = 20_000

    var settings = TimerSettings()
    var prefs = Preferences()
    var sessions: [Session] = []
    var tasks: [TaskItem] = []
    /// Daily totals saved by version 1.0, kept so history is not lost on upgrade.
    var legacyDays: [DayStat] = []

    enum CodingKeys: String, CodingKey {
        case settings, prefs, sessions, tasks
        case legacyDays = "stats"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        settings = c.value(.settings, TimerSettings())
        prefs = c.value(.prefs, Preferences())
        sessions = c.value(.sessions, [])
        tasks = c.value(.tasks, [])
        legacyDays = c.value(.legacyDays, [])
    }

    // MARK: File IO

    static func load(from url: URL) -> Persisted {
        guard let data = try? Data(contentsOf: url),
              var p = try? JSONDecoder().decode(Persisted.self, from: data) else { return Persisted() }
        p.settings = p.settings.sanitized()
        p.prefs = p.prefs.sanitized()
        return p
    }

    func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    // MARK: Recording

    mutating func recordFocus(minutes: Int, task: String, now: Date = Date()) {
        sessions.append(Session(date: DayKey.string(now),
                                task: task.trimmingCharacters(in: .whitespacesAndNewlines),
                                minutes: minutes,
                                finishedAt: isoNow()))
        if sessions.count > Self.maxSessions {
            sessions.removeFirst(sessions.count - Self.maxSessions)
        }
    }

    // MARK: Statistics

    private func dayMap() -> [String: DayStat] {
        var map: [String: DayStat] = [:]
        for d in legacyDays { map[d.date] = d }
        for s in sessions {
            var entry = map[s.date] ?? DayStat(date: s.date)
            entry.focusMinutes += s.minutes
            entry.sessions += 1
            map[s.date] = entry
        }
        return map
    }

    /// The last `count` days, oldest first, with empty days filled in.
    private func daysBack(_ count: Int, map: [String: DayStat]) -> [DayStat] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return (0..<count).reversed().map { offset in
            let day = cal.date(byAdding: .day, value: -offset, to: today) ?? today
            let k = DayKey.string(day)
            return map[k] ?? DayStat(date: k)
        }
    }

    /// Consecutive days, ending today or yesterday, that met the daily goal.
    func streak(goal: Int, map: [String: DayStat]? = nil) -> Int {
        let map = map ?? dayMap()
        let cal = Calendar.current
        func met(_ day: Date) -> Bool { (map[DayKey.string(day)]?.sessions ?? 0) >= goal }
        var day = cal.startOfDay(for: Date())
        if !met(day) { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }  // today still in progress
        var count = 0
        while met(day) {
            count += 1
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return count
    }

    func taskTotals(days: Int, limit: Int) -> [TaskTotal] {
        let cal = Calendar.current
        let sinceDate = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: Date())) ?? Date()
        let since = DayKey.string(sinceDate)
        var totals: [String: Int] = [:]
        for s in sessions where s.date >= since { totals[s.task, default: 0] += s.minutes }
        let list = totals.map { TaskTotal(task: $0.key, minutes: $0.value) }
            .sorted { $0.minutes != $1.minutes ? $0.minutes > $1.minutes : $0.task < $1.task }
        return Array(list.prefix(limit))
    }

    func stats() -> Stats {
        let map = dayMap()
        let heat = daysBack(84, map: map)
        return Stats(today: heat.last ?? DayStat(date: DayKey.today),
                     week: Array(heat.suffix(7)),
                     heatmap: heat,
                     streak: streak(goal: prefs.dailyGoal, map: map),
                     taskTotals: taskTotals(days: 30, limit: 8),
                     computedFor: DayKey.today)
    }

    // MARK: Export

    func export(format: String) throws -> String {
        switch format {
        case "json":
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return String(decoding: try encoder.encode(sessions), as: UTF8.self)
        case "csv":
            var out = "date,finished_at,task,minutes\n"
            for s in sessions {
                out += "\(s.date),\(s.finishedAt),\(Self.csvEscape(s.task)),\(s.minutes)\n"
            }
            return out
        default:
            throw StoreError.message("unsupported export format: \(format)")
        }
    }

    static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    // MARK: Tasks

    @discardableResult
    mutating func addTask(_ title: String) -> TaskItem {
        let t = TaskItem(id: UUID().uuidString.lowercased(),
                         title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                         createdAt: isoNow(), completed: false)
        tasks.append(t)
        return t
    }

    mutating func updateTask(id: String, title: String) {
        if let i = tasks.firstIndex(where: { $0.id == id }) {
            tasks[i].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    mutating func deleteTask(id: String) { tasks.removeAll { $0.id == id } }

    mutating func toggleTask(id: String) {
        if let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].completed.toggle() }
    }
}

/// Derived numbers shown on the timer and stats screens. Cached by the store.
struct Stats: Equatable {
    var today: DayStat
    var week: [DayStat]
    var heatmap: [DayStat]
    var streak: Int
    var taskTotals: [TaskTotal]
    var computedFor: String

    static let empty = Stats(today: DayStat(date: DayKey.today), week: [], heatmap: [], streak: 0,
                             taskTotals: [], computedFor: "")
}

enum StoreError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let m): return m }
    }
}
