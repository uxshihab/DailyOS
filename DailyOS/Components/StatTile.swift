import SwiftUI

struct StatTile: View {
    let title: String
    let value: String
    var caption: String?
    let symbol: String
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.dsCaption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.dsMetric)
                .contentTransition(.numericText())
            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        // Fills the row height when placed by `TileLayout`, so tiles in a row line up.
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .cardStyle()
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HStack {
        StatTile(title: "Completed", value: "7", caption: "of 12 today", symbol: "checkmark.circle.fill", tint: .green)
        StatTile(title: "Remaining", value: "5", symbol: "clock", tint: .orange)
    }
    .padding()
    .frame(width: 420)
}
