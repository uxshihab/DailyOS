import SwiftUI

/// Settings → Weekly Summary.
struct WeeklySummarySettingsSection: View {
    @Environment(AppModel.self) private var app
    @AppStorage(Prefs.weeklySummary) private var isOn = true
    @AppStorage(Prefs.weeklySummaryDay) private var weekday = 1
    @AppStorage(Prefs.weeklySummaryTime) private var minute = 18 * 60

    var body: some View {
        Section {
            Toggle("Sum up my week", isOn: $isOn)
            Group {
                Picker("Day", selection: $weekday) {
                    ForEach(Calendar.current.orderedWeekdays, id: \.self) {
                        Text(Calendar.current.standaloneWeekdaySymbols[$0 - 1]).tag($0)
                    }
                }
                DatePicker("Time", selection: $minute.asTime, displayedComponents: .hourAndMinute)
            }
            .disabled(!isOn)
            HStack {
                Spacer()
                Button("Show It Now") { app.showWeeklySummaryNow() }
            }
        } header: {
            Text("Weekly Summary")
        } footer: {
            Text("Once a week: what you got done, how it compares with the week before, your best streak and what you left blank most. It's also at the top of Report.")
        }
        .onChange(of: [isOn ? 1 : 0, weekday, minute]) { _, _ in app.scheduleNotificationRefresh() }
    }
}
