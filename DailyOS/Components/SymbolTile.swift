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
            // Keeps the symbol clear on the lighter colours.
            .shadow(color: .black.opacity(0.18), radius: size * 0.02, y: size * 0.02)
            .frame(width: size, height: size)
            .background {
                shape.fill(tint.asTile)
                // Lit from above.
                shape.fill(LinearGradient(colors: [.white.opacity(0.2), .clear, .black.opacity(0.12)],
                                          startPoint: .top, endPoint: .bottom))
            }
            .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

private extension Color {
    /// The same colour in light and dark, as icons in System Settings have. Left alone, dark
    /// mode and the sidebar's vibrancy make it paler, and the white symbol harder to see.
    var asTile: Color {
        var environment = EnvironmentValues()
        environment.colorScheme = .light
        let color = resolve(in: environment)
        // Yellow is too bright for white even then, so it turns amber.
        let luminance = 0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
        let scale = min(1, 0.45 / max(luminance, 0.01))
        return Color(.sRGBLinear, red: Double(color.linearRed * scale), green: Double(color.linearGreen * scale),
                     blue: Double(color.linearBlue * scale))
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
