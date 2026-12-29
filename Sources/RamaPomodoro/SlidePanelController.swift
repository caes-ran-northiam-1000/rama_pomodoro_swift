import SwiftUI
import AppKit
import Carbon.HIToolbox

// MARK: - Panel window

/// Borderless floating panel that can take keyboard focus (needed for text fields).
final class SlidePanel: NSPanel {
    /// Return true when the space bar was handled (start/pause). Only asked when no text field is editing.
    var spaceHandler: (() -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {                  // Esc
        NotificationCenter.default.post(name: .slidePanelEscape, object: nil)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 49, !event.isARepeat,
           event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
           !(firstResponder is NSText),
           spaceHandler?() == true {
            return
        }
        super.sendEvent(event)
    }
}

extension Notification.Name {
    static let slidePanelEscape = Notification.Name("slidePanelEscape")
}

// MARK: - Controller

@MainActor
final class PanelController: ObservableObject {
    static let panelHotKeyID: UInt32 = 1

    @Published var isPinned = false { didSet { applyLevel() } }
    private(set) var isShown = false

    private let store: PomodoroStore
    private let panel: SlidePanel
    private var mouseMonitor: Any?
    private var dwell: DispatchWorkItem?
    private var previousApp: NSRunningApplication?
    private var hotKeyOn = false

    init(store: PomodoroStore) {
        self.store = store
        UserDefaults.standard.register(defaults: [
            "panelEdge": "right", "panelWidth": 420.0, "hoverToOpen": true, "hotkeyEnabled": true
        ])
        panel = SlidePanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 700),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        let host = NSHostingView(rootView: AnyView(
            RootView().environmentObject(store).environmentObject(self)))
        host.wantsLayer = true
        host.layer?.cornerRadius = 16
        host.layer?.masksToBounds = true
        panel.contentView = host

        panel.spaceHandler = { [weak self] in
            guard let self, self.store.tab == .timer || self.store.focusMode else { return false }
            self.store.toggle()
            return true
        }

        // Hide when the user clicks into another app (unless pinned).
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isPinned else { return }
                self.hide(restoreFocus: false)
            }
        }
        // Esc leaves focus mode first, then closes the panel.
        NotificationCenter.default.addObserver(forName: .slidePanelEscape,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.store.focusMode { self.store.focusMode = false } else { self.hide(restoreFocus: true) }
            }
        }
        // Edge trigger and hotkey can each be switched off in Settings.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.applyTriggers() }
        }
        applyTriggers()
    }

    /// Installs or removes the screen-edge mouse listener and the panel shortcut to match Settings.
    /// With both off, only the menu bar icon opens the panel.
    private func applyTriggers() {
        let defaults = UserDefaults.standard

        if defaults.bool(forKey: "hoverToOpen") {
            if mouseMonitor == nil {
                mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
                    Task { @MainActor in self?.handleMouseMove() }
                }
            }
        } else if let m = mouseMonitor {
            NSEvent.removeMonitor(m)
            mouseMonitor = nil
            cancelDwell()
        }

        if defaults.bool(forKey: "hotkeyEnabled") {
            if !hotKeyOn {
                let status = HotKeyCenter.shared.register(id: Self.panelHotKeyID, keyCode: UInt32(kVK_Space),
                                                          modifiers: UInt32(controlKey | optionKey)) { [weak self] in
                    Task { @MainActor in
                        guard UserDefaults.standard.bool(forKey: "hotkeyEnabled") else { return }
                        self?.toggle()
                    }
                }
                hotKeyOn = status == noErr
            }
        } else if hotKeyOn {
            HotKeyCenter.shared.unregister(id: Self.panelHotKeyID)
            hotKeyOn = false
        }
    }

    // MARK: Show / hide

    func toggle() {
        if isShown && isPinned && !NSApp.isActive { bringToFront() }      // pinned but buried: raise it
        else if isShown { hide(restoreFocus: true) }
        else { show() }
    }

    /// Unpinned: floats above everything. Pinned: ordinary window level, so other windows can cover it.
    private func applyLevel() { panel.level = isPinned ? .normal : .statusBar }

    private func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func show(on screen: NSScreen? = nil) {
        guard !isShown else { return }
        let target = screen ?? screenAt(NSEvent.mouseLocation) ?? NSScreen.main ?? NSScreen.screens[0]
        let f = frames(for: target)

        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }
        isShown = true
        applyLevel()
        store.refreshStats()
        panel.setFrame(f.hidden, display: false)
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = store.reduceMotion ? 0 : 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(f.shown, display: true)
        }
    }

    func hide(restoreFocus: Bool) {
        guard isShown else { return }
        isShown = false
        let f = frames(for: panel.screen ?? NSScreen.main ?? NSScreen.screens[0])
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = store.reduceMotion ? 0 : 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(f.hidden, display: true)
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, !self.isShown else { return }
                self.panel.orderOut(nil)
                if restoreFocus { self.previousApp?.activate() }
            }
        })
    }

    // MARK: Geometry

    private var edgeIsRight: Bool {
        (UserDefaults.standard.string(forKey: "panelEdge") ?? "right") == "right"
    }

    private func frames(for screen: NSScreen) -> (shown: NSRect, hidden: NSRect) {
        let vf = screen.visibleFrame
        let width = CGFloat(UserDefaults.standard.double(forKey: "panelWidth"))
        let inset: CGFloat = 8
        let height = vf.height - inset * 2
        let y = vf.minY + inset
        let shownX = edgeIsRight ? vf.maxX - width - inset : vf.minX + inset
        let hiddenX = edgeIsRight ? screen.frame.maxX + 24 : screen.frame.minX - width - 24
        return (NSRect(x: shownX, y: y, width: width, height: height),
                NSRect(x: hiddenX, y: y, width: width, height: height))
    }

    private func screenAt(_ p: NSPoint) -> NSScreen? {
        NSScreen.screens.first {
            p.x >= $0.frame.minX && p.x <= $0.frame.maxX &&
            p.y >= $0.frame.minY && p.y <= $0.frame.maxY
        }
    }

    /// True if no other display sits right next to this edge (so the pointer can't just be crossing monitors).
    private func isOuterEdge(_ screen: NSScreen) -> Bool {
        !NSScreen.screens.contains {
            $0 != screen && (edgeIsRight
                ? abs($0.frame.minX - screen.frame.maxX) < 2
                : abs($0.frame.maxX - screen.frame.minX) < 2)
        }
    }

    // MARK: Edge trigger

    private func handleMouseMove() {
        let needsRaise = isShown && isPinned && !NSApp.isActive
        guard UserDefaults.standard.bool(forKey: "hoverToOpen"),
              !isShown || needsRaise, NSEvent.pressedMouseButtons == 0 else { cancelDwell(); return }
        let loc = NSEvent.mouseLocation
        guard let screen = screenAt(loc) else { cancelDwell(); return }
        let atEdge = edgeIsRight ? loc.x >= screen.frame.maxX - 1 : loc.x <= screen.frame.minX + 1
        let belowMenuBar = loc.y <= screen.visibleFrame.maxY - 4
        guard atEdge, belowMenuBar, isOuterEdge(screen) else { cancelDwell(); return }
        guard dwell == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.dwell = nil
                if self.isShown { self.bringToFront() } else { self.show(on: screen) }
            }
        }
        dwell = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)   // small dwell avoids accidental opens
    }

    private func cancelDwell() { dwell?.cancel(); dwell = nil }
}
