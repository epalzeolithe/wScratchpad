import AppKit
import Carbon.HIToolbox

/// Raccourci clavier global (Carbon : aucune permission d'accessibilité requise).
final class HotKeyManager {
    static let shared = HotKeyManager()
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func registerFromPreferences() {
        let d = UserDefaults.standard
        register(code: d.integer(forKey: Pref.hotKeyCode), mods: d.integer(forKey: Pref.hotKeyMods))
    }

    func unregister() { if let ref { UnregisterEventHotKey(ref); self.ref = nil } }

    func register(code: Int, mods: Int) {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { DrawerController.shared.toggle() } }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        let id = EventHotKeyID(signature: OSType(0x7753_4350), id: 1) // 'wSCP'
        RegisterEventHotKey(UInt32(code), UInt32(mods), id, GetApplicationEventTarget(), 0, &ref)
    }

    /// Libellé lisible d'un raccourci, ex. « ⌥Espace ».
    static func label(code: Int, mods: Int) -> String {
        var s = ""
        if mods & controlKey != 0 { s += "⌃" }
        if mods & optionKey != 0 { s += "⌥" }
        if mods & shiftKey != 0 { s += "⇧" }
        if mods & cmdKey != 0 { s += "⌘" }
        let names: [Int: String] = [kVK_Space: "Espace", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋", kVK_Delete: "⌫",
                                    kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        if let n = names[code] { return s + n }
        if let f = fKeys.firstIndex(of: code) { return s + "F\(f + 1)" }
        return s + (keyChar(code) ?? "?")
    }

    static let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12]

    private static func keyChar(_ code: Int) -> String? {
        guard let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = unsafeBitCast(ptr, to: CFData.self)
        let data = CFDataGetBytePtr(layout)
        var dead: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var len = 0
        let status = data!.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &len, &chars)
        }
        return status == noErr && len > 0 ? String(utf16CodeUnits: chars, count: len).uppercased() : nil
    }

    static func carbonMods(_ f: NSEvent.ModifierFlags) -> Int {
        var m = 0
        if f.contains(.command) { m |= cmdKey }
        if f.contains(.option) { m |= optionKey }
        if f.contains(.control) { m |= controlKey }
        if f.contains(.shift) { m |= shiftKey }
        return m
    }
}
