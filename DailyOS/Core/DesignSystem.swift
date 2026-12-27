import SwiftUI
import AppKit

/// Spacing, radii and type scale shared across DailyOS.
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

extension Color {
    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Raised surface for cards: white in light mode, a soft lift in dark mode.
    static let dsCard = dynamic(light: .white, dark: NSColor(white: 1, alpha: 0.055))
    static let dsCardBorder = dynamic(light: NSColor(white: 0, alpha: 0.07), dark: NSColor(white: 1, alpha: 0.08))
    static let dsSubtleFill = dynamic(light: NSColor(white: 0, alpha: 0.04), dark: NSColor(white: 1, alpha: 0.06))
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

/// Small circular icon button with a hover state.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 26
    /// In the popups and the menu bar panel, on macOS 26 and later.
    var isGlass = false

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        IconButtonBody(configuration: configuration, size: size, isGlass: isGlass)
    }

    private struct IconButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        let isGlass: Bool
        @Environment(\.isOnCard) private var isOnCard
        @State private var isHovering = false

        var body: some View {
            let fill = Color.primary.opacity(configuration.isPressed ? 0.12 : (isHovering ? 0.07 : 0))
            let label = configuration.label
                .font(.system(size: 12, weight: .semibold))
                .frame(width: size, height: size)
            Group {
                if isGlass {
                    label.glassControl(in: Circle(), isOnCard: isOnCard, fill: fill)
                } else {
                    label.background(Circle().fill(fill))
                }
            }
            .contentShape(Circle())
            .onHover { isHovering = $0 }
        }
    }
}

extension ButtonStyle where Self == IconButtonStyle {
    static var icon: IconButtonStyle { IconButtonStyle() }
    static var glassIcon: IconButtonStyle { IconButtonStyle(size: 28, isGlass: true) }
}
