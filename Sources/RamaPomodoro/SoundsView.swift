import SwiftUI

struct SoundsView: View {
    @EnvironmentObject private var store: PomodoroStore
    @State private var volume = 0.5
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        let p = store.palette
        let prefs = store.data.prefs
        let off = prefs.ambientSound == AmbientKind.off.rawValue

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Focus sounds").appFont(20, .semibold).foregroundStyle(p.text)
                Text("Sounds are generated on your device and play while the timer runs. Choosing one plays a short preview.")
                    .appFont(12).foregroundStyle(p.muted)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(AmbientKind.allCases) { kind in
                        let selected = prefs.ambientSound == kind.rawValue
                        Button { choose(kind) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(kind.label).appFont(14, .semibold).foregroundStyle(p.text)
                                Text(kind.blurb).appFont(11).foregroundStyle(p.muted)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12)
                                .fill(selected ? p.accent.opacity(0.16) : p.surface)
                                .overlay(RoundedRectangle(cornerRadius: 12)
                                    .stroke(selected ? p.accent : p.border, lineWidth: selected ? 1.5 : 1)))
                            .contentShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }

                Card {
                    HStack {
                        Text("Volume").appFont(13).foregroundStyle(p.text)
                        Spacer()
                        Text("\(Int((volume * 100).rounded()))%").monospacedDigit().appFont(12).foregroundStyle(p.muted)
                    }
                    Slider(value: $volume, in: 0...1)
                        .tint(p.accent)
                        .disabled(off)
                        .onChange(of: volume) { newValue in
                            store.setAmbientVolumeLive(newValue)
                            saveTask?.cancel()
                            saveTask = Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 400_000_000)
                                guard !Task.isCancelled else { return }
                                store.patchPrefs { $0.ambientVolume = newValue }
                            }
                        }
                    Button("Preview") { store.previewAmbient(volume: volume) }
                        .pomodoroStyle(p, small: true)
                        .disabled(off).opacity(off ? 0.5 : 1)
                }

                Card {
                    ToggleRow(label: "Keep sound playing during breaks",
                              isOn: Binding(get: { store.data.prefs.ambientDuringBreaks },
                                            set: { v in store.patchPrefs { $0.ambientDuringBreaks = v } }))
                }
            }
            .padding(.vertical, 4)
        }
        .onAppear { volume = store.data.prefs.ambientVolume }
    }

    private func choose(_ kind: AmbientKind) {
        store.patchPrefs { $0.ambientSound = kind.rawValue }
        if kind != .off { store.previewAmbient(kind: kind, volume: volume) }
    }
}
