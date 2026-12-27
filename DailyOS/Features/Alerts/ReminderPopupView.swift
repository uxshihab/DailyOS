import SwiftUI

/// The stack of reminder cards inside the floating popup panel.
struct ReminderPopupStack: View {
    let center: ReminderPopupCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let waiting = center.cards.count - [PopupCard].maxVisible
        let corner = center.layout.corner
        VStack(alignment: corner.alignment.horizontal, spacing: DS.Spacing.m) {
            ForEach(center.cards.prefix([PopupCard].maxVisible)) { card in
                Group {
                    if let summary = card.weekly {
                        WeeklySummaryCard(card: card, summary: summary, size: center.layout.size)
                    } else {
                        ReminderPopupCard(card: card, size: center.layout.size)
                    }
                }
                    .transition(card.animation.transition(reduceMotion: reduceMotion, corner: corner))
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
        .frame(width: center.width, alignment: corner.alignment)
        .padding(corner.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: corner.alignment)
    }
}

/// One reminder. Its friend jumps up and acts it out, and after a few seconds the card leaves
/// by itself. Pointing at it makes it wait, and shows Done and Later.
struct ReminderPopupCard: View {
    let card: PopupCard
    var size = PopupSize.regular

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Prefs.keepReport) private var keepsReport = false

    private var isStill: Bool { reduceMotion || card.animation == .none }
    private var isSummary: Bool { card.reminderID == nil && !card.isPreview }
    /// With a report, or when the reminder waits for an answer, the buttons are there from the start.
    private var asks: Bool { card.waitsForAnswer || keepsReport || isSummary }
    /// One that was held for a while says when it was due.
    private var lateText: String? {
        guard !card.isPreview, !isSummary, Date().timeIntervalSince(card.occurrence) > 300 else { return nil }
        return Formatters.time(card.occurrence)
    }

    var body: some View {
        let metrics = size.metrics
        HStack(spacing: 0) {
            FriendPicture(friend: Friend(card.category), start: isStill ? nil : app.popups.since(card))
                .frame(width: metrics.picture)
            VStack(alignment: .leading, spacing: size == .compact ? 6 : 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.title)
                        .font(.system(size: metrics.title, weight: .semibold))
                        .lineLimit(size == .compact ? 1 : 2)
                    Text(card.body)
                        .font(.system(size: metrics.body))
                        .foregroundStyle(.secondary)
                        .lineLimit(size == .compact ? 1 : 3)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(.trailing, size == .compact ? 0 : 14)
                bottom(metrics)
            }
            .padding(metrics.padding)
        }
        .frame(width: metrics.width)
        .frame(minHeight: metrics.picture * 1.08)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .topTrailing) {
            Button { app.popups.dismiss(card) } label: { Image(systemName: "xmark") }
                .buttonStyle(.icon)
                .foregroundStyle(.secondary)
                .padding(6)
                .opacity(app.popups.isHeld ? 1 : 0)
                .help(card.leavesByItself ? String(localized: "Close") : String(localized: "Close. It isn't marked as done."))
                .accessibilityLabel("Close")
        }
        .popupSurface(cornerRadius: metrics.radius)
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reminder: \(card.title)")
    }

    @ViewBuilder
    private func bottom(_ metrics: PopupSize.Metrics) -> some View {
        if asks {
            timeLeft
            actions(metrics)
        } else {
            // The buttons come in the dots' place, so nothing moves under the pointer.
            ZStack(alignment: .leading) {
                timeLeft.opacity(app.popups.isHeld ? 0 : 1)
                actions(metrics).opacity(app.popups.isHeld ? 1 : 0).allowsHitTesting(app.popups.isHeld)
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
                                .fill(index < left ? Color(pixel: Sprite.of(Friend(card.category)).body) : Color.primary.opacity(0.14))
                                .frame(width: 8, height: 8)
                        }
                    }
                    .accessibilityHidden(true)
                }
                if let lateText { Text(lateText).font(.system(size: 12)).foregroundStyle(.secondary) }
            }
        }
    }

    @ViewBuilder
    private func actions(_ metrics: PopupSize.Metrics) -> some View {
        if isSummary {
            Button("Show Today") {
                app.popups.dismiss(card)
                app.showMainWindow(selecting: .today)
            }
            .buttonStyle(.popup(.primary, fillsWidth: true, height: metrics.control))
        } else {
            ReminderActionRow(laterMinutes: card.snoozeMinutes, height: metrics.control,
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
