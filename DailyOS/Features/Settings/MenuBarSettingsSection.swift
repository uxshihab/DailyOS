import SwiftUI

/// Settings → Menu Bar: the status item, its label, the Dock icon and the global shortcut.
struct MenuBarSettingsSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.showMenuBarItem) private var showMenuBarItem = true
    @AppStorage(Prefs.keepReport) private var keepsReport = false
    @AppStorage(Prefs.menuBarLabel) private var menuBarLabel = MenuBarLabelStyle.nextReminder.rawValue
    @AppStorage(Prefs.showInDock) private var showInDock = true
    @AppStorage(Prefs.globalShortcutEnabled) private var shortcutEnabled = true
    @AppStorage(Prefs.globalShortcut) private var shortcut = KeyCombo.standard.storageValue

    var body: some View {
        Section {
            Toggle("Show Dayglim in the menu bar", isOn: $showMenuBarItem)
            Picker("Menu bar shows", selection: $menuBarLabel) {
                ForEach(MenuBarLabelStyle.allCases.filter { keepsReport || !$0.needsReport || $0.rawValue == menuBarLabel }) { Text($0.title).tag($0.rawValue) }
            }
            .disabled(!showMenuBarItem)
            Toggle("Show Dock icon", isOn: $showInDock)
                .disabled(!showMenuBarItem)
            Toggle("Global shortcut", isOn: $shortcutEnabled)
            LabeledContent("Shortcut") {
                ShortcutRecorder(storage: $shortcut)
            }
            .disabled(!shortcutEnabled)
            if shortcutEnabled && app.shortcutRegistrationFailed {
                Label("Another app is already using this shortcut. Record a different one.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("Menu Bar")
        } footer: {
            Text(footer)
        }
        .onChange(of: showMenuBarItem) { _, shown in
            // Without the menu bar item the Dock icon is the only way back in.
            if !shown { showInDock = true }
            app.applyMenuBarSettings()
        }
        .onChange(of: showInDock) { _, _ in app.applyMenuBarSettings() }
        .onChange(of: menuBarLabel) { _, _ in app.menuBar?.redraw() }
        .onChange(of: shortcutEnabled) { _, _ in app.applyShortcut() }
    }

    private var footer: String {
        var lines: [String] = []
        if shortcutEnabled, let combo = KeyCombo(storageValue: shortcut) {
            lines.append(showMenuBarItem ? String(localized: "Press \(combo.displayString) in any app to open the Dayglim panel.")
                                         : String(localized: "Press \(combo.displayString) in any app to bring up Dayglim."))
        }
        if !showInDock {
            lines.append(String(localized: "Without a Dock icon, Dayglim starts in the menu bar and stays out of ⌘-Tab. Open the main window from the panel."))
        } else if !showMenuBarItem {
            lines.append(String(localized: "The Dock icon can be hidden only while Dayglim is in the menu bar."))
        }
        return lines.joined(separator: " ")
    }
}
