import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: PomodoroStore
    @State private var s = TimerSettings()
    @State private var prefs = Preferences()

    @AppStorage("panelEdge") private var panelEdge = "right"
    @AppStorage("panelWidth") private var panelWidth = 420.0
    @AppStorage("hoverToOpen") private var hoverToOpen = true
    @AppStorage("hotkeyEnabled") private var hotkeyEnabled = true

    private var dirty: Bool { s != store.data.settings || prefs != store.data.prefs }

    var body: some View {
        let p = store.palette

        VStack(spacing: 8) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Settings").appFont(20, .semibold).foregroundStyle(p.text)

                    Card(title: "Timer") {
                        stepper("Focus", value: $s.workMinutes, range: 1...600, unit: "min")
                        stepper("Short break", value: $s.shortBreakMinutes, range: 1...60, unit: "min")
                        stepper("Long break", value: $s.longBreakMinutes, range: 1...120, unit: "min")
                        stepper("Sessions before a long break", value: $s.longBreakInterval, range: 1...12, unit: "")
                        ToggleRow(label: "Start breaks automatically", isOn: $s.autoStartBreaks)
                        ToggleRow(label: "Start focus sessions automatically", isOn: $s.autoStartWork)
                    }

                    Card(title: "Goals") {
                        stepper("Daily goal", value: $prefs.dailyGoal, range: 1...20, unit: "sessions")
                    }

                    Card(title: "Notifications and menu bar") {
                        ToggleRow(label: "Notify me when a phase ends", isOn: $prefs.notificationsEnabled)
                        ToggleRow(label: "Hide the panel while a focus session runs", isOn: $prefs.quietFocus)
                        ToggleRow(label: "Show the countdown in the menu bar", isOn: $prefs.showTimeInMenuBar)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Global shortcut to start or pause").appFont(13).foregroundStyle(p.text)
                            TextField("CommandOrControl+Alt+P", text: $prefs.globalShortcut)
                                .textFieldStyle(.plain)
                                .appFont(13).foregroundStyle(p.text)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 9).fill(p.inputBg)
                                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(p.border, lineWidth: 1)))
                            Text("Leave empty to turn it off. On a Mac, CommandOrControl means ⌘. Example: Control+Shift+Space")
                                .appFont(11).foregroundStyle(p.muted)
                        }
                    }

                    Card(title: "Appearance") {
                        HStack {
                            Text("Theme").appFont(13).foregroundStyle(p.text)
                            Spacer()
                            Picker("Theme", selection: $prefs.theme) {
                                ForEach(ThemeID.allCases) { Text($0.label).tag($0.rawValue) }
                            }
                            .labelsHidden().controlSize(.small).frame(width: 160)
                        }
                        HStack {
                            Text("Accent color").appFont(13).foregroundStyle(p.text)
                            Spacer()
                            HStack(spacing: 8) {
                                ForEach(AccentID.allCases) { accent in
                                    let swatch = Palette.make(theme: ThemeID(rawValue: prefs.theme) ?? .night, accent: accent).accent
                                    Button { prefs.accentColor = accent.rawValue } label: {
                                        Circle().fill(swatch).frame(width: 20, height: 20)
                                            .overlay(Circle().stroke(p.text, lineWidth: prefs.accentColor == accent.rawValue ? 2 : 0).padding(-3))
                                    }
                                    .buttonStyle(.plain)
                                    .help(accent.label)
                                }
                            }
                        }
                        ToggleRow(label: "Reduce motion", isOn: $prefs.reducedMotion)
                    }

                    FontSettingsSection()

                    Card(title: "Side panel") {
                        Picker("Screen edge", selection: $panelEdge) {
                            Text("Right").tag("right")
                            Text("Left").tag("left")
                        }
                        .pickerStyle(.segmented).labelsHidden()

                        ToggleRow(label: "Open when pointer touches the edge", isOn: $hoverToOpen)
                        ToggleRow(label: "Open with shortcut (⌃⌥Space)", isOn: $hotkeyEnabled)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Width: \(Int(panelWidth)) pt").appFont(12).foregroundStyle(p.muted)
                            Slider(value: $panelWidth, in: 340...600, step: 10).tint(p.accent)
                        }
                        Text(!hoverToOpen && !hotkeyEnabled
                             ? "Menu bar icon only: click the icon to open or close the panel."
                             : "The menu bar icon always works. Esc or clicking another app closes the panel.")
                            .appFont(11).foregroundStyle(p.muted)
                    }

                    Card(title: "About") {
                        Text("Rama Northpoint Pomodoro 2.0 · native macOS app")
                            .appFont(12).foregroundStyle(p.muted)
                        Text("History and settings are stored in ~/Library/Application Support/com.ramapomodoroapp.rama/")
                            .appFont(11).foregroundStyle(p.muted)
                    }
                }
                .padding(.vertical, 4)
            }

            HStack {
                Spacer()
                Button("Discard") { s = store.data.settings; prefs = store.data.prefs }
                    .pomodoroStyle(p).disabled(!dirty).opacity(dirty ? 1 : 0.5)
                Button("Save changes") { save() }
                    .pomodoroStyle(p, .primary).disabled(!dirty).opacity(dirty ? 1 : 0.5)
            }
        }
        .onAppear { s = store.data.settings; prefs = store.data.prefs }
        .onChange(of: store.data.settings) { s = $0 }
        .onChange(of: store.data.prefs) { prefs = $0 }
    }

    private func save() {
        do {
            try store.updateSettings(s, prefs: prefs)
            store.flash("Saved")
        } catch {
            store.flash(error.localizedDescription)
        }
    }

    private func stepper(_ label: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        let p = store.palette
        return Stepper(value: value, in: range) {
            HStack {
                Text(label).appFont(13).foregroundStyle(p.text)
                Spacer()
                Text(unit.isEmpty ? "\(value.wrappedValue)" : "\(value.wrappedValue) \(unit)")
                    .monospacedDigit().appFont(12).foregroundStyle(p.muted)
            }
        }
        .controlSize(.small)
    }
}
