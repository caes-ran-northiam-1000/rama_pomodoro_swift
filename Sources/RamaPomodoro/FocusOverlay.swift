import SwiftUI

/// Full-panel focus mode: slow ambient background and a large timer.
struct FocusOverlay: View {
    @EnvironmentObject private var store: PomodoroStore
    @State private var drift = false

    var body: some View {
        let p = store.palette
        let snap = store.snapshot
        let color = p.phase(snap.phase)
        let running = snap.status == .running

        ZStack {
            p.bg
            // Aurora: two blurred colour blobs that drift slowly (static when motion is reduced).
            Circle().fill(color.opacity(0.35)).frame(width: 320, height: 320).blur(radius: 90)
                .offset(x: drift ? -70 : 70, y: drift ? -140 : -60)
            Circle().fill(p.longColor.opacity(0.22)).frame(width: 280, height: 280).blur(radius: 90)
                .offset(x: drift ? 90 : -60, y: drift ? 160 : 100)

            VStack(spacing: 16) {
                Text(snap.phase.label.uppercased())
                    .appFont(13, .medium).tracking(3).foregroundStyle(color)
                if !store.currentTask.isEmpty {
                    Text(store.currentTask)
                        .appFont(16).foregroundStyle(p.muted)
                        .multilineTextAlignment(.center).lineLimit(2)
                }
                Text(store.clockText)
                    .monospacedDigit()
                    .appFont(snap.totalSecs >= 3600 ? 64 : 84, .semibold)
                    .foregroundStyle(p.text)
                    .minimumScaleFactor(0.5).lineLimit(1)
                HStack(spacing: 10) {
                    Button(running ? "Pause" : snap.status == .paused ? "Resume" : "Start") { store.toggle() }
                        .pomodoroStyle(p, .primary, big: true, accent: color)
                    Button("Exit focus mode") { store.focusMode = false }.pomodoroStyle(p)
                }
                Text("Space pauses · Esc exits").appFont(11).foregroundStyle(p.muted)
            }
            .padding(24)
        }
        .onAppear {
            guard !store.reduceMotion else { return }
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
        }
        .accessibilityAddTraits(.isModal)
    }
}
