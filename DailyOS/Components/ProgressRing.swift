import SwiftUI

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 8
    var tint: Color = .accentColor

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress > 0 ? 1 : 0)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: progress)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(Formatters.percent(progress))
    }
}

#Preview {
    HStack(spacing: 20) {
        ProgressRing(progress: 0).frame(width: 60, height: 60)
        ProgressRing(progress: 0.42).frame(width: 60, height: 60)
        ProgressRing(progress: 1, tint: .green).frame(width: 60, height: 60)
    }
    .padding()
}
