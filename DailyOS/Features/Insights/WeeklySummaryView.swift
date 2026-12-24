import SwiftUI

/// The week in one look: a ring, seven small bars, and what stood out.
struct WeeklySummaryContent: View {
    let summary: WeeklySummary

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: DS.Spacing.l) {
                if summary.total > 0 {
                    ProgressRing(progress: summary.rate, lineWidth: 8, tint: .dsBrand)
                        .frame(width: 68, height: 68)
                        .overlay {
                            Text(Formatters.percent(summary.rate)).font(.system(size: 16, weight: .bold)).monospacedDigit()
                        }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary.headline).font(.system(size: 17, weight: .semibold))
                    if summary.total > 0 {
                        Text(summary.doneText).font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    if let comparison = summary.comparison {
                        Label(comparison, systemImage: trend)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle((summary.change ?? 0) < 0 ? Color.dsWarningText : Color.dsBrand)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            if summary.total > 0 { bars }
            VStack(alignment: .leading, spacing: 6) {
                if let text = summary.streakText { row(text, symbol: "flame.fill", tint: .orange) }
                if let text = summary.missedText { row(text, symbol: "exclamationmark.circle.fill", tint: .secondary) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(summary.headline). \(summary.text)")
    }

    private var trend: String {
        let change = summary.change ?? 0
        return change == 0 ? "equal" : (change > 0 ? "arrow.up.right" : "arrow.down.right")
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(summary.days) { day in
                VStack(spacing: 4) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.primary.opacity(0.08))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.dsBrand)
                            .frame(height: 44 * (day.rate ?? 0))
                    }
                    .frame(height: 44)
                    Text(day.day.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func row(_ text: String, symbol: String, tint: Color) -> some View {
        Label {
            Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(tint).frame(width: 16)
        }
    }
}

/// The weekly summary as a floating card.
struct WeeklySummaryCard: View {
    let card: PopupCard
    let summary: WeeklySummary
    var size = PopupSize.regular

    @Environment(AppModel.self) private var app

    var body: some View {
        // The bars need room, so Compact is as wide as Regular here.
        let metrics = (size == .compact ? .regular : size).metrics
        VStack(alignment: .leading, spacing: metrics.spacing) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.title).font(.system(size: metrics.title, weight: .semibold))
                    if let first = summary.days.first, let last = summary.days.last {
                        Text((first.day..<last.day).formatted(.interval.month(.abbreviated).day()))
                            .font(.system(size: metrics.body - 1)).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button { app.popups.dismiss(card) } label: { Image(systemName: "xmark") }
                    .buttonStyle(.glassIcon)
                    .foregroundStyle(.secondary)
                    .help("Close")
                    .accessibilityLabel("Close")
            }
            WeeklySummaryContent(summary: summary)
            Button("Open Insights") {
                app.popups.dismiss(card)
                app.showMainWindow(selecting: .insights)
            }
            .buttonStyle(.popup(.primary, fillsWidth: true, height: metrics.control))
        }
        .padding(metrics.padding)
        .frame(width: metrics.width)
        .glowCard(.brand, cornerRadius: metrics.radius)
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Weekly summary")
    }
}
