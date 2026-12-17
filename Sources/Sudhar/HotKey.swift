import Carbon.HIToolbox
import SudharCore

/// Registers one system-wide keyboard shortcut.
///
/// Uses the Carbon hot key API: it needs no extra permission, and other apps never
/// see the key press, so the shortcut cannot type into the user's document.
@MainActor
final class HotKey {
    private let action: @MainActor () -> Void
    private var reference: EventHotKeyRef?

    init(action: @escaping @MainActor () -> Void) {
        self.action = action

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The app keeps this object until it quits, so the handler is never removed.
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let address = UInt(bitPattern: context)
                MainActor.assumeIsolated {
                    let pointer = UnsafeRawPointer(bitPattern: address)!
                    Unmanaged<HotKey>.fromOpaque(pointer).takeUnretainedValue().action()
                }
                return noErr
            },
            1, &eventType, Unmanaged.passUnretained(self).toOpaque(), nil
        )
    }

    /// Replaces the current shortcut. Returns false if another app already uses the new one.
    func register(_ shortcut: Shortcut) -> Bool {
        unregister()
        let id = EventHotKeyID(signature: OSType(0x5250_4852), id: 1) // "RPHR"
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode), shortcut.carbonModifiers, id, GetApplicationEventTarget(), 0, &reference
        )
        return status == noErr
    }

    func unregister() {
        if let reference { UnregisterEventHotKey(reference) }
        reference = nil
    }
}
