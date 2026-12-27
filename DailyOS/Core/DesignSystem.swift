import SwiftUI
import AppKit

/// Spacing, radii and type scale shared across Dayglim.
enum DS {
    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 6
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 28
    }

    enum Radius {
        static let s: CGFloat = 6
        static let m: CGFloat = 10
        static let l: CGFloat = 14
    }

    static let contentPadding: CGFloat = 28
    static let maxContentWidth: CGFloat = 1180
    /// Width above which dashboards switch to a two-column layout.
    static let wideLayoutWidth: CGFloat = 900
}

extension Font {
    static let dsLargeTitle = Font.system(size: 26, weight: .bold)
    static let dsTitle = Font.system(size: 19, weight: .semibold)
    static let dsHeadline = Font.system(size: 13, weight: .semibold)
    static let dsBody = Font.system(size: 13)
    static let dsCaption = Font.system(size: 11, weight: .medium)
    static let dsMetric = Font.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit()
    static let dsTime = Font.system(size: 12, weight: .medium).monospacedDigit()
}

private extension NSColor {
    convenience init(rgb: Int, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    private static func adaptive(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }
    private static func adaptive(_ light: Int, _ dark: Int) -> Color { adaptive(light: NSColor(rgb: light), dark: NSColor(rgb: dark)) }

    // The logo's colours. Main buttons are Ink in light mode and Sun in dark mode, and text on Sun is always Ink.

    static let dsMain = adaptive(0x14203D, 0xFFC21F)
    static let dsMainHover = adaptive(0x2A3A66, 0xFFCF4D)
    static let dsMainPressed = adaptive(0x0A1228, 0xF2B200)
    static let dsOnMain = adaptive(0xFFFFFF, 0x14203D)
    /// The words on other buttons, and what's chosen among a few: Sun is left for what you do.
    static let dsInk = adaptive(0x14203D, 0xFFFFFF)
    static let dsOnInk = adaptive(0xFFFFFF, 0x14203D)
    /// Links, and small signs that tell you something.
    static let dsLink = adaptive(0x1766DB, 0x7DB8FF)
    /// Rings, bars and lines that show how much.
    static let dsChart = adaptive(0x2F86FF, 0x4F9BFF)
    static let dsDanger = adaptive(0xB3261E, 0xFF9A91)

    /// Behind a soft button: at rest, pointed at, pressed.
    static func dsSoft(_ step: Int = 0) -> Color { soft[step] }
    private static let soft: [Color] = zip([0.08, 0.13, 0.19], [0.13, 0.19, 0.26]).map {
        adaptive(light: NSColor(rgb: 0x14203D, alpha: $0), dark: NSColor(white: 1, alpha: $1))
    }
    static func dsDangerFill(_ step: Int = 0) -> Color { danger[step] }
    private static let danger: [Color] = zip([0xFDE8E6, 0xFAD7D3, 0xF5C2BD], [0.18, 0.26, 0.34]).map {
        adaptive(light: NSColor(rgb: $0), dark: NSColor(rgb: 0xFF6B5E, alpha: $1))
    }

    /// Raised surface for cards: white in light mode, a soft lift in dark mode.
    static let dsCard = adaptive(light: .white, dark: NSColor(white: 1, alpha: 0.055))
    static let dsCardBorder = adaptive(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.08))
    static let dsSubtleFill = adaptive(light: NSColor(white: 0, alpha: 0.04), dark: NSColor(white: 1, alpha: 0.06))
    /// Switched on, and done.
    static let dsOn = Color(red: 0.184, green: 0.62, blue: 0.341)
    /// The line at the present moment.
    static let dsNow = Color(red: 1, green: 0.353, blue: 0.239)
    static let dsCanvas = Color(nsColor: .windowBackgroundColor)
}

struct CardModifier: ViewModifier {
    var padding: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous).fill(Color.dsCard))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.l, style: .continuous).strokeBorder(Color.dsCardBorder))
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.035), radius: 2, y: 1)
    }
}

struct HoverHighlight: ViewModifier {
    var cornerRadius: CGFloat
    var isActive: Bool
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.primary.opacity(isActive && isHovering ? 0.045 : 0))
            )
            .onHover { hovering in
                withAnimation(.easeOut(duration: 0.12)) { isHovering = hovering }
            }
    }
}

extension View {
    func cardStyle(padding: CGFloat = DS.Spacing.l) -> some View {
        modifier(CardModifier(padding: padding))
    }

    func hoverHighlight(cornerRadius: CGFloat = DS.Radius.m, isActive: Bool = true) -> some View {
        modifier(HoverHighlight(cornerRadius: cornerRadius, isActive: isActive))
    }

    /// Centres page content and caps its width on very wide windows.
    func pageLayout() -> some View {
        padding(DS.contentPadding)
            .frame(maxWidth: DS.maxContentWidth, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
    }
}
