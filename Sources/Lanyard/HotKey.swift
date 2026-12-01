import AppKit
import Carbon.HIToolbox

/// The shortcuts Lanyard offers for opening the panel from anywhere.
enum Shortcut: String, CaseIterable, Identifiable {
    case off, controlOptionCommandL, controlOptionCommandG, controlOptionSpace

    var id: String { rawValue }

    /// The default avoids ⌥⌘L, which is Safari's Downloads; a global hotkey would take it over.
    static let standard = Shortcut.controlOptionCommandL

    var label: String {
        switch self {
        case .off: "Off"
        case .controlOptionCommandL: "⌃⌥⌘L"
        case .controlOptionCommandG: "⌃⌥⌘G"
        case .controlOptionSpace: "⌃⌥Space"
        }
    }

    fileprivate var key: (code: UInt32, modifiers: UInt32)? {
        switch self {
        case .off: nil
        case .controlOptionCommandL: (UInt32(kVK_ANSI_L), UInt32(controlKey | optionKey | cmdKey))
        case .controlOptionCommandG: (UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey | cmdKey))
        case .controlOptionSpace: (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        }
    }

    static var saved: Shortcut {
        Shortcut(rawValue: UserDefaults.standard.string(forKey: "shortcut") ?? "") ?? .standard
    }
}

/// A system-wide hotkey that opens the menu bar panel.
@MainActor final class HotKey {
    static let shared = HotKey()
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Registers `shortcut`. Returns false when another app already holds it.
    @discardableResult
    func apply(_ shortcut: Shortcut) -> Bool {
        UserDefaults.standard.set(shortcut.rawValue, forKey: "shortcut")
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        guard let key = shortcut.key else { return true }
        installHandler()
        let id = EventHotKeyID(signature: OSType(0x4C4E5944), id: 1)  // "LNYD"
        let status = RegisterEventHotKey(key.code, key.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        return status == noErr
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { togglePanel() } }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}

/// Opens or closes the panel, as a click on the menu bar item does.
@MainActor func togglePanel() { StatusController.shared.toggle() }
