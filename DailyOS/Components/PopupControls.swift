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

    var body: some View {
        HStack(spacing: DS.Spacing.s) {
            Button(action: onStart ?? onDone) {
                Label(onStart == nil ? String(localized: "Done") : String(localized: "Start"), systemImage: onStart == nil ? "checkmark" : "play.fill")
            }
            .buttonStyle(.app(.primary, fillsWidth: true, height: height))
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
            .hoverHighlight(cornerRadius: AppButtonStyle.radius(height))
            .background(RoundedRectangle(cornerRadius: AppButtonStyle.radius(height), style: .continuous).fill(Color.dsSoft()))
            .fixedSize()
        }
    }
}
