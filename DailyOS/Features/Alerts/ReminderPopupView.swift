import SwiftUI

/// The stack of reminder cards inside the floating popup panel.
struct ReminderPopupStack: View {
    let center: ReminderPopupCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let waiting = center.cards.count - [PopupCard].maxVisible
        VStack(alignment: .trailing, spacing: DS.Spacing.m) {
            ForEach(center.cards.prefix([PopupCard].maxVisible)) { card in
                ReminderPopupCard(card: card)
                    .transition(card.animation.transition(reduceMotion: reduceMotion))
            }
            if waiting > 0 {
                Text("\(waiting) more after \(waiting == 1 ? "this" : "these")")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.vertical, DS.Spacing.xs)
                    .background(.thickMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.dsCardBorder))
                    .transition(.opacity)
            }
        }
        .frame(width: ReminderPopupCenter.cardWidth, alignment: .trailing)
        .padding(EdgeInsets(top: ReminderPopupCenter.margin.top, leading: ReminderPopupCenter.margin.left,
                            bottom: ReminderPopupCenter.margin.bottom, trailing: ReminderPopupCenter.margin.right))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

/// One reminder, waiting on screen until it's answered. It arrives with its glow rising
/// from the bottom, which then breathes slowly a few times.
struct ReminderPopupCard: View {
    let card: PopupCard

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce = 0
    @State private var glow = 0.0

    private var isStill: Bool { reduceMotion || card.animation == .none }
    private var isSummary: Bool { card.reminderID == nil && !card.isPreview }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.l) {
            HStack(alignment: .top, spacing: 14) {
                CategoryTile(category: card.category, size: 48)
                    .symbolEffect(.pulse, options: .repeating, isActive: card.animation == .pulse && !reduceMotion)
                    .symbolEffect(.bounce, value: bounce)
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.title)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(card.body)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                    if !isSummary {
                        Text("\(card.isPreview ? "Preview" : Formatters.time(card.occurrence)) · \(card.category.title)")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Button { app.popups.dismiss(card) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.icon)
                    .foregroundStyle(.secondary)
                    .help("Close. It stays due on Today.")
                    .accessibilityLabel("Close")
            }
            if isSummary {
                Button("Show Today") {
                    app.popups.dismiss(card)
                    app.showMainWindow(selecting: .today)
                }
                .buttonStyle(.popup(.primary, fillsWidth: true))
            } else {
                ReminderActionRow(snoozeMinutes: card.snoozeMinutes,
                                  onStart: app.breakGuide(for: card).map { guide in { app.startBreak(card, guide: guide) } }) {
                    app.answer(card, .done)
                } onSnooze: { minutes in
                    app.answer(card, .snooze(minutes))
                } onSkip: {
                    app.answer(card, .skip)
                }
            }
        }
        .padding(18)
        .frame(width: ReminderPopupCenter.cardWidth)
        .glowCard(card.category.glow, cornerRadius: 24, intensity: isStill ? 1 : glow)
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .task(id: card.id) { await animateIn() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Reminder: \(card.title)")
    }

    private func animateIn() async {
        guard !isStill else { return }
        bounce += 1
        withAnimation(.easeOut(duration: 1.1)) { glow = 1 }
        try? await Task.sleep(for: .seconds(1.4))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 2.2).repeatCount(9, autoreverses: true)) { glow = 0.55 }
        try? await Task.sleep(for: .seconds(2.2 * 9))
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 2.2)) { glow = 1 }
    }
}

#Preview {
    ReminderPopupCard(card: PopupCard(occurrence: .now, title: "Drink a glass of water", body: "Small sips count.",
                                      category: .hydration, isPreview: true))
        .padding(40)
        .previewEnvironment()
}
