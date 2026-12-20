import AppKit
import Carbon.HIToolbox

/// One system-wide keyboard shortcut. Carbon's hot keys need no permission and
/// take the key press before the app in front sees it.
@MainActor
final class GlobalHotKey {
    var onPress: () -> Void = {}

    /// Tells this shortcut's key presses from the others' (each one's handler
    /// sees every hot key Fortify registered).
    private let id: UInt32
    /// For the log.
    private let name: String
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(id: UInt32, name: String) {
        self.id = id
        self.name = name
    }

    /// Replaces the current shortcut; nil turns it off. False if macOS refused it.
    @discardableResult
    func register(_ combo: KeyCombo?) -> Bool {
        unregister()
        guard let combo else { return true }
        installHandler()
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, hotKeyID, GetEventDispatcherTarget(), 0, &hotKey)
        guard status == noErr else {
            lockLog.error("Couldn't register the \(self.name, privacy: .public) shortcut \(combo.display, privacy: .public): \(status)")
            hotKey = nil
            return false
        }
        return true
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var pressedID = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &pressedID
            )
            guard status == noErr, pressedID.signature == GlobalHotKey.signature else {
                return OSStatus(eventNotHandledErr)
            }
            // Carbon delivers hot keys on the main thread.
            return MainActor.assumeIsolated {
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                // Another of our shortcuts: pass it on to its own handler.
                guard pressedID.id == hotKey.id else { return OSStatus(eventNotHandledErr) }
                hotKey.onPress()
                return noErr
            }
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// 'FMML': Fortify Lock.
    private nonisolated static let signature: OSType = 0x464D_4D4C
}
