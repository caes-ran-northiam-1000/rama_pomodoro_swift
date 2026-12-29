import SwiftUI
import AppKit
import UserNotifications

enum AppTab: String, CaseIterable, Identifiable {
    case timer, tasks, stats, sounds, settings
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .timer: return "timer"
        case .tasks: return "checklist"
        case .stats: return "chart.bar.fill"
        case .sounds: return "waveform"
        case .settings: return "gearshape.fill"
        }
    }
}

/// App state: the timer, history, tasks, preferences, sounds and notifications.
/// This replaces the Rust backend (lib.rs) of the previous Tauri app.
@MainActor
final class PomodoroStore: ObservableObject {
    static let timerHotKeyID: UInt32 = 2

    @Published private(set) var snapshot: Snapshot
    @Published private(set) var data: Persisted
    @Published private(set) var stats: Stats = .empty
    @Published private(set) var lastExport: URL?
    @Published var currentTask = ""
    @Published var tab: AppTab = .timer
    @Published var focusMode = false
    @Published var notice: String?

    /// Wired by the app delegate: quiet focus hides the panel while a focus session runs.
    var onQuietFocusStart: (() -> Void)?
    var onQuietFocusEnd: (() -> Void)?

    private var engine: TimerEngine
    private let fileURL: URL
    private var ticker: Timer?
    private var activity: NSObjectProtocol?
    private let ambient = AmbientPlayer()
    private let chime = ChimePlayer()
    private var noticeWork: DispatchWorkItem?

    // MARK: Setup

    nonisolated static func defaultFileURL() -> URL {
        // Same folder and file name as the Tauri version, so existing history carries over.
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("com.ramapomodoroapp.rama", isDirectory: true)
            .appendingPathComponent("rama-northpoint-pomodoro.json")
    }

    init(fileURL: URL = PomodoroStore.defaultFileURL()) {
        self.fileURL = fileURL
        let loaded = Persisted.load(from: fileURL)
        data = loaded
        engine = TimerEngine(settings: loaded.settings)
        snapshot = engine.snapshot
        stats = loaded.stats()
        if !loaded.prefs.globalShortcut.isEmpty { _ = registerShortcut(loaded.prefs.globalShortcut) }
        syncAmbient()
    }

    // MARK: Derived

    var palette: Palette {
        Palette.make(theme: ThemeID(rawValue: data.prefs.theme) ?? .night,
                     accent: AccentID(rawValue: data.prefs.accentColor) ?? .teal)
    }

    var reduceMotion: Bool {
        data.prefs.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    var clockText: String { Self.clock(snapshot.remainingSecs) }

    static func clock(_ secs: Int) -> String {
        let h = secs / 3600, m = (secs % 3600) / 60, s = secs % 60
        return h > 0 ? String(format: "%02d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    var menuBarTitle: String {
        guard data.prefs.showTimeInMenuBar, snapshot.status != .idle else { return "" }
        return " " + Self.clock(snapshot.remainingSecs)
    }

    var tooltip: String {
        "\(Self.clock(snapshot.remainingSecs)) · \(snapshot.phase.label) — Rama Northpoint Pomodoro"
    }

    func refreshStats() { stats = data.stats() }

    // MARK: Timer controls

    func start() {
        engine.start()
        publish()
        if snapshot.phase == .work, snapshot.status == .running, data.prefs.quietFocus {
            onQuietFocusStart?()
        }
    }

    func pause() { engine.pause(); publish() }

    func toggle() { snapshot.status == .running ? pause() : start() }

    func reset() { engine.reset(); publish() }

    func skip() {
        let t = engine.skip()
        handle(t, natural: false)
        publish()
    }

    private func publish() {
        let next = engine.snapshot
        if next != snapshot { snapshot = next }
        syncTicker()
        syncAmbient()
    }

    private func syncTicker() {
        if snapshot.status == .running {
            guard ticker == nil else { return }
            let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.onTick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
            // Keeps macOS from throttling the timer while the app is in the background.
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                             reason: "Pomodoro timer is running")
        } else {
            ticker?.invalidate()
            ticker = nil
            if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
        }
    }

    private func onTick() {
        if let t = engine.tick() { handle(t, natural: true) }
        publish()
        if stats.computedFor != DayKey.today { refreshStats() }
    }

    /// Shared side effects for a phase change: history, notification, sound, window and announcement.
    private func handle(_ t: Transition, natural: Bool) {
        if t.completedFocus {
            data.recordFocus(minutes: t.focusMinutes, task: currentTask)
            persist()
        }
        if natural && data.prefs.notificationsEnabled { notify(t) }
        if t.finished == .work && data.prefs.quietFocus { onQuietFocusEnd?() }
        chime.play()
        let message = t.finished == .work ? "Focus complete. Break time." : "Break over. Ready to focus."
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: message,
                                        .priority: NSAccessibilityPriorityLevel.high.rawValue])
        refreshStats()
    }

    // MARK: Notifications

    private var canNotify: Bool { Bundle.main.bundleIdentifier != nil }

    func requestNotificationPermission() {
        guard canNotify else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
    }

    private func notify(_ t: Transition) {
        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        if t.finished == .work {
            content.title = "Focus complete"
            content.body = "\(t.focusMinutes) min logged. Time for a break."
        } else {
            content.title = "Break over"
            content.body = "Ready for your next focus session?"
        }
        UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // MARK: Task name

    func setTask(_ task: String) { currentTask = String(task.prefix(120)) }

    // MARK: Settings

    func updateSettings(_ settings: TimerSettings, prefs: Preferences) throws {
        let settings = settings.sanitized()
        let prefs = prefs.sanitized()
        if prefs.globalShortcut != data.prefs.globalShortcut {
            try applyShortcut(old: data.prefs.globalShortcut, new: prefs.globalShortcut)
        }
        let notificationsTurnedOn = prefs.notificationsEnabled && !data.prefs.notificationsEnabled
        data.settings = settings
        data.prefs = prefs
        try data.save(to: fileURL)
        engine.setSettings(settings)
        publish()
        refreshStats()
        if notificationsTurnedOn { requestNotificationPermission() }
    }

    /// Quick change of a few preferences (sounds, theme…). Shows "Saved" only when asked to.
    func patchPrefs(showSaved: Bool = false, _ patch: (inout Preferences) -> Void) {
        var p = data.prefs
        patch(&p)
        do {
            try updateSettings(data.settings, prefs: p)
            if showSaved { flash("Saved") }
        } catch {
            flash(error.localizedDescription)
        }
    }

    func setWorkMinutes(_ minutes: Int) {
        var s = data.settings
        s.workMinutes = minutes
        do { try updateSettings(s, prefs: data.prefs) } catch { flash(error.localizedDescription) }
    }

    private func registerShortcut(_ text: String) -> OSStatus {
        guard let acc = Accelerator.parse(text) else { return -1 }
        return HotKeyCenter.shared.register(id: Self.timerHotKeyID, keyCode: acc.keyCode, modifiers: acc.modifiers) {
            [weak self] in
            Task { @MainActor in self?.toggle() }
        }
    }

    /// Registers a new global shortcut, rolling back to the old one if it fails.
    private func applyShortcut(old: String, new: String) throws {
        HotKeyCenter.shared.unregister(id: Self.timerHotKeyID)
        guard !new.isEmpty else { return }
        guard Accelerator.parse(new) != nil else {
            if !old.isEmpty { _ = registerShortcut(old) }
            throw StoreError.message("Could not understand shortcut \"\(new)\". Example: CommandOrControl+Alt+P")
        }
        if registerShortcut(new) != noErr {
            if !old.isEmpty { _ = registerShortcut(old) }
            throw StoreError.message("Could not register shortcut \"\(new)\". Another app may be using it.")
        }
    }

    // MARK: Sounds

    private var ambientKind: AmbientKind { AmbientKind(rawValue: data.prefs.ambientSound) ?? .off }

    private func syncAmbient() {
        ambient.configure(kind: ambientKind, volume: data.prefs.ambientVolume)
        let audible = snapshot.status == .running && (snapshot.phase == .work || data.prefs.ambientDuringBreaks)
        ambient.setActive(audible)
    }

    func previewAmbient(kind: AmbientKind? = nil, volume: Double? = nil) {
        ambient.configure(kind: kind ?? ambientKind, volume: volume ?? data.prefs.ambientVolume)
        ambient.preview()
    }

    /// Live volume change while dragging the slider; the value is saved separately.
    func setAmbientVolumeLive(_ volume: Double) {
        ambient.configure(kind: ambientKind, volume: volume)
    }

    // MARK: Tasks

    func addTask(_ title: String) { data.addTask(title); persist() }
    func updateTask(id: String, title: String) { data.updateTask(id: id, title: title); persist() }
    func deleteTask(id: String) { data.deleteTask(id: id); persist() }
    func toggleTask(id: String) { data.toggleTask(id: id); persist() }

    // MARK: Export

    func exportData(format: String) {
        do {
            let content = try data.export(format: format)
            let dir = fileURL.deletingLastPathComponent().appendingPathComponent("exports", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyyMMdd-HHmmss"
            let file = dir.appendingPathComponent("rama-focus-\(f.string(from: Date())).\(format == "json" ? "json" : "csv")")
            try content.write(to: file, atomically: true, encoding: .utf8)
            lastExport = file
            flash("Exported to \(file.lastPathComponent)")
        } catch {
            flash(error.localizedDescription)
        }
    }

    func revealLastExport() {
        if let url = lastExport { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    // MARK: Helpers

    private func persist() {
        do { try data.save(to: fileURL) } catch { flash("Could not save: \(error.localizedDescription)") }
    }

    func flash(_ message: String) {
        notice = message
        noticeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.notice = nil }
        }
        noticeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: work)
    }
}
