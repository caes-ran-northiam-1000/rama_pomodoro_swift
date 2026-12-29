import SwiftUI

struct StatsView: View {
    @EnvironmentObject private var store: PomodoroStore
    @State private var period = Period.week

    enum Period { case week, month }

    private static let weekday: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "EEE"; return f
    }()
    private static let monthDay: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMM d"; return f
    }()

    private func localDate(_ key: String) -> Date { DayKey.date(key) ?? Date() }

    var body: some View {
        let p = store.palette
        let s = store.stats
        let goal = max(1, store.data.prefs.dailyGoal)

        let month = Array(s.heatmap.suffix(30))
        let display = period == .week ? s.week : month
        let displayMinutes = display.reduce(0) { $0 + $1.focusMinutes }
        let displaySessions = display.reduce(0) { $0 + $1.sessions }
        let displayMax = max(60, display.map(\.focusMinutes).max() ?? 0)

        let currentWeekMinutes = s.week.reduce(0) { $0 + $1.focusMinutes }
        let previousWeekMinutes = Array(s.heatmap.dropLast(7).suffix(7)).reduce(0) { $0 + $1.focusMinutes }
        let trend = previousWeekMinutes > 0
            ? Double(currentWeekMinutes - previousWeekMinutes) / Double(previousWeekMinutes) * 100 : 0

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Focus stats").appFont(20, .semibold).foregroundStyle(p.text)

                HStack(spacing: 8) {
                    statCard("Today", formatMinutes(s.today.focusMinutes), "\(s.today.sessions) sessions")
                    statCard("Streak", "\(s.streak) \(s.streak == 1 ? "day" : "days")", "at \(goal)+ a day")
                    statCard(period == .week ? "Last 7 days" : "Last 30 days", formatMinutes(displayMinutes),
                             "\(displaySessions) sessions")
                }
                if period == .week && previousWeekMinutes > 0 {
                    Text("\(trend >= 0 ? "↑" : "↓") \(abs(Int(trend.rounded())))% vs previous week")
                        .appFont(11).foregroundStyle(trend >= 0 ? p.accent : p.danger)
                }

                Card {
                    HStack {
                        Text((period == .week ? "This week" : "This month").uppercased())
                            .appFont(11, .semibold).tracking(1.4).foregroundStyle(p.muted)
                        Spacer()
                        periodToggle(p)
                    }
                    chart(display, max: displayMax, p)
                }

                Card(title: "Activity, last 12 weeks") {
                    heatmap(s.heatmap, goal: goal, p)
                    HStack(spacing: 4) {
                        Text("Less").appFont(11).foregroundStyle(p.muted)
                        ForEach(0..<5, id: \.self) { l in
                            RoundedRectangle(cornerRadius: 3).fill(cellColor(l, p)).frame(width: 12, height: 12)
                        }
                        Text("More").appFont(11).foregroundStyle(p.muted)
                    }
                }

                Card(title: "Time by task, last 30 days") {
                    if s.taskTotals.isEmpty {
                        Text("Name a task on the timer and finish a session to see it here.")
                            .appFont(12).foregroundStyle(p.muted)
                    } else {
                        let maxTask = max(1, s.taskTotals.map(\.minutes).max() ?? 1)
                        ForEach(s.taskTotals, id: \.task) { t in
                            VStack(spacing: 4) {
                                HStack {
                                    Text(t.task.isEmpty ? "Unlabelled" : t.task)
                                        .appFont(12).foregroundStyle(p.text).lineLimit(1)
                                    Spacer()
                                    Text(formatMinutes(t.minutes)).monospacedDigit().appFont(12).foregroundStyle(p.muted)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(p.surfaceStrong)
                                        Capsule().fill(p.accent)
                                            .frame(width: geo.size.width * CGFloat(t.minutes) / CGFloat(maxTask))
                                    }
                                }
                                .frame(height: 5)
                            }
                        }
                    }
                }

                Card(title: "Export history") {
                    Text("Saved to your app data folder. Includes every session with its task.")
                        .appFont(12).foregroundStyle(p.muted)
                    HStack(spacing: 8) {
                        Button("Export CSV") { store.exportData(format: "csv") }.pomodoroStyle(p, small: true)
                        Button("Export JSON") { store.exportData(format: "json") }.pomodoroStyle(p, small: true)
                        if store.lastExport != nil {
                            Button("Show in Finder") { store.revealLastExport() }.pomodoroStyle(p, small: true)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: Pieces

    private func statCard(_ label: String, _ value: String, _ sub: String) -> some View {
        let p = store.palette
        return VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased()).appFont(10, .semibold).tracking(1).foregroundStyle(p.muted).lineLimit(1)
            Text(value).appFont(17, .semibold).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(sub).appFont(11).foregroundStyle(p.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(p.surface)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1)))
    }

    private func periodToggle(_ p: Palette) -> some View {
        HStack(spacing: 2) {
            ForEach([Period.week, Period.month], id: \.self) { value in
                let on = period == value
                Button(value == .week ? "Week" : "Month") { period = value }
                    .buttonStyle(.plain)
                    .appFont(11, .medium)
                    .foregroundStyle(on ? p.text : p.muted)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(on ? p.accent.opacity(0.18) : Color.clear))
            }
        }
        .padding(2)
        .background(Capsule().fill(p.surface).overlay(Capsule().stroke(p.border, lineWidth: 1)))
    }

    private func chart(_ days: [DayStat], max maxValue: Int, _ p: Palette) -> some View {
        let isWeek = period == .week
        return HStack(alignment: .bottom, spacing: isWeek ? 8 : 2) {
            ForEach(Array(days.enumerated()), id: \.element.date) { index, d in
                VStack(spacing: 3) {
                    if isWeek {
                        Text(d.focusMinutes > 0 ? "\(d.focusMinutes)" : "")
                            .appFont(10).foregroundStyle(p.muted).frame(height: 12)
                    }
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            Capsule().fill(p.accent)
                                .frame(height: Swift.max(4, geo.size.height * CGFloat(d.focusMinutes) / CGFloat(maxValue)))
                        }
                    }
                    .frame(height: 90)
                    Text(isWeek ? Self.weekday.string(from: localDate(d.date))
                                : (index % 6 == 0 ? Self.monthDay.string(from: localDate(d.date)) : " "))
                        .appFont(10).foregroundStyle(p.muted).lineLimit(1).fixedSize()
                        .frame(height: 12)
                }
                .frame(maxWidth: .infinity)
                .help("\(d.date): \(formatMinutes(d.focusMinutes))")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Focus minutes per day for the last \(isWeek ? "seven" : "thirty") days")
    }

    private func level(_ d: DayStat?, goal: Int) -> Int {
        guard let d, d.sessions > 0 else { return 0 }
        if d.sessions >= goal { return 4 }
        return Swift.max(1, Swift.min(3, Int((Double(d.sessions) / Double(goal) * 3).rounded(.up))))
    }

    private func cellColor(_ level: Int, _ p: Palette) -> Color {
        level == 0 ? p.surfaceStrong : p.accent.opacity([0, 0.30, 0.55, 0.78, 1.0][level])
    }

    private func heatmap(_ days: [DayStat], goal: Int, _ p: Palette) -> some View {
        // Pad the front so the first column starts on Sunday, then split into weeks.
        let leading = days.first.map { Calendar.current.component(.weekday, from: localDate($0.date)) - 1 } ?? 0
        let cells: [DayStat?] = Array(repeating: nil, count: leading) + days.map { Optional($0) }
        let weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<Swift.min($0 + 7, cells.count)]) }
        return HStack(spacing: 4) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { row in
                        let d: DayStat? = row < week.count ? week[row] : nil
                        RoundedRectangle(cornerRadius: 3)
                            .fill(d == nil ? Color.clear : cellColor(level(d, goal: goal), p))
                            .frame(width: 15, height: 15)
                            .help(d.map { "\(Self.monthDay.string(from: localDate($0.date))): \($0.sessions) sessions" } ?? "")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily focus activity heatmap")
    }
}
