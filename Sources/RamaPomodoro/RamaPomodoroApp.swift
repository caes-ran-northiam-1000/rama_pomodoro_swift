import SwiftUI
import AppKit
import Combine
import UserNotifications

@main
struct RamaPomodoroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }   // no regular window; the UI lives in the slide-over panel
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let store = PomodoroStore()
    private var controller: PanelController!
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()
        controller = PanelController(store: store)

        // Quiet focus: hide the panel when a focus session starts, bring it back when it ends.
        store.onQuietFocusStart = { [weak self] in self?.controller.hide(restoreFocus: true) }
        store.onQuietFocusEnd = { [weak self] in self?.controller.show() }

        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
            if store.data.prefs.notificationsEnabled { store.requestNotificationPermission() }
        }

        setupStatusItem()
        store.objectWillChange
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refreshStatusItem() } }
            .store(in: &cancellables)

        controller.show()
    }

    // Show banners even while the app is frontmost.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler:
                                                @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }

    // MARK: Menu bar item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Pomodoro")
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            button.target = self
            button.action = #selector(statusClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        refreshStatusItem()
    }

    private func refreshStatusItem() {
        guard let button = statusItem?.button else { return }
        button.title = store.menuBarTitle
        button.toolTip = store.tooltip
    }

    /// Left click toggles the panel. Right click (or Control-click) opens the timer menu.
    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            let running = store.snapshot.status == .running
            menu.addItem(item(running ? "Pause" : "Start", #selector(toggleTimer)))
            menu.addItem(item("Skip phase", #selector(skipPhase)))
            menu.addItem(item("Reset", #selector(resetTimer)))
            menu.addItem(.separator())
            menu.addItem(item("Show / Hide Panel", #selector(togglePanel)))
            menu.addItem(.separator())
            menu.addItem(item("Quit", #selector(quit), key: "q"))
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            controller.toggle()
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func toggleTimer() { store.toggle() }
    @objc private func skipPhase() { store.skip() }
    @objc private func resetTimer() { store.reset() }
    @objc private func togglePanel() { controller.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }

    /// Accessory apps have no main menu by default, which breaks ⌘C / ⌘V / ⌘A in text fields.
    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit"); editItem.submenu = edit
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
    }
}
