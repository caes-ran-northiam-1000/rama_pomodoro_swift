import SwiftUI
import AppKit

// MARK: - Font resolution

enum AppFont {
    private static var cache: [String: Font] = [:]

    /// family == "" means the built-in default (SF Rounded).
    /// face == "" means "Automatic": pick the family member closest to the requested weight.
    static func font(family: String, face: String, size: CGFloat, weight: Font.Weight) -> Font {
        guard !family.isEmpty else { return .system(size: size, weight: weight, design: .rounded) }
        let key = "\(family)|\(face)|\(size)|\(targetWeight(weight))"
        if let hit = cache[key] { return hit }

        var ns: NSFont? = face.isEmpty ? nil : NSFont(name: face, size: size)
        if ns == nil {
            let all = members(of: family)
            let upright = all.filter { !$0.italic }
            let pool = upright.isEmpty ? all : upright
            let target = targetWeight(weight)
            if let best = pool.min(by: { abs($0.weight - target) < abs($1.weight - target) }) {
                ns = NSFont(name: best.ps, size: size)
            }
        }
        let result = ns.map { Font($0 as CTFont) } ?? .system(size: size, weight: weight, design: .rounded)
        cache[key] = result
        return result
    }

    static func targetWeight(_ w: Font.Weight) -> Int {
        switch w {
        case .ultraLight: return 2
        case .thin: return 3
        case .light: return 4
        case .regular: return 5
        case .medium: return 6
        case .semibold: return 8
        case .bold: return 9
        case .heavy: return 10
        case .black: return 11
        default: return 5
        }
    }

    /// Every installed variant (Regular, Bold Italic, Condensed…) of a family.
    static func members(of family: String) -> [(ps: String, style: String, weight: Int, italic: Bool)] {
        (NSFontManager.shared.availableMembers(ofFontFamily: family) ?? []).compactMap { m in
            guard m.count >= 4,
                  let ps = m[0] as? String,
                  let style = m[1] as? String,
                  let w = m[2] as? NSNumber,
                  let t = m[3] as? NSNumber else { return nil }
            let italic = NSFontTraitMask(rawValue: UInt(t.uintValue)).contains(.italicFontMask)
            return (ps, style, w.intValue, italic)
        }
    }

    static func previewFont(_ family: String, size: CGFloat = 14) -> Font {
        let ns = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
            ?? NSFont.systemFont(ofSize: size)
        return Font(ns as CTFont)
    }
}

/// Re-renders automatically when the user changes the font in Settings.
struct AppFontModifier: ViewModifier {
    @AppStorage("fontFamily") private var family = ""
    @AppStorage("fontFace") private var face = ""
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(AppFont.font(family: family, face: face, size: size, weight: weight))
    }
}

extension View {
    func appFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        modifier(AppFontModifier(size: size, weight: weight))
    }
}

// MARK: - Settings UI

struct FontSettingsSection: View {
    @EnvironmentObject private var store: PomodoroStore
    @AppStorage("fontFamily") private var family = ""
    @AppStorage("fontFace") private var face = ""
    @State private var showList = false
    @State private var search = ""

    private let allFamilies = NSFontManager.shared.availableFontFamilies

    private var filtered: [String] {
        search.isEmpty ? allFamilies : allFamilies.filter { $0.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        let p = store.palette
        Card(title: "Font") {
            Button { withAnimation(.easeInOut(duration: 0.15)) { showList.toggle() } } label: {
                HStack {
                    Text(family.isEmpty ? "System (default)" : family)
                        .appFont(13, .medium)
                        .foregroundStyle(p.text)
                    Spacer()
                    Image(systemName: showList ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(p.muted)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9).fill(p.inputBg)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(p.border, lineWidth: 1)))
            }
            .buttonStyle(.plain)

            if showList {
                TextField("Search fonts", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        row("System (default)", font: .system(size: 14, design: .rounded), selected: family.isEmpty) {
                            family = ""; face = ""
                        }
                        ForEach(filtered, id: \.self) { name in
                            row(name, font: AppFont.previewFont(name), selected: name == family) {
                                family = name; face = ""
                            }
                        }
                    }
                }
                .frame(height: 190)
            }

            if !family.isEmpty {
                let variants = AppFont.members(of: family)
                if variants.count > 1 {
                    Picker("Variant", selection: $face) {
                        Text("Automatic (match weights)").tag("")
                        ForEach(variants, id: \.ps) { Text($0.style).tag($0.ps) }
                    }
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }
            }

            Text("The quick brown fox jumps over the lazy dog")
                .appFont(14)
                .foregroundStyle(p.muted)
                .lineLimit(2)

            Text("A fixed variant is used for all text, so bold and regular look the same. Automatic keeps headings bold.")
                .appFont(11)
                .foregroundStyle(p.muted)
        }
    }

    private func row(_ title: String, font: Font, selected: Bool, action: @escaping () -> Void) -> some View {
        let p = store.palette
        return Button(action: action) {
            HStack {
                Text(title).font(font).foregroundStyle(p.text).lineLimit(1)
                Spacer()
                if selected {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.accent)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? p.surfaceStrong : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
