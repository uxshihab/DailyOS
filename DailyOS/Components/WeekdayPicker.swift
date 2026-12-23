import SwiftUI

/// Seven round toggles, ordered from the user's first weekday.
struct WeekdayPicker: View {
    @Binding var selection: Set<Int>
    var calendar: Calendar = .current

    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            ForEach(calendar.orderedWeekdays, id: \.self) { day in
                let isOn = selection.contains(day)
                Button {
                    if isOn { selection.remove(day) } else { selection.insert(day) }
                } label: {
                    Text(calendar.veryShortWeekdaySymbols[day - 1])
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(Circle().fill(isOn ? Color.accentColor : Color.dsSubtleFill))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(calendar.weekdaySymbols[day - 1])
                .accessibilityLabel(calendar.weekdaySymbols[day - 1])
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .animation(.easeOut(duration: 0.12), value: selection)
    }
}

#Preview {
    @Previewable @State var days: Set<Int> = Weekday.workdays
    WeekdayPicker(selection: $days).padding()
}
