import SwiftUI

enum ThemeID: String, CaseIterable, Identifiable {
    case night, light, contrast
    var id: String { rawValue }
    var label: String {
        switch self {
        case .night: return "Northpoint night"
        case .light: return "Daylight"
        case .contrast: return "High contrast"
        }
    }
}

enum AccentID: String, CaseIterable, Identifiable {
    case teal, purple, orange, pink, blue
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Colours ported from the CSS variables of the previous app.
struct Palette {
    let isDark: Bool
    let bg: Color
    let bg2: Color
    let surface: Color
    let surfaceStrong: Color
    let border: Color
    let text: Color
    let muted: Color
    let inputBg: Color
    let accent: Color
    let breakColor: Color
    let longColor: Color
    let danger: Color
    let onAccent: Color

    func phase(_ phase: Phase) -> Color {
        switch phase {
        case .work: return accent
        case .shortBreak: return breakColor
        case .longBreak: return longColor
        }
    }

    static func make(theme: ThemeID, accent: AccentID) -> Palette {
        func pick(_ teal: UInt32, _ purple: UInt32, _ orange: UInt32, _ pink: UInt32, _ blue: UInt32) -> Color {
            switch accent {
            case .teal: return Color(hex: teal)
            case .purple: return Color(hex: purple)
            case .orange: return Color(hex: orange)
            case .pink: return Color(hex: pink)
            case .blue: return Color(hex: blue)
            }
        }
        switch theme {
        case .night:
            return Palette(isDark: true, bg: Color(hex: 0x0B1220), bg2: Color(hex: 0x111A2E),
                           surface: .white.opacity(0.04), surfaceStrong: .white.opacity(0.08),
                           border: .white.opacity(0.09), text: Color(hex: 0xE6ECF7), muted: Color(hex: 0x8F9BB3),
                           inputBg: .black.opacity(0.28),
                           accent: pick(0x5EEAD4, 0xC084FC, 0xFB923C, 0xF472B6, 0x60A5FA),
                           breakColor: Color(hex: 0x7DD3FC), longColor: Color(hex: 0xA5B4FC),
                           danger: Color(hex: 0xFB7185), onAccent: Color(hex: 0x04121A))
        case .light:
            let ink = Color(hex: 0x0F172A)
            return Palette(isDark: false, bg: Color(hex: 0xF4F7FB), bg2: Color(hex: 0xE9EEF7),
                           surface: ink.opacity(0.04), surfaceStrong: ink.opacity(0.08),
                           border: ink.opacity(0.12), text: ink, muted: Color(hex: 0x5B6780),
                           inputBg: .white,
                           accent: pick(0x0D9488, 0x9333EA, 0xEA580C, 0xDB2777, 0x2563EB),
                           breakColor: Color(hex: 0x0284C7), longColor: Color(hex: 0x4F46E5),
                           danger: Color(hex: 0xBE123C), onAccent: .white)
        case .contrast:
            return Palette(isDark: true, bg: .black, bg2: .black,
                           surface: .black, surfaceStrong: Color(hex: 0x1A1A1A),
                           border: .white, text: .white, muted: Color(hex: 0xD4D4D4),
                           inputBg: .black,
                           accent: pick(0x00FFFF, 0xFF00FF, 0xFF9900, 0xFF66CC, 0x0066FF),
                           breakColor: Color(hex: 0x00E5FF), longColor: Color(hex: 0xFF9EFF),
                           danger: Color(hex: 0xFF6B6B), onAccent: .black)
        }
    }
}
