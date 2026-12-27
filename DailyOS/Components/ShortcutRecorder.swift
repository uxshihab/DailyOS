import SwiftUI
import AppKit

/// Click, then press a key combination to set the global shortcut. Esc cancels.
struct ShortcutRecorder: View {
    @Binding var storage: String
    @Environment(AppModel.self) private var app
    @State private var isRecording = false
    @State private var monitor: Any?

    private var combo: KeyCombo? { KeyCombo(storageValue: storage) }

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            Button {
                isRecording ? stop(saving: nil) : start()
            } label: {
                Text(isRecording ? String(localized: "Type shortcut…") : (combo?.displayString ?? String(localized: "Record Shortcut")))
                    .frame(minWidth: 104)
            }
            .buttonStyle(.app(height: 26))
            .overlay {
                RoundedRectangle(cornerRadius: AppButtonStyle.radius(26), style: .continuous)
                    .strokeBorder(Color.dsLink, lineWidth: 2).opacity(isRecording ? 1 : 0)
            }
            .help(isRecording ? String(localized: "Press a key with ⌘, ⌃ or ⌥. Esc cancels.") : String(localized: "Click to record a new shortcut"))
            .accessibilityLabel(isRecording ? String(localized: "Recording shortcut") : String(localized: "Shortcut \(combo?.displayString ?? String(localized: "not set"))"))

            if !isRecording, combo != KeyCombo.standard {
                Button {
                    storage = KeyCombo.standard.storageValue
                    app.applyShortcut()
                } label: { Image(systemName: "arrow.counterclockwise") }
                .buttonStyle(.icon)
                .help("Reset to \(KeyCombo.standard.displayString)")
            }
        }
        .onDisappear { if isRecording { stop(saving: nil) } }
    }

    private func start() {
        isRecording = true
        // Release the current hot key so pressing it again is recorded instead of firing.
        app.suspendShortcut()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            record(event)
            return nil
        }
    }

    private func record(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53, flags.isDisjoint(with: [.command, .control, .option]) {
            stop(saving: nil)
            return
        }
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= KeyCombo.command }
        if flags.contains(.shift) { modifiers |= KeyCombo.shift }
        if flags.contains(.option) { modifiers |= KeyCombo.option }
        if flags.contains(.control) { modifiers |= KeyCombo.control }
        let key = KeyCombo.keyName(forKeyCode: event.keyCode)
            ?? event.charactersIgnoringModifiers?.uppercased().trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let candidate = KeyCombo(keyCode: UInt32(event.keyCode), modifiers: modifiers, key: key)
        guard candidate.isValid else {
            NSSound.beep()
            return
        }
        stop(saving: candidate)
    }

    private func stop(saving newCombo: KeyCombo?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
        if let newCombo { storage = newCombo.storageValue }
        app.applyShortcut()
    }
}
