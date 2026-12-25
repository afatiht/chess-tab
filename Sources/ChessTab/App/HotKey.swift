import Carbon
import ChessPlay
import Foundation

/// Sistem genelinde klavye kısayolu. Carbon kısayolu erişilebilirlik izni istemez.
@MainActor final class HotKey {
    private let action: @MainActor () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var current: PanelShortcut?

    init(action: @escaping @MainActor () -> Void) { self.action = action }

    /// Kısayolu değiştirir; nil kapatır. macOS tuşu vermezse false döner.
    func use(_ shortcut: PanelShortcut?) -> Bool {
        if shortcut != current || hotKey == nil {
            unregister()
            if let shortcut { register(shortcut) }
        }
        current = shortcut
        return shortcut == nil || hotKey != nil
    }

    private func register(_ shortcut: PanelShortcut) {
        installHandler()
        let code = shortcut.keyCode ?? Self.keyCode(typing: shortcut.key.lowercased()) ?? kVK_ANSI_S
        var modifiers = 0
        if shortcut.control { modifiers |= controlKey }
        if shortcut.option { modifiers |= optionKey }
        if shortcut.shift { modifiers |= shiftKey }
        if shortcut.command { modifiers |= cmdKey }
        let id = EventHotKeyID(signature: OSType(0x4348_5442), id: 1) // "CHTB"
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(code), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &reference)
        if status == noErr { hotKey = reference }
    }

    private func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }

    /// Etkin klavye düzeninde `letter` yazan tuş. Türkçe F klavyede S, Q klavyedeki yerinde değildir.
    private static func keyCode(typing letter: String) -> Int? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return layout.withUnsafeBytes { bytes -> Int? in
            guard let table = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<51).first { code in
                var deadKeys: UInt32 = 0
                var length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(table, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()), 0,
                                            &deadKeys, characters.count, &length, &characters)
                return status == noErr && String(utf16CodeUnits: characters, count: length) == letter
            }
        }
    }

    /// Uygulama boyunca yaşar; yalnızca kısayol kaydı açılıp kapanır.
    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, data in
            guard let data else { return OSStatus(eventNotHandledErr) }
            let key = Unmanaged<HotKey>.fromOpaque(data).takeUnretainedValue()
            MainActor.assumeIsolated { key.action() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
