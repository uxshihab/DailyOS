import SwiftUI

/// The reminder card inside the floating popup panel.
struct ReminderPopupStack: View {
    let center: ReminderPopupCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// One that leaves makes room for the next by itself, so there's nothing to say.
    private var waiting: Int { center.shown.map { $0.leavesByItself ? 0 : center.cards.count - 1 } ?? 0 }

    var body: some View {
        let corner = center.layout.corner
        VStack(alignment: corner.alignment.horizontal, spacing: DS.Spacing.m) {
            // One taking another's place is over it, not under it.
            ZStack(alignment: corner.alignment) {
                if let card = center.shown {
                    Group {
                        if let summary = card.weekly {
                            WeeklySummaryCard(card: card, summary: summary, size: center.layout.size)
                        } else {
                            ReminderPopupCard(card: card, size: center.layout.size, style: center.layout.style)
                        }
                    }
                    .id(card.id)
                    .transition(card.animation.transition(reduceMotion: reduceMotion, corner: corner))
                }
            }
            if waiting > 0 {
                Text(waiting == 1 ? String(localized: "1 more after this") : String(localized: "\(waiting) more after these"))
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(.thickMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.dsCardBorder))
                    .transition(.opacity)
            }
        }
        .frame(width: center.width(for: center.shown), alignment: corner.alignment)
        .padding(corner.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
    }
}

/// One reminder. Its friend jumps up and acts it out, and after a few seconds the card leaves
/// by itself. Pointing at it makes it wait, and shows Done and Later.
struct ReminderPopupCard: View {
    let card: PopupCard
    var size = PopupSize.regular
    var style = CardStyle.scene
    /// A picture of a card, in Settings.
    var isPicture = false

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(Prefs.keepReport) private var keepsReport = false

    private var friend: Friend { Friend(card.category) }
    private var isStill: Bool { isPicture || reduceMotion || card.animation == .none }
    private var isHeld: Bool { !isPicture && app.popups.isHeld }
    private var isSummary: Bool { card.reminderID == nil && !card.isPreview }
    /// With a report, or when the reminder waits for an answer, the buttons are there from the start.
    private var asks: Bool { card.waitsForAnswer || keepsReport || isSummary }
    /// One that was held for a while says when it was due.
    private var lateText: String? {
        guard !card.isPreview, !isSummary, Date().timeIntervalSince(card.occurrence) > 300 else { return nil }
        return Formatters.time(card.occurrence)
    }

    private var paint: CardPaint { .of(friend, dark: colorScheme == .dark) }
    private var quiet: Color { style == .pixel ? Color(pixel: paint.quiet) : .secondary }

    var body: some View {
        let metrics = size.metrics
        look(metrics)
            .frame(width: metrics.width)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Reminder: \(card.title)")
    }

    @ViewBuilder
    private func look(_ metrics: PopupSize.Metrics) -> some View {
        switch style {
        case .scene: scene(metrics)
        case .pixel: pixel(metrics)
        case .onTop: onTop(metrics)
        }
    }

    private func scene(_ metrics: PopupSize.Metrics) -> some View {
        HStack(spacing: 0) {
            picture.frame(width: metrics.picture)
            words(metrics).padding(metrics.padding)
        }
        .frame(minHeight: metrics.picture * 1.08)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .topTrailing) { closeButton }
        .popupSurface(cornerRadius: metrics.radius)
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
    }

    private func pixel(_ metrics: PopupSize.Metrics) -> some View {
        let square = metrics.pixel
        return HStack(spacing: 0) {
            picture.frame(width: metrics.picture, height: metrics.picture)
            words(metrics)
                .padding(.vertical, metrics.padding - 4)
                .padding(.leading, 2)
                .padding(.trailing, metrics.padding - 2)
        }
        .frame(minHeight: metrics.picture * 1.08)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .topTrailing) { closeButton }
        .padding([.horizontal, .top], square)
        .padding(.bottom, square * 2)
        .background {
            ZStack {
                PixelBox(pixel: square).fill(Color(pixel: paint.drop)).padding(.top, square)
                PixelBox(pixel: square).fill(Color(pixel: paint.edge)).padding(.bottom, square)
                PixelBox(pixel: square, steps: 1).fill(Color(pixel: paint.fill)).padding([.horizontal, .top], square).padding(.bottom, square * 2)
            }
        }
    }

    private func onTop(_ metrics: PopupSize.Metrics) -> some View {
        words(metrics)
            .padding(.vertical, metrics.padding)
            .padding(.horizontal, metrics.padding + 4)
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .topTrailing) { closeButton }
            .popupSurface(cornerRadius: metrics.radius)
            .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
            .padding(.top, metrics.headroom)
            .overlay(alignment: .topLeading) {
                picture.frame(width: metrics.picture, height: metrics.picture)
                    .padding(.leading, metrics.friendInset)
                    .allowsHitTesting(false)
            }
    }

    private var picture: some View {
        FriendPicture(friend: friend, start: isStill ? nil : app.popups.since(card), alone: style != .scene)
    }

    /// The reminder, with what's left of its time or its buttons below.
    private func words(_ metrics: PopupSize.Metrics) -> some View {
        let title = Font.system(size: metrics.title, weight: .semibold)
        return VStack(alignment: .leading, spacing: size == .compact ? 6 : 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(card.title)
                    .font(style == .pixel ? PixelFont.font(for: card.title, size: metrics.pixelTitle, otherwise: title) : title)
                    .foregroundStyle(style == .pixel ? Color(pixel: paint.words) : .primary)
                    .lineLimit(size == .compact ? 1 : 2)
                Text(card.body)
                    .font(.system(size: metrics.body, weight: style == .pixel ? .medium : .regular))
                    .foregroundStyle(quiet)
                    .lineLimit(size == .compact ? 1 : 3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.trailing, size == .compact ? 0 : 14)
            bottom(metrics)
        }
    }

    private var closeButton: some View {
        Button { app.popups.dismiss(card) } label: { Image(systemName: "xmark") }
            .buttonStyle(.icon)
            .foregroundStyle(quiet)
            .padding(6)
            .opacity(isHeld ? 1 : 0)
            .help(card.leavesByItself ? String(localized: "Close") : String(localized: "Close. It isn't marked as done."))
            .accessibilityLabel("Close")
    }

    @ViewBuilder
    private func bottom(_ metrics: PopupSize.Metrics) -> some View {
        if asks {
            timeLeft
            actions(metrics)
        } else {
            // The buttons come in the dots' place, so nothing moves under the pointer.
            ZStack(alignment: .leading) {
                timeLeft.opacity(isHeld ? 0 : 1)
                actions(metrics).opacity(isHeld ? 1 : 0).allowsHitTesting(isHeld)
            }
        }
    }

    @ViewBuilder private var timeLeft: some View {
        if card.leavesByItself || lateText != nil {
            HStack(spacing: 10) {
                if card.leavesByItself {
                    let left = app.popups.dots[card.id] ?? 5
                    HStack(spacing: 5) {
                        ForEach(0..<5, id: \.self) { index in
                            Rectangle()
                                .fill(index < left ? Color(pixel: Sprite.of(friend).body) : Color.primary.opacity(0.14))
                                .frame(width: 8, height: 8)
                        }
                    }
                    .accessibilityHidden(true)
                }
                if let lateText { Text(lateText).font(.system(size: 12)).foregroundStyle(quiet) }
            }
        }
    }

    @ViewBuilder
    private func actions(_ metrics: PopupSize.Metrics) -> some View {
        if isSummary {
            MainCardButton(title: String(localized: "Show Today"), height: metrics.control, isPixel: style == .pixel) {
                app.popups.dismiss(card)
                app.showMainWindow(selecting: .today)
            }
        } else {
            ReminderActionRow(laterMinutes: card.snoozeMinutes, height: metrics.control, isPixel: style == .pixel,
                              onStart: app.breakGuide(for: card).map { guide in { app.startBreak(card, guide: guide) } }) {
                app.answer(card, .done)
            } onLater: { minutes in
                app.answer(card, .snooze(minutes))
            } onSkip: {
                app.answer(card, .skip)
            }
        }
    }
}

#Preview {
    ReminderPopupCard(card: PopupCard(occurrence: .now, title: "Drink a glass of water", body: "Small sips count.",
                                      category: .hydration, isPreview: true))
        .padding(40)
        .previewEnvironment()
}
