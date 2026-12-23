import SwiftUI

/// Two colours for a glow: the main one, and the one it warms or cools into at the very bottom.
struct GlowColors {
    var main: Color
    var edge: Color

    static let brand = GlowColors(main: .dsBrand, edge: .mint)
    static let warning = GlowColors(main: .orange, edge: .yellow)
    static let success = GlowColors(main: .green, edge: .mint)
}

extension ReminderCategory {
    var glow: GlowColors {
        switch self {
        case .hydration: GlowColors(main: .blue, edge: .cyan)
        case .eyeCare: GlowColors(main: .cyan, edge: .mint)
        case .physicalHealth: GlowColors(main: .orange, edge: .yellow)
        case .nutrition: GlowColors(main: .green, edge: .yellow)
        case .sleep: GlowColors(main: .indigo, edge: .purple)
        case .personalCare: GlowColors(main: .pink, edge: .orange)
        case .productivity: GlowColors(main: .purple, edge: .pink)
        case .mentalWellness: GlowColors(main: .mint, edge: .cyan)
        }
    }
}

/// White at the top (near-black in dark mode), with colour rising from the bottom edge and a
/// fine dot texture over both.
struct GlowBackground: View {
    let colors: GlowColors
    /// 0 for a plain card, 1 for the full glow. Animatable.
    var intensity = 1.0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let isDark = colorScheme == .dark
        ZStack {
            isDark ? Color(white: 0.085) : Color.white
            glow(isDark: isDark).opacity(intensity)
            if contrast == .standard { DotTexture(isDark: isDark) }
        }
        .accessibilityHidden(true)
    }

    private func glow(isDark: Bool) -> some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: colors.main.opacity(0), location: 0.2),
                .init(color: colors.main.opacity(isDark ? 0.22 : 0.12), location: 0.5),
                .init(color: colors.main.opacity(isDark ? 0.75 : 0.45), location: 0.8),
                .init(color: colors.main.opacity(isDark ? 0.95 : 0.65), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            EllipticalGradient(colors: [colors.edge.opacity(isDark ? 0.95 : 0.8), colors.edge.opacity(0)],
                               center: .bottom, startRadiusFraction: 0, endRadiusFraction: 0.55)
                // The arc climbs from the bottom edge as the glow strengthens.
                .scaleEffect(y: 0.4 + 0.6 * intensity, anchor: .bottom)
        }
    }
}

/// A grid of tiny dots in square patches of varying strength. The pattern is fixed, so it
/// doesn't shimmer when a card redraws or resizes.
private struct DotTexture: View {
    let isDark: Bool

    private static let dotsPerPatch = 5

    var body: some View {
        Canvas { context, size in
            let strengths = isDark ? [0.05, 0.10, 0.16, 0.24] : [0.04, 0.07, 0.11, 0.16]
            // Coarser across a whole screen, where a fine grid would be needless work.
            let spacing: CGFloat = size.width > 900 ? 9 : 5
            // One path for each strength keeps this to four fills, however large the card.
            var paths = Array(repeating: Path(), count: strengths.count)
            let columns = Int(size.width / spacing) + 1
            let rows = Int(size.height / spacing) + 1
            for row in 0..<rows {
                for column in 0..<columns {
                    let patch = Self.patch(column / Self.dotsPerPatch, row / Self.dotsPerPatch)
                    let x = (CGFloat(column) + 0.5) * spacing
                    let y = (CGFloat(row) + 0.5) * spacing
                    paths[patch].addEllipse(in: CGRect(x: x - 0.6, y: y - 0.6, width: 1.2, height: 1.2))
                }
            }
            let color: Color = isDark ? .white : .black
            for (path, strength) in zip(paths, strengths) {
                context.fill(path, with: .color(color.opacity(strength)))
            }
        }
        .allowsHitTesting(false)
    }

    /// Which of the four strengths a patch gets: scattered, but always the same.
    private static func patch(_ x: Int, _ y: Int) -> Int {
        var hash = UInt32(truncatingIfNeeded: x) &* 374_761_393 &+ UInt32(truncatingIfNeeded: y) &* 668_265_263
        hash = (hash ^ (hash >> 13)) &* 1_274_126_177
        return Int((hash ^ (hash >> 16)) % 4)
    }
}

private struct OnGlowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set inside glow cards, where popup buttons need solid fills to stay readable.
    var isOnGlow: Bool {
        get { self[OnGlowKey.self] }
        set { self[OnGlowKey.self] = newValue }
    }
}

extension View {
    func glowCard(_ colors: GlowColors, cornerRadius: CGFloat = 18, intensity: Double = 1) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return environment(\.isOnGlow, true)
            .background(GlowBackground(colors: colors, intensity: intensity).clipShape(shape))
            .overlay(shape.strokeBorder(Color.dsCardBorder))
    }
}
