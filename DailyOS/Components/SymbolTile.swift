import SwiftUI

/// A white SF Symbol on a solid rounded square, like the icons in System Settings.
struct SymbolTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 28

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            // Keeps the symbol clear on the light colours: yellow, mint and cyan.
            .shadow(color: .black.opacity(0.18), radius: size * 0.02, y: size * 0.02)
            .frame(width: size, height: size)
            .background {
                shape.fill(tint)
                // Lit from above.
                shape.fill(LinearGradient(colors: [.white.opacity(0.2), .clear, .black.opacity(0.12)],
                                          startPoint: .top, endPoint: .bottom))
            }
            .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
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
