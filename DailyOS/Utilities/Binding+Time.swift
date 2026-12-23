import SwiftUI

extension Binding where Value == Int {
    /// Minutes since midnight as a time of day, for a `DatePicker`.
    var asTime: Binding<Date> {
        Binding<Date>(
            get: { Calendar.current.date(on: Date(), minuteOfDay: wrappedValue) ?? Date() },
            set: { wrappedValue = Calendar.current.minuteOfDay(for: $0) }
        )
    }
}
