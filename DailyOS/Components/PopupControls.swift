import SwiftUI

// Shared look of DailyOS's popups: the menu bar panel, the reminder alert and the update window.

extension Color {
    /// The DailyOS teal, whatever accent colour macOS is set to.
    static let dsBrand = Color("AccentColor")
    /// Text on `dsBrand`: white on the deep light-mode teal, near-black on the bright dark-mode one.
    static let dsOnBrand = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.05, alpha: 1) : .white
    })
    /// Main button on a glow card: near-black in light mode, white in dark mode.
    static let dsInk = Color(nsColor: NSColor(name: nil) { appearance in
        NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 1 : 0.09, alpha: 1)
    })
    static let dsOnInk = Color(nsColor: NSColor(name: nil) { appearance in
        NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.05 : 1, alpha: 1)
    })
    /// Other buttons on a glow card.
    static let dsGlowControl = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.08, alpha: 0.75) : .white
    })
    /// Orange that stays readable as small text on a light background.
    static let dsWarningText = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .systemOrange : NSColor(srgbRed: 0.68, green: 0.33, blue: 0, alpha: 1)
    })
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
        @Environment(\.isOnGlow) private var isOnGlow
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.system(size: style.height >= 40 ? 15 : 13, weight: style.kind == .primary ? .semibold : .medium))
                .lineLimit(1)
                .foregroundStyle(foreground)
                .padding(.horizontal, style.kind == .quiet ? 10 : 16)
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .background(Capsule().fill(background))
                .overlay(Capsule().strokeBorder(Color.dsBrand, lineWidth: 2).padding(-3).opacity(isFocused ? 1 : 0))
                .contentShape(Capsule())
                .opacity(isEnabled ? 1 : 0.45)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }

        private var foreground: Color {
            switch style.kind {
            case .primary: isOnGlow ? .dsOnInk : .dsOnBrand
            case .secondary: .primary
            case .quiet: isHovering || isOnGlow ? .primary : .secondary
            }
        }

        private var background: Color {
            let pressed = configuration.isPressed
            if isOnGlow {
                if style.kind == .primary { return .dsInk.opacity(pressed ? 0.7 : (isHovering ? 0.85 : 1)) }
                return .dsGlowControl.opacity(pressed ? 0.7 : (isHovering ? 1 : 0.85))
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

/// Done, Snooze (with other durations behind the arrow) and Skip, in one row. With `onStart`,
/// Start takes Done's place and Done moves behind the arrow.
struct ReminderActionRow: View {
    let snoozeMinutes: Int
    /// Return marks the reminder done. Only where nothing else could be typing.
    var doneIsDefault = false
    var height: CGFloat = 32
    var onStart: (() -> Void)?
    let onDone: () -> Void
    /// `nil` means the reminder's own snooze time.
    let onSnooze: (Int?) -> Void
    let onSkip: () -> Void
    @Environment(\.isOnGlow) private var isOnGlow

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Button(action: onStart ?? onDone) {
                Label(onStart == nil ? String(localized: "Done") : String(localized: "Start"), systemImage: onStart == nil ? "checkmark" : "play.fill")
            }
            .buttonStyle(.popup(.primary, fillsWidth: true, height: height))
            .keyboardShortcut(doneIsDefault ? .defaultAction : nil)
            .help(onStart == nil ? String(localized: "Mark as done") : String(localized: "Start a guided break"))

            HStack(spacing: 0) {
                Button { onSnooze(nil) } label: {
                    Text("Snooze").padding(.leading, 14).padding(.trailing, 8).frame(height: height).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Snooze for \(Formatters.duration(minutes: snoozeMinutes))")
                .accessibilityLabel("Snooze for \(Formatters.duration(minutes: snoozeMinutes))")
                Menu {
                    if onStart != nil {
                        Button("Mark as Done", action: onDone)
                        Divider()
                    }
                    Section("Snooze For") {
                        ForEach(ReminderDraft.snoozeOptions, id: \.self) { minutes in
                            Button(Formatters.duration(minutes: minutes)) { onSnooze(minutes) }
                        }
                    }
                    PauseMenuItems()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(isOnGlow ? .primary : .secondary)
                        .frame(width: 26, height: height)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Other snooze times, and pause")
                .accessibilityLabel("More choices")
            }
            .font(.system(size: height >= 40 ? 15 : 13, weight: .medium))
            .background(Capsule().fill(isOnGlow ? Color.dsGlowControl.opacity(0.85) : Color.primary.opacity(0.075)))
            .hoverHighlight(cornerRadius: height / 2)

            Button("Skip", action: onSkip)
                .buttonStyle(.popup(.secondary, height: height))
        }
    }
}

/// Solid rounded tile with the category's symbol, for the one reminder a popup is about.
struct CategoryTile: View {
    let category: ReminderCategory
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: category.symbolName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(category.color))
            .accessibilityHidden(true)
    }
}
