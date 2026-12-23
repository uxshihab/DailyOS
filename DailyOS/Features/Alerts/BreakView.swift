import SwiftUI

/// The guided break: a ring counting down, one instruction at a time, over a slow glow.
struct BreakView: View {
    let showsCountdown: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = 0.55
    /// Kept while the screen fades out, after the app has moved on.
    @State private var session: BreakSession?

    var body: some View {
        let current = app.breakSession ?? session
        ZStack {
            GlowBackground(colors: current?.card.category.glow ?? .brand, intensity: glow)
                .ignoresSafeArea()
            if showsCountdown, let current { content(current) }
        }
        .environment(\.isOnGlow, true)
        .onAppear {
            session = app.breakSession
            guard !reduceMotion else { return glow = 0.85 }
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { glow = 1 }
        }
        .onChange(of: app.breakSession) { _, new in if let new { session = new } }
    }

    private func content(_ session: BreakSession) -> some View {
        VStack(spacing: 36) {
            Text(session.card.title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.secondary)
            TimelineView(.animation(minimumInterval: 1 / 30, paused: session.isFinished)) { context in
                VStack(spacing: 36) {
                    ring(session, now: context.date)
                    Text(session.isFinished ? String(localized: "Well done") : session.guide.step(at: session.elapsed(at: context.date), of: session.duration))
                        .font(.system(size: 30, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.5), value: session.guide.step(at: session.elapsed(at: context.date), of: session.duration))
                        .frame(maxWidth: 640, minHeight: 80, alignment: .top)
                }
            }
            HStack(spacing: DS.Spacing.m) {
                Button("I'm Done") { app.finishBreak() }
                    .buttonStyle(.popup(.primary, height: 40))
                    .keyboardShortcut(.defaultAction)
                Button("Not Now") { app.cancelBreak() }
                    .buttonStyle(.popup(.secondary, height: 40))
                    .keyboardShortcut(.cancelAction)
                    .help("Close this break. The reminder stays due.")
            }
            .opacity(session.isFinished ? 0 : 1)
            .disabled(session.isFinished)
        }
        .padding(40)
    }

    private func ring(_ session: BreakSession, now: Date) -> some View {
        let elapsed = session.elapsed(at: now)
        let left = session.isFinished ? 1 : 1 - elapsed / max(session.duration, 1)
        let color = session.card.category.color
        return ZStack {
            if session.guide == .breathing && !session.isFinished {
                Circle()
                    .fill(color.opacity(0.25))
                    .scaleEffect(reduceMotion ? 0.8 : 0.45 + 0.5 * BreakGuide.breath(at: elapsed))
            }
            Circle().stroke(Color.primary.opacity(0.1), lineWidth: 12)
            Circle()
                .trim(from: 0, to: left)
                .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if session.isFinished {
                Image(systemName: "checkmark")
                    .font(.system(size: 84, weight: .bold))
                    .foregroundStyle(color)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            } else {
                Text(session.remainingText(at: now))
                    .font(.system(size: 84, weight: .bold))
                    .monospacedDigit()
            }
        }
        .frame(width: 260, height: 260)
        .accessibilityElement()
        .accessibilityLabel(session.isFinished ? String(localized: "Break finished") : String(localized: "\(session.remainingText(at: now)) left"))
    }
}
