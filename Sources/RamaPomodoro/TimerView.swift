import SwiftUI

struct TimerView: View {
    @EnvironmentObject private var store: PomodoroStore
    @State private var draft = ""

    private struct Preset: Identifiable {
        let label: String
        let minutes: Int
        var id: Int { minutes }
    }

    private let presets = [Preset(label: "25m", minutes: 25), Preset(label: "1h", minutes: 60),
                           Preset(label: "4h", minutes: 240), Preset(label: "10h", minutes: 600)]

    var body: some View {
        let p = store.palette
        let snap = store.snapshot
        let color = p.phase(snap.phase)
        let running = snap.status == .running
        let goal = max(1, store.data.prefs.dailyGoal)
        let today = store.stats.today
        let goalPct = min(1.0, Double(today.sessions) / Double(goal))

        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                TextField("What are you working on?", text: $draft)
                    .textFieldStyle(.plain)
                    .appFont(14)
                    .foregroundStyle(p.text)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 12).fill(p.inputBg)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(p.border, lineWidth: 1)))
                    .onChange(of: draft) { store.setTask($0) }
                    .onChange(of: store.currentTask) { if $0 != draft { draft = $0 } }
                    .onAppear { draft = store.currentTask }

                HStack(spacing: 6) {
                    ForEach(presets) { preset in
                        let active = store.data.settings.workMinutes == preset.minutes
                        Button(preset.label) { store.setWorkMinutes(preset.minutes) }
                            .buttonStyle(.plain)
                            .appFont(12, .medium)
                            .foregroundStyle(active ? p.onAccent : p.text)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(Capsule().fill(active ? p.accent : p.surface)
                                .overlay(Capsule().stroke(p.border, lineWidth: active ? 0 : 1)))
                            .opacity(running ? 0.4 : 1)
                            .disabled(running)
                    }
                }

                Text(snap.phase.label.uppercased())
                    .appFont(12, .medium)
                    .tracking(2.6)
                    .foregroundStyle(color)

                TimerRing(progress: snap.progress, color: color, track: p.surfaceStrong, size: 240) {
                    VStack(spacing: 4) {
                        Text(store.clockText)
                            .monospacedDigit()
                            .appFont(snap.totalSecs >= 3600 ? 44 : 56, .semibold)
                            .foregroundStyle(p.text)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text(snap.status == .idle ? "Ready" : running ? "In progress" : "Paused")
                            .appFont(12)
                            .foregroundStyle(p.muted)
                    }
                }

                Text(snap.phase.hint)
                    .appFont(13)
                    .foregroundStyle(p.muted)
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    Button("Reset") { store.reset() }.pomodoroStyle(p).help("Reset this phase")
                    Button(running ? "Pause" : snap.status == .paused ? "Resume" : "Start") { store.toggle() }
                        .pomodoroStyle(p, .primary, big: true, accent: color)
                    Button("Skip") { store.skip() }.pomodoroStyle(p).help("Skip to the next phase")
                }

                HStack(spacing: 8) {
                    ForEach(0..<snap.interval, id: \.self) { i in
                        Circle()
                            .fill(i < snap.completedInSet ? color : p.surfaceStrong)
                            .frame(width: 9, height: 9)
                            .help("Focus session \(i + 1) of \(snap.interval)")
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(snap.completedInSet) of \(snap.interval) sessions in this set")

                VStack(spacing: 6) {
                    HStack {
                        Text("Today’s goal").appFont(13).foregroundStyle(p.text)
                        Spacer()
                        Text("\(today.sessions) / \(goal) sessions")
                            .monospacedDigit().appFont(12).foregroundStyle(p.muted)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(p.surfaceStrong)
                            Capsule().fill(p.accent).frame(width: geo.size.width * goalPct)
                        }
                    }
                    .frame(height: 7)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Daily goal")
                    .accessibilityValue("\(today.sessions) of \(goal) sessions")
                }

                HStack(spacing: 8) {
                    Button("Enter focus mode") { store.focusMode = true }.pomodoroStyle(p, small: true)
                    Button("Manage tasks") { store.tab = .tasks }.pomodoroStyle(p, small: true)
                    Spacer(minLength: 0)
                    Text("Space starts or pauses").appFont(11).foregroundStyle(p.muted)
                }
            }
            .padding(.vertical, 4)
        }
    }
}
