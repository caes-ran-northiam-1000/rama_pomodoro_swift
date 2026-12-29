# Rama Northpoint Pomodoro (native macOS, SlidePad-style)

A native Swift/SwiftUI rewrite of the Tauri + React app. Same features, same data file, but it now lives in a
slide-over panel on the edge of your screen instead of a window.

- Bundle identifier: `com.ramapomodoroapp.rama` · Version 2.0.0 · macOS 13+

## Build

```bash
./build.sh          # builds build/Rama Northpoint Pomodoro.app (+ zip)
swift test          # timer engine, storage and shortcut parser tests
```

## Using it

- Push the pointer against the right screen edge (hold briefly), press **⌃⌥Space**, or click the menu bar icon to slide the panel in.
- Click another app or press Esc to hide it. The pin button makes it behave like a normal window.
- The menu bar item shows the live countdown. Right-click it for Start/Pause, Skip, Reset and Quit.
- **Space** starts or pauses on the Timer tab and in focus mode (not while typing). Esc leaves focus mode first.
- Global timer shortcut: default **⌘⌥P** (editable in Settings; same accelerator format as before).

## What moved from the old app

| Old (Tauri) | New (Swift) |
| --- | --- |
| `timer.rs` | `TimerEngine.swift` (now uses wall-clock time, so sleep and App Nap cannot make it drift) |
| `storage.rs` | `Persistence.swift` (same JSON schema; existing history loads unchanged) |
| `lib.rs` commands, ticker, notifications, shortcut | `PomodoroStore.swift`, `HotKeys.swift` |
| `ambient.ts`, `sound.ts` | `Audio.swift` (AVAudioEngine synth: rain, forest, pad, cafe, white, brown, chime) |
| React views + CSS themes | SwiftUI views + `Theme.swift` (Night, Daylight, High contrast, 5 accents) |
| Tray icon + window | Menu bar item + slide-over panel (`SlidePanelController.swift`) |

Changes worth knowing: there is no window, so "close to tray" no longer applies (the preference is kept in the file so
nothing is lost). "Hide the window while a focus session runs" now hides the panel. New: font picker, side-panel
settings (edge, width, edge trigger and shortcut switches), countdown in the menu bar.

## Data

`~/Library/Application Support/com.ramapomodoroapp.rama/rama-northpoint-pomodoro.json` (exports go to `exports/`
in the same folder). This is the same location the Tauri version used.
