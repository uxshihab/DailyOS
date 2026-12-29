import SwiftUI
import SwiftData

@main
struct DayglimApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    private var app: AppModel { appDelegate.app }

    var body: some Scene {
        WindowGroup("Dayglim", id: "main") {
            RootView()
                .environment(app)
                .modelContainer(app.container)
                .frame(minWidth: 920, minHeight: 620)
        }
        .defaultSize(width: 1_240, height: 820)
        .windowToolbarStyle(.unified)
        .commands { AppCommands(app: app) }

        Settings {
            SettingsView()
                .environment(app)
                .modelContainer(app.container)
                .frame(width: 580, height: 680)
        }
    }
}
