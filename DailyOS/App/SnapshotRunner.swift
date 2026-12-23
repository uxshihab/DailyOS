#if DEBUG
import AppKit
import SwiftUI

/// Debug launch arguments.
/// - `--demo`: in-memory sample data, no system notifications or permission prompts.
/// - `--snapshots`: also renders every screen in light and dark mode to PNGs, then quits.
/// - `--launch-check`: prints how the app launched (Dock policy, window, menu bar, shortcut),
///   opens the main window as the panel's button would, prints again, then quits.
enum LaunchOptions {
    private static let arguments = ProcessInfo.processInfo.arguments
    static var takesSnapshots: Bool { arguments.contains("--snapshots") }
    static var checksLaunch: Bool { arguments.contains("--launch-check") }
    static var isDemo: Bool { arguments.contains("--demo") || takesSnapshots || checksLaunch }
    /// `--menu-bar-only`: start without the Dock icon, without saving that preference.
    /// (Passing `-showInDock NO` instead makes AppKit treat "NO" as a document to open.)
    static var menuBarOnly: Bool { arguments.contains("--menu-bar-only") }

    /// Applies launch-only preference overrides in the volatile argument domain.
    static func applyOverrides() {
        guard menuBarOnly else { return }
        var overrides = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        overrides[Prefs.showInDock] = false
        UserDefaults.standard.setVolatileDomain(overrides, forName: UserDefaults.argumentDomain)
    }
}

/// Reports launch state for CI, e.g. that `-showInDock NO` starts DailyOS in the menu bar
/// with no window, and that the window can still be opened afterwards.
@MainActor
struct LaunchCheck {
    let app: AppModel

    func run() async {
        try? await Task.sleep(for: .seconds(3))
        report("launch")
        app.showMainWindow()
        try? await Task.sleep(for: .seconds(2))
        report("after-open")
        app.mainWindow?.performClose(nil)
        try? await Task.sleep(for: .seconds(1))
        report("after-close")
        app.showMainWindow()
        try? await Task.sleep(for: .seconds(2))
        report("reopen")
        NSApp.terminate(nil)
    }

    private func report(_ stage: String) {
        let policy = switch NSApp.activationPolicy() {
        case .regular: "regular"
        case .accessory: "accessory"
        default: "prohibited"
        }
        let windowVisible = app.mainWindow?.isVisible ?? false
        print("LAUNCH-CHECK \(stage) policy=\(policy) window=\(windowVisible) menubar=\(app.menuBar != nil) shortcut=\(app.hotKeys.registered?.displayString ?? "none") hold=\(app.holdReason?.rawValue ?? "none") presence=\(app.presence != nil)")
        let windows = NSApp.windows.map { "\(type(of: $0))[visible=\($0.isVisible) id=\($0.identifier?.rawValue ?? "-")]" }
        print("LAUNCH-DETAIL \(stage) openAction=\(app.openMainWindowAction != nil) windows=\(windows.joined(separator: ", "))")
    }
}

/// Renders DailyOS's own windows to PNG files so CI can show what each screen looks like.
/// It draws the app's views directly, so it needs no screen recording permission.
@MainActor
struct SnapshotRunner {
    let app: AppModel

    private var directory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Snapshots", isDirectory: true)
    }

    func run() async {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        await pause(2)

        let screens: [(String, SidebarItem)] = [
            ("today", .today), ("habits", .habits), ("schedule", .schedule), ("insights", .insights),
            ("reminders", .allReminders), ("hydration", .category(.hydration)), ("settings", .settings),
        ]
        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            for (name, item) in screens {
                app.showMainWindow(selecting: item)
                await pause(1.5)
                if let window = app.mainWindow { save(window, as: "\(mode)-\(name)") }
            }

            app.showMainWindow(selecting: .today)
            app.newReminder(category: .hydration)
            await pause(1.5)
            if let sheet = app.mainWindow?.attachedSheet { save(sheet, as: "\(mode)-reminder-editor") }
            app.reminderEditor = nil
            await pause(1)

            app.menuBar?.showPanel()
            await pause(1.5)
            if let panel = app.menuBar?.panelWindow { save(panel, as: "\(mode)-menubar-panel") }
            app.menuBar?.closePanel()
            await pause(1)
        }

        // A narrow window, to check the layout at the minimum size.
        NSApp.appearance = NSAppearance(named: .aqua)
        if let window = app.mainWindow {
            window.setContentSize(NSSize(width: 920, height: 620))
            app.showMainWindow(selecting: .today)
            await pause(1.5)
            save(window, as: "light-today-narrow")
        }

        NSApp.appearance = nil
        app.menuBar?.refresh()
        await pause(1)
        if let button = app.menuBar?.statusButton { save(button, as: "status-item") }

        print("DailyOS snapshots written to \(directory.path)")
        NSApp.terminate(nil)
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func save(_ window: NSWindow, as name: String) {
        let url = directory.appendingPathComponent("\(name).png")
        // Prefer the window server's composited image: it includes materials and glass that
        // drawing the view hierarchy can't reproduce.
        if let image = windowServerImage(of: window), image.width > 1 {
            if let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try? data.write(to: url)
                print("snapshot \(name): window server")
                return
            }
        }
        guard let view = window.contentView?.superview ?? window.contentView else { return }
        save(view, as: name)
    }

    private func save(_ view: NSView, as name: String) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: directory.appendingPathComponent("\(name).png"))
        print("snapshot \(name): view drawing")
    }

    /// `CGWindowListCreateImage` for one of our own windows (no screen recording permission
    /// needed). Looked up at runtime because the macOS 15+ SDK marks it unavailable.
    private func windowServerImage(of window: NSWindow) -> CGImage? {
        typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        guard window.windowNumber > 0 else { return nil }
        let create = unsafeBitCast(symbol, to: CreateImage.self)
        let includingWindow: UInt32 = 1 << 3
        let ignoreFramingAndBestResolution: UInt32 = (1 << 0) | (1 << 3)
        return create(.null, includingWindow, UInt32(window.windowNumber), ignoreFramingAndBestResolution)?
            .takeRetainedValue()
    }
}
#endif
