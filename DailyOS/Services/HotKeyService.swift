import AppKit
import Carbon.HIToolbox
import OSLog

/// Registers one system-wide keyboard shortcut with the Carbon hot key API, which works
/// in the App Sandbox and needs no Accessibility permission.
@MainActor
final class HotKeyService {
    /// Called on the main actor when the shortcut is pressed.
    var onPress: (() -> Void)?

    private(set) var registered: KeyCombo?
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private static weak var current: HotKeyService?
    nonisolated private static let signature: OSType = 0x444F_5348 // "DOSH"
    private let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "HotKey")

    /// Replaces the registered shortcut. Returns `false` if macOS refused it, which usually
    /// means another app already owns that combination.
    @discardableResult
    func register(_ combo: KeyCombo?) -> Bool {
        unregister()
        guard let combo, combo.isValid else { return true }
        installHandlerIfNeeded()

        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            logger.error("Couldn't register \(combo.displayString, privacy: .public): \(status)")
            return false
        }
        hotKeyRef = ref
        registered = combo
        return true
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        registered = nil
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        Self.current = self
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard hotKeyID.signature == HotKeyService.signature else { return OSStatus(eventNotHandledErr) }
            Task { @MainActor in HotKeyService.current?.onPress?() }
            return noErr
        }, 1, &eventType, nil, &handlerRef)
        if status != noErr { logger.error("Couldn't install hot key handler: \(status)") }
    }
}
