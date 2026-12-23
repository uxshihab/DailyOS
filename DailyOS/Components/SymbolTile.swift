import SwiftUI

/// An SF Symbol on a softly tinted rounded square.
struct SymbolTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(tint.opacity(0.14))
            )
            .accessibilityHidden(true)
    }
}

struct CategoryIcon: View {
    let category: ReminderCategory
    var size: CGFloat = 28

    var body: some View {
        SymbolTile(symbol: category.symbolName, tint: category.color, size: size)
    }
}

/// Compact capsule naming a category.
struct CategoryBadge: View {
    let category: ReminderCategory

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(category.color).frame(width: 6, height: 6)
            Text(category.title)
        }
        .font(.dsCaption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(category.color.opacity(0.1)))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        HStack { ForEach(ReminderCategory.allCases) { CategoryIcon(category: $0, size: 32) } }
        HStack { ForEach(ReminderCategory.allCases.prefix(4)) { CategoryBadge(category: $0) } }
    }
    .padding()
}
