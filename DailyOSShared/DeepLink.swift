import Foundation

/// `dayglim://` links: widgets open these, and they work from Terminal or Shortcuts too,
/// e.g. `open dayglim://habits`.
enum DeepLink: String, CaseIterable, Equatable {
    case today, habits, schedule, insights, settings
    case newReminder = "new-reminder"

    static let scheme = "dayglim"
    /// From before 1.3.0, when the app was called DailyOS. Links people saved still work.
    static let oldScheme = "dailyos"

    var url: URL { URL(string: "\(Self.scheme)://\(rawValue)")! }

    init?(url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == Self.scheme || scheme == Self.oldScheme else { return nil }
        // dayglim://habits has host "habits"; also accept dayglim:habits and dayglim:///habits.
        let name = url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.init(rawValue: name.lowercased())
    }
}
