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

/// One reminder, waiting on screen until it's answered. It arrives with its glow rising
/// from the bottom, which then breathes slowly a few times.
struct ReminderPopupCard: View {
    let card: PopupCard
    var size = PopupSize.regular

    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounce = 0
    @State private var glow = 0.0

    private var isStill: Bool { reduceMotion || card.animation == .none }
    private var isSummary: Bool { card.reminderID == nil && !card.isPreview }

    private var when: String { card.isPreview ? String(localized: "Preview") : Formatters.time(card.occurrence) }

    var body: some View {
        let metrics = size.metrics
        VStack(alignment: .leading, spacing: metrics.spacing) {
            HStack(alignment: .top, spacing: size == .compact ? 10 : 14) {
                CategoryIcon(category: card.category, size: metrics.tile)
                    .symbolEffect(.pulse, options: .repeating, isActive: card.animation == .pulse && !reduceMotion)
                    .symbolEffect(.bounce, value: bounce)
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.title)
                        .font(.system(size: metrics.title, weight: .semibold))
                        .lineLimit(size == .compact ? 1 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    // Compact fits the time and the note on one line.
                    Text(size == .compact && !isSummary ? "\(when) · \(card.body)" : card.body)
                        .font(.system(size: metrics.body))
                        .foregroundStyle(.secondary)
                        .lineLimit(size == .compact && !isSummary ? 1 : 4)
                        .fixedSize(horizontal: false, vertical: true)
                    if !isSummary && size != .compact {
                        Text("\(when) · \(card.category.title)")
                            .font(.system(size: metrics.body - 1))
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Button { app.popups.dismiss(card) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.glassIcon)
                    .foregroundStyle(.secondary)
                    .help("Close. It stays due on Today.")
                    .accessibilityLabel("Close")
            }
            if isSummary {
                Button("Show Today") {
                    app.popups.dismiss(card)
                    app.showMainWindow(selecting: .today)
                }
                .buttonStyle(.popup(.primary, fillsWidth: true, height: metrics.control))
            } else {
                ReminderActionRow(snoozeMinutes: card.snoozeMinutes, height: metrics.control,
                                  onStart: app.breakGuide(for: card).map { guide in { app.startBreak(card, guide: guide) } }) {
                    app.answer(card, .done)
                } onSnooze: { minutes in
                    app.answer(card, .snooze(minutes))
                } onSkip: {
                    app.answer(card, .skip)
                }
            }
        }
        .padding(metrics.padding)
        .frame(width: metrics.width)
        .glowCard(card.category.glow, cornerRadius: metrics.radius, intensity: isStill ? 1 : glow)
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
