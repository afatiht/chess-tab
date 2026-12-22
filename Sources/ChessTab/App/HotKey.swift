import Carbon.HIToolbox

/// Sistem genelinde ⌥⌘S. Carbon kısayolu erişilebilirlik izni istemez.
@MainActor final class HotKey {
    private let action: @MainActor () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(action: @escaping @MainActor () -> Void) { self.action = action }

    var isEnabled: Bool {
        get { hotKey != nil }
        set {
            guard newValue != isEnabled else { return }
            if newValue { register() } else { unregister() }
        }
    }

    private func register() {
        installHandler()
        let id = EventHotKeyID(signature: OSType(0x4348_5442), id: 1) // "CHTB"
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(cmdKey | optionKey), id,
                                         GetApplicationEventTarget(), 0, &reference)
        if status == noErr { hotKey = reference }
    }

    private func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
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
