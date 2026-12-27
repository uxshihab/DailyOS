import SwiftUI

// Shared look of DailyOS's popups: the menu bar panel, the reminder cards and the update window.

extension Color {
    /// The DailyOS teal, whatever accent colour macOS is set to.
    static let dsBrand = Color("AccentColor")
    /// Text on `dsBrand`: white on the deep light-mode teal, near-black on the bright dark-mode one.
    static let dsOnBrand = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.05, alpha: 1) : .white
    })
    /// Main button on a card: near-black in light mode, white in dark mode.
    static let dsInk = Color(nsColor: NSColor(name: nil) { appearance in
        NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 1 : 0.09, alpha: 1)
    })
    static let dsOnInk = Color(nsColor: NSColor(name: nil) { appearance in
        NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.05 : 1, alpha: 1)
    })
    /// Other buttons on a card.
    static let dsCardControl = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.13) : NSColor(srgbRed: 0.925, green: 0.925, blue: 0.94, alpha: 1)
    })
    /// The surface of a floating card.
    static let dsPopup = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0.14, green: 0.14, blue: 0.157, alpha: 1) : .white
    })
    /// Orange that stays readable as small text on a light background.
    static let dsWarningText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .systemOrange : NSColor(srgbRed: 0.68, green: 0.33, blue: 0, alpha: 1)
    })
}

extension View {
    /// A control on Liquid Glass where macOS has it (26 and later), and on `fill` before that.
    /// On a card the glass is lightly tinted, so it stands out from the plain surface.
    @ViewBuilder
    func glassControl<S: Shape>(in shape: S, isOnCard: Bool, fill: Color) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(isOnCard ? Color.dsCardControl.opacity(0.18) : nil).interactive(), in: shape)
        } else {
            background(shape.fill(fill))
        }
        #else
        background(shape.fill(fill))
        #endif
    }
}

/// Rounded popup button: one filled primary action, soft secondary ones, quiet text-only ones.
struct PopupButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet }

    var kind: Kind = .secondary
    var fillsWidth = false
    var height: CGFloat = 32

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        PopupButtonBody(configuration: configuration, style: self)
    }

    private struct PopupButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let style: PopupButtonStyle
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isOnCard) private var isOnCard
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.system(size: style.height >= 40 ? 15 : 13, weight: style.kind == .primary ? .semibold : .medium))
                .lineLimit(1)
                .foregroundStyle(foreground)
                .padding(.horizontal, style.kind == .quiet ? 10 : 16)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .modifier(Backing(isSolid: style.kind == .primary, isOnCard: isOnCard, fill: background))
                .overlay(Capsule().strokeBorder(Color.dsBrand, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0))
                .contentShape(Capsule())
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }

        private var foreground: Color {
            switch style.kind {
            case .primary: isOnCard ? .dsOnInk : .dsOnBrand
            case .secondary: .primary
            case .quiet: isHovering || isOnCard || Self.hasGlass ? .primary : .secondary
            }
        }

        /// The main action stays solid, so it stands out from the glass around it.
        private struct Backing: ViewModifier {
            let isSolid: Bool
            let isOnCard: Bool
            let fill: Color

            func body(content: Content) -> some View {
                if isSolid {
                    content.background(Capsule().fill(fill))
                } else {
                    content.glassControl(in: Capsule(), isOnCard: isOnCard, fill: fill)
                }
            }
        }

        private static var hasGlass: Bool {
            if #available(macOS 26, *) { return true }
            return false
        }

        private var background: Color {
            let pressed = configuration.isPressed
            if isOnCard {
                if style.kind == .primary { return .dsInk.opacity(pressed ? 0.7 : (isHovering ? 0.85 : 1)) }
                return .dsCardControl.opacity(pressed ? 0.7 : (isHovering ? 1 : 0.85))
            }
            switch style.kind {
            case .primary: return .dsBrand.opacity(pressed ? 0.75 : (isHovering ? 0.88 : 1))
            case .secondary: return .primary.opacity(pressed ? 0.17 : (isHovering ? 0.12 : 0.075))
            case .quiet: return .primary.opacity(pressed ? 0.1 : (isHovering ? 0.055 : 0))
            }
        }
    }
}

extension ButtonStyle where Self == PopupButtonStyle {
    static func popup(_ kind: PopupButtonStyle.Kind, fillsWidth: Bool = false, height: CGFloat = 32) -> PopupButtonStyle {
        PopupButtonStyle(kind: kind, fillsWidth: fillsWidth, height: height)
    }
}

/// Done and Later in one row, with other times and Skip behind the arrow. With `onStart`,
/// Start takes Done's place and Done moves behind the arrow.
struct ReminderActionRow: View {
    let laterMinutes: Int
    var height: CGFloat = 32
    var onStart: (() -> Void)?
    let onDone: () -> Void
    /// `nil` means the reminder's own time for Later.
    let onLater: (Int?) -> Void
    let onSkip: () -> Void
    @Environment(\.isOnCard) private var isOnCard

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Button(action: onStart ?? onDone) {
                Label(onStart == nil ? String(localized: "Done") : String(localized: "Start"), systemImage: onStart == nil ? "checkmark" : "play.fill")
            }
            .buttonStyle(.popup(.primary, fillsWidth: true, height: height))
            .help(onStart == nil ? String(localized: "Mark as done") : String(localized: "Start a guided break"))

            HStack(spacing: 0) {
                Button { onLater(nil) } label: {
                    Text("Later").padding(.leading, 14).padding(.trailing, 6).frame(height: height).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Again in \(Formatters.duration(minutes: laterMinutes))")
                Menu {
                    if onStart != nil {
                        Button("Mark as Done", action: onDone)
                        Divider()
                    }
                    ForEach(ReminderDraft.snoozeOptions, id: \.self) { minutes in
                        Button("Again in \(Formatters.duration(minutes: minutes))") { onLater(minutes) }
                    }
                    Divider()
                    Button("Skip", action: onSkip)
                    PauseMenuItems()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isOnCard ? .primary : .secondary)
                        .frame(width: 26, height: height)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Other times, skip and pause")
                .accessibilityLabel("Other times, skip and pause")
            }
            .font(.system(size: height >= 40 ? 15 : 13, weight: .medium))
            .glassControl(in: Capsule(), isOnCard: isOnCard, fill: isOnCard ? Color.dsCardControl : Color.primary.opacity(0.075))
            .hoverHighlight(cornerRadius: height / 2)
            .fixedSize()
        }
    }
}
