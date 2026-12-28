import SwiftUI

// What the reminder cards, the menu bar panel and the update window share.

extension Color {
    /// A quiet box on a card.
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

/// The main button of a card: like all of them, or the same in square pixels for the card that is made of them.
struct MainCardButton: View {
    let title: String
    var symbol: String?
    let height: CGFloat
    var isPixel = false
    let action: () -> Void

    var body: some View {
        if isPixel {
            Button(action: action) {
                Text(title).font(PixelFont.font(for: title, size: PixelButtonStyle.letters(height), otherwise: .system(size: height >= 40 ? 15 : 13, weight: .semibold)))
            }
            .buttonStyle(PixelButtonStyle(height: height))
        } else {
            Button(action: action) {
                if let symbol { Label(title, systemImage: symbol) } else { Text(title) }
            }
            .buttonStyle(.app(.primary, fillsWidth: true, height: height))
        }
    }
}

struct PixelButtonStyle: ButtonStyle {
    let height: CGFloat

    static func pixel(_ height: CGFloat) -> CGFloat { (height / 11).rounded() }
    static func letters(_ height: CGFloat) -> CGFloat { height * 0.62 }

    func makeBody(configuration: ButtonStyleConfiguration) -> some View { PixelButtonBody(configuration: configuration, height: height) }

    private struct PixelButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        @State private var isHovering = false

        var body: some View {
            let colors = [Color.dsMain, Color.dsMainHover, Color.dsMainPressed]
            configuration.label
                .lineLimit(1)
                .foregroundStyle(Color.dsOnMain)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(PixelBox(pixel: PixelButtonStyle.pixel(height)).fill(colors[configuration.isPressed ? 2 : (isHovering ? 1 : 0)]))
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
        }
    }
}

/// Done and Later in one row, with other times and Skip behind the arrow. With `onStart`,
/// Start takes Done's place and Done moves behind the arrow.
struct ReminderActionRow: View {
    let laterMinutes: Int
    var height: CGFloat = 32
    var isPixel = false
    var onStart: (() -> Void)?
    let onDone: () -> Void
    /// `nil` means the reminder's own time for Later.
    let onLater: (Int?) -> Void
    let onSkip: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var laterFont: Font {
        let font = Font.system(size: height >= 40 ? 15 : 13, weight: .medium)
        return isPixel ? PixelFont.font(for: String(localized: "Later"), size: PixelButtonStyle.letters(height), otherwise: font) : font
    }

    /// Behind Later and its arrow.
    @ViewBuilder private var box: some View {
        if isPixel {
            PixelBox(pixel: PixelButtonStyle.pixel(height)).fill(Color.white.opacity(colorScheme == .dark ? 0.14 : 1))
        } else {
            RoundedRectangle(cornerRadius: AppButtonStyle.radius(height), style: .continuous).fill(Color.dsSoft())
        }
    }

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            MainCardButton(title: onStart == nil ? String(localized: "Done") : String(localized: "Start"),
                           symbol: onStart == nil ? "checkmark" : "play.fill", height: height, isPixel: isPixel, action: onStart ?? onDone)
            .help(onStart == nil ? String(localized: "Mark as done") : String(localized: "Start a guided break"))

            HStack(spacing: 0) {
                Button { onLater(nil) } label: {
                    Text("Later").font(laterFont).padding(.leading, 14).padding(.trailing, 6).frame(height: height).contentShape(Rectangle())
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
            .foregroundStyle(Color.dsInk)
            .hoverHighlight(cornerRadius: isPixel ? 0 : AppButtonStyle.radius(height))
            .background(box)
            .fixedSize()
        }
    }
}
