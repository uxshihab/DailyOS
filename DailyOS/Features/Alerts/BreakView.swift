import SwiftUI

/// The guided break: a quiet landscape, a friend, the time left and one instruction at a time.
struct BreakView: View {
    let showsCountdown: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Kept while the screen fades out, after the app has moved on.
    @State private var session: BreakSession?

    private static let squares = 20

    private var place: DayView {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour >= 20 || hour < 5 { return .night }
        return switch (app.breakSession ?? session)?.guide {
        case .movement: .kite
        case .breathing: .clouds
        case .eyes, nil: .lake
        }
    }

    var body: some View {
        ZStack {
            GeometryReader { space in
                // As much open sky above the landscape as this screen has room for.
                let rows = space.size.width > 0 ? Int(space.size.height / space.size.width * CGFloat(DayView.width)) : DayView.height
                DayViewPicture(view: place, sky: min(max(rows - DayView.height, 0), 400), restsInBackground: false)
            }
            Color(pixel: place == .night ? 0x070B26 : 0x0B2C3D).opacity(0.66)
            if showsCountdown, let current = app.breakSession ?? session { content(current) }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onAppear { session = app.breakSession }
        .onChange(of: app.breakSession) { _, new in if let new { session = new } }
    }

    private func content(_ session: BreakSession) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: session.isFinished)) { context in
            let elapsed = session.elapsed(at: context.date)
            VStack(spacing: 24) {
                figure(session, elapsed: elapsed)
                if session.isFinished {
                    Text("Well done").font(.system(size: 34, weight: .semibold))
                } else {
                    countdown(session, now: context.date)
                    Text(session.guide.step(at: elapsed, of: session.duration))
                        .font(.system(size: 24, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 640)
                    bar(left: 1 - elapsed / max(session.duration, 1))
                }
                HStack(spacing: DS.Spacing.m) {
                    Button("I'm Done") { app.finishBreak() }
                        .buttonStyle(.popup(.primary, height: 40))
                        .keyboardShortcut(.defaultAction)
                    Button("Not Now") { app.cancelBreak() }
                        .buttonStyle(.popup(.secondary, height: 40))
                        .keyboardShortcut(.cancelAction)
                        .help("Close this break.")
                }
                .environment(\.isOnCard, true)
                .opacity(session.isFinished ? 0 : 1)
                .disabled(session.isFinished)
                Text("Press Esc to stop")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .opacity(session.isFinished ? 0 : 1)
            }
        }
        .foregroundStyle(.white)
        .padding(40)
    }

    /// They grow as you breathe in.
    private func figure(_ session: BreakSession, elapsed: TimeInterval) -> some View {
        let breathes = session.guide == .breathing && !session.isFinished && !reduceMotion
        let size = breathes ? 0.8 + 0.6 * BreakGuide.breath(at: elapsed) : 1
        return FriendIcon(friend: Friend(session.card.category), cell: 10)
            .scaleEffect(size, anchor: .bottom)
            .frame(height: session.guide == .breathing ? 200 : 140, alignment: .bottom)
    }

    private func countdown(_ session: BreakSession, now: Date) -> some View {
        let text = session.remainingText(at: now)
        return Group {
            if PixelDigits.canDraw(text) {
                PixelDigits(text: text)
            } else {
                Text(text).font(.system(size: 88, weight: .bold)).monospacedDigit()
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(text) left")
    }

    private func bar(left: Double) -> some View {
        let full = Int((left * Double(Self.squares)).rounded(.up))
        return HStack(spacing: 5) {
            ForEach(0..<Self.squares, id: \.self) { index in
                Rectangle().fill(.white.opacity(index < full ? 1 : 0.3)).frame(width: 11, height: 11)
            }
        }
        .accessibilityHidden(true)
    }
}
