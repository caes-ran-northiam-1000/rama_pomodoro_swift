import Foundation
import Carbon.HIToolbox

/// Registers any number of global hotkeys with Carbon. No Accessibility permission needed.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlerRef: EventHandlerRef?
    private var installed = false

    private func installIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            DispatchQueue.main.async { HotKeyCenter.shared.handlers[id.id]?() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
    }

    /// Returns `noErr` on success, otherwise a Carbon error (for example when another app owns the shortcut).
    @discardableResult
    func register(id: UInt32, keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) -> OSStatus {
        installIfNeeded()
        unregister(id: id)
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x52414D41), id: id)   // 'RAMA'
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            refs[id] = ref
            handlers[id] = handler
        }
        return status
    }

    func unregister(id: UInt32) {
        if let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
        handlers[id] = nil
    }
}

/// Parses accelerator strings like "CommandOrControl+Alt+P" (the format the old app stored).
struct Accelerator {
    let keyCode: UInt32
    let modifiers: UInt32

    private static let keys: [String: UInt32] = {
        var k: [String: UInt32] = [
            "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
            "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35,
            "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
            "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "8": 28, "0": 29,
            "space": 49, "enter": 36, "return": 36, "tab": 48
        ]
        let f: [UInt32] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        for (i, code) in f.enumerated() { k["f\(i + 1)"] = code }
        return k
    }()

    /// Needs at least one modifier and exactly one key.
    static func parse(_ text: String) -> Accelerator? {
        var mods: UInt32 = 0
        var key: UInt32?
        for part in text.split(separator: "+") {
            let token = part.trimmingCharacters(in: .whitespaces).lowercased()
            switch token {
            case "commandorcontrol", "cmdorctrl", "command", "cmd", "super", "meta": mods |= UInt32(cmdKey)
            case "control", "ctrl": mods |= UInt32(controlKey)
            case "alt", "option": mods |= UInt32(optionKey)
            case "shift": mods |= UInt32(shiftKey)
            default:
                guard let code = keys[token], key == nil else { return nil }
                key = code
            }
        }
        guard let key, mods != 0 else { return nil }
        return Accelerator(keyCode: key, modifiers: mods)
    }
}
