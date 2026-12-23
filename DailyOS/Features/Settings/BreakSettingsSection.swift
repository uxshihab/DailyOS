import SwiftUI

/// Settings → Guided Breaks.
struct BreakSettingsSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.guidedBreaks) private var guidedBreaks = true
    @AppStorage(Prefs.eyeBreakSeconds) private var eyeSeconds = 20
    @AppStorage(Prefs.movementBreakSeconds) private var movementSeconds = 120

    var body: some View {
        Section {
            Toggle("Offer a guided break", isOn: $guidedBreaks)
            Group {
                Picker("Eye breaks", selection: $eyeSeconds) {
                    ForEach(BreakGuide.eyeOptions, id: \.self) { Text(length($0)).tag($0) }
                }
                Picker("Stretch breaks", selection: $movementSeconds) {
                    ForEach(BreakGuide.movementOptions, id: \.self) { Text(length($0)).tag($0) }
                }
                HStack {
                    Spacer()
                    Button("Try It") { app.previewBreak() }
                }
            }
            .disabled(!guidedBreaks)
        } header: {
            Text("Guided Breaks")
        } footer: {
            Text("Eye care, stretching and breathing popups get a Start button. It fills the screen with a countdown, then marks the reminder done. Press Esc to leave early.")
        }
    }

    private func length(_ seconds: Int) -> String {
        seconds < 60 ? String(localized: "\(seconds) seconds") : (seconds == 60 ? String(localized: "1 minute") : String(localized: "\(seconds / 60) minutes"))
    }
}
