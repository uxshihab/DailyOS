import AppKit
import SwiftUI

/// Covers every display during a guided break: the countdown where the pointer is, and
/// only the landscape on the others.
@MainActor
final class BreakScreen {
    private(set) var panels: [NSPanel] = []
    /// Keeps the display on, since nobody touches the Mac during a break.
    private var activity: NSObjectProtocol?

    func show(app: AppModel) {
        tearDown()
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled],
                                                         reason: "Guided break")
        let main = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        for screen in NSScreen.screens {
            let panel = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: false)
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.animationBehavior = .none
            panel.backgroundColor = .windowBackgroundColor
            panel.setAccessibilityLabel(String(localized: "Dayglim break"))
            let container = NSView()
            let hosting = FirstClickHostingView(rootView: AnyView(
                BreakView(showsCountdown: screen == main).environment(app)))
            hosting.frame = container.bounds
            hosting.autoresizingMask = [.width, .height]
            container.addSubview(hosting)
            panel.contentView = container
            panel.setFrame(screen.frame, display: true)
            panel.alphaValue = 0
            // Taking the keyboard here is the point: you pressed Start, and Esc should work.
            // The app you were using stays active underneath.
            if screen == main { panel.makeKeyAndOrderFront(nil) } else { panel.orderFrontRegardless() }
            panels.append(panel)
        }
        fade(panels, to: 1, over: 0.6)
    }

    func close() {
        let leaving = panels
        panels = []
        endActivity()
        fade(leaving, to: 0, over: 0.5) { leaving.forEach { $0.orderOut(nil) } }
    }

    private func tearDown() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
        endActivity()
    }

    private func endActivity() {
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func fade(_ panels: [NSPanel], to alpha: CGFloat, over duration: TimeInterval, then: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panels.forEach { $0.animator().alphaValue = alpha }
        }
        guard let then else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration + 0.05))
            then()
        }
    }
}
