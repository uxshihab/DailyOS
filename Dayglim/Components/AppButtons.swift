import SwiftUI

/// Dayglim's buttons. The main one is yellow with dark words, in light and dark mode, and the same size everywhere;
/// only cards made smaller or larger in Settings have it smaller or larger too. The ones beside it are soft,
/// small and frequent ones are quiet, and what can't be taken back is red. The same as in the Windows app.
struct AppButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet, danger }

    /// Of a main button, and of the ones beside it.
    static let standardHeight: CGFloat = 36

    var kind: Kind = .secondary
    var fillsWidth = false
    var height: CGFloat = AppButtonStyle.standardHeight

    static func radius(_ height: CGFloat) -> CGFloat { min(height * 0.29, 14) }

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        // A soft button that deletes says so by itself.
        AppButtonBody(configuration: configuration, style: self,
                      kind: kind == .secondary && configuration.role == .destructive ? .danger : kind)
    }

    private struct AppButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let style: AppButtonStyle
        let kind: Kind
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @State private var isHovering = false

        var body: some View {
            let radius = AppButtonStyle.radius(style.height)
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .font(.system(size: size, weight: kind == .primary ? .semibold : .medium))
                .lineLimit(1)
                .foregroundStyle(foreground)
                .padding(.horizontal, kind == .quiet ? 10 : (style.height <= 30 ? 11 : 16))
                .frame(maxWidth: style.fillsWidth ? .infinity : nil)
                .frame(height: style.height)
                .background(shape.fill(background))
                .overlay {
                    RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
                        .strokeBorder(Color.dsLink, lineWidth: 3).padding(-3).opacity(isFocused ? 1 : 0)
                }
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovering = $0 }
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }

        private var size: CGFloat { style.height >= 40 ? 15 : (style.height <= 30 ? 12 : 13) }

        private var foreground: Color {
            switch kind {
            case .primary: .dsOnMain
            case .secondary, .quiet: .dsInk
            case .danger: .dsDanger
            }
        }

        private var background: Color {
            let step = configuration.isPressed ? 2 : (isHovering ? 1 : 0)
            switch kind {
            case .primary: return [Color.dsMain, Color.dsMainHover, Color.dsMainPressed][step]
            case .secondary: return Color.dsSoft(step)
            case .quiet: return Color.dsInk.opacity([0, 0.07, 0.13][step])
            case .danger: return Color.dsDangerFill(step)
            }
        }
    }
}

extension ButtonStyle where Self == AppButtonStyle {
    static func app(_ kind: AppButtonStyle.Kind = .secondary, fillsWidth: Bool = false, height: CGFloat = AppButtonStyle.standardHeight) -> AppButtonStyle {
        AppButtonStyle(kind: kind, fillsWidth: fillsWidth, height: height)
    }
}

/// Small button with only an icon: bare until it's pointed at, or soft like the buttons beside it.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 26
    var isSoft = false

    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        IconButtonBody(configuration: configuration, size: size, isSoft: isSoft)
    }

    private struct IconButtonBody: View {
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        let isSoft: Bool
        @State private var isHovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: AppButtonStyle.radius(size), style: .continuous)
            let step = configuration.isPressed ? 2 : (isHovering ? 1 : 0)
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .frame(width: size, height: size)
                .background(shape.fill(isSoft ? Color.dsSoft(step) : Color.dsInk.opacity([0, 0.07, 0.13][step])))
                .contentShape(shape)
                .onHover { isHovering = $0 }
        }
    }
}

extension ButtonStyle where Self == IconButtonStyle {
    static var icon: IconButtonStyle { IconButtonStyle() }
    static func icon(size: CGFloat, isSoft: Bool = false) -> IconButtonStyle { IconButtonStyle(size: size, isSoft: isSoft) }
}

/// Switches and ticks are green everywhere: it means on, not Dayglim.
struct GreenToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Toggle(configuration).tint(Color.dsOn) }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        HStack {
            Button("Add Reminder") {}.buttonStyle(.app(.primary))
            Button("Cancel") {}
            Button("Edit") {}.buttonStyle(.app(.quiet))
            Button("Delete…", role: .destructive) {}
        }
        HStack {
            Button {} label: { Image(systemName: "plus") }.buttonStyle(.icon(size: 30, isSoft: true))
            Button("Done") {}.buttonStyle(.app(.primary)).disabled(true)
        }
    }
    .buttonStyle(.app())
    .padding(24)
}
