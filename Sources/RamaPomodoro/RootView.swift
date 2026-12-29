import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: PomodoroStore
    @EnvironmentObject private var panel: PanelController

    var body: some View {
        let p = store.palette
        let phaseColor = p.phase(store.snapshot.phase)

        ZStack {
            LinearGradient(colors: [p.bg2, p.bg], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [phaseColor.opacity(0.20), .clear], center: .top,
                           startRadius: 0, endRadius: 360)

            VStack(spacing: 10) {
                topBar(p, phaseColor)
                tabBar(p, phaseColor)
                content
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 12)

            if store.focusMode {
                FocusOverlay()
                    .transition(.opacity)
            }

            if let notice = store.notice {
                VStack {
                    Spacer()
                    Text(notice)
                        .appFont(12, .medium)
                        .foregroundStyle(p.text)
                        .lineLimit(2)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Capsule().fill(p.surfaceStrong).overlay(Capsule().stroke(p.border)))
                        .background(Capsule().fill(p.bg))
                        .padding(.bottom, 18)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(p.isDark ? .dark : .light)
        .animation(store.reduceMotion ? nil : .easeInOut(duration: 0.25), value: store.notice)
        .animation(store.reduceMotion ? nil : .easeInOut(duration: 0.8), value: store.snapshot.phase)
        .animation(store.reduceMotion ? nil : .easeInOut(duration: 0.25), value: store.focusMode)
    }

    // MARK: Header

    private func topBar(_ p: Palette, _ phaseColor: Color) -> some View {
        HStack(spacing: 10) {
            BrandMark(color: phaseColor)
            Text("Rama Northpoint")
                .appFont(14, .semibold)
                .foregroundStyle(p.text)
            Spacer()

            Button {
                panel.isPinned.toggle()
            } label: {
                Image(systemName: panel.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 13))
                    .foregroundStyle(panel.isPinned ? p.accent : p.muted)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(panel.isPinned ? p.surfaceStrong : p.surface)
                        .overlay(Circle().stroke(p.border, lineWidth: 1)))
            }
            .buttonStyle(.plain)
            .help("Pin: act like a normal window (other windows can cover it)")
        }
    }

    private func tabBar(_ p: Palette, _ phaseColor: Color) -> some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                let selected = store.tab == tab
                Button {
                    store.tab = tab
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.system(size: 11))
                        Text(tab.title).appFont(12, selected ? .semibold : .regular)
                    }
                    .foregroundStyle(selected ? p.text : p.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(selected ? phaseColor.opacity(0.20) : Color.clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(p.surface).overlay(Capsule().stroke(p.border, lineWidth: 1)))
    }

    @ViewBuilder private var content: some View {
        switch store.tab {
        case .timer: TimerView()
        case .tasks: TasksView()
        case .stats: StatsView()
        case .sounds: SoundsView()
        case .settings: SettingsView()
        }
    }
}
