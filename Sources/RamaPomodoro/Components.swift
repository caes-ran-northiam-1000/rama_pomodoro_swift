import SwiftUI

// MARK: - Card

struct Card<Content: View>: View {
    @EnvironmentObject private var store: PomodoroStore
    let title: String?
    let content: Content

    init(title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        let p = store.palette
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title.uppercased())
                    .appFont(11, .semibold)
                    .tracking(1.4)
                    .foregroundStyle(p.muted)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(p.surface)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(p.border, lineWidth: 1))
        )
    }
}

// MARK: - Buttons

struct PomodoroButtonStyle: ButtonStyle {
    enum Kind { case primary, ghost, danger }
    let palette: Palette
    var kind: Kind = .ghost
    var big = false
    var small = false
    var accent: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        let tint = accent ?? palette.accent
        let fg: Color = {
            switch kind {
            case .primary: return palette.onAccent
            case .ghost: return palette.text
            case .danger: return palette.danger
            }
        }()
        configuration.label
            .appFont(small ? 12 : (big ? 16 : 13), kind == .primary ? .semibold : .medium)
            .foregroundStyle(fg)
            .padding(.horizontal, big ? 28 : (small ? 9 : 14))
            .padding(.vertical, big ? 11 : (small ? 5 : 8))
            .background(
                Capsule().fill(kind == .primary ? tint : palette.surface)
                    .overlay(Capsule().stroke(kind == .primary ? Color.clear : palette.border, lineWidth: 1))
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

extension Button {
    func pomodoroStyle(_ palette: Palette, _ kind: PomodoroButtonStyle.Kind = .ghost,
                       big: Bool = false, small: Bool = false, accent: Color? = nil) -> some View {
        buttonStyle(PomodoroButtonStyle(palette: palette, kind: kind, big: big, small: small, accent: accent))
    }
}

// MARK: - Timer ring

struct TimerRing<Content: View>: View {
    let progress: Double
    let color: Color
    let track: Color
    var size: CGFloat = 240
    let content: Content

    init(progress: Double, color: Color, track: Color, size: CGFloat = 240,
         @ViewBuilder content: () -> Content) {
        self.progress = progress
        self.color = color
        self.track = track
        self.size = size
        self.content = content()
    }

    var body: some View {
        let stroke: CGFloat = 10
        ZStack {
            Circle().stroke(track, lineWidth: stroke)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                .stroke(color, style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.25), value: progress)
            content
        }
        .frame(width: size - stroke, height: size - stroke)
        .padding(stroke / 2)
    }
}

// MARK: - Misc

struct ToggleRow: View {
    @EnvironmentObject private var store: PomodoroStore
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(label).appFont(13).foregroundStyle(store.palette.text)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(store.palette.accent)
    }
}

/// Teardrop logo mark (a rounded square with one sharp corner, rotated), drawn with a path so it works on macOS 13.
struct BrandMark: View {
    let color: Color
    var body: some View {
        DropShape()
            .fill(color)
            .frame(width: 14, height: 14)
            .rotationEffect(.degrees(-45))
            .shadow(color: color.opacity(0.6), radius: 7)
    }
}

private struct DropShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r,
                 startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r,
                 startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))          // the sharp corner
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r,
                 startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

func formatMinutes(_ total: Int) -> String {
    if total < 60 { return "\(total)m" }
    let h = total / 60, m = total % 60
    return m > 0 ? "\(h)h \(m)m" : "\(h)h"
}
