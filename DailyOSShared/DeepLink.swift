import Foundation

/// `dailyos://` links: widgets open these, and they work from Terminal or Shortcuts too,
/// e.g. `open dailyos://habits`.
enum DeepLink: String, CaseIterable, Equatable {
    case today, habits, schedule, insights, settings
    case newReminder = "new-reminder"

    static let scheme = "dailyos"

    var url: URL { URL(string: "\(Self.scheme)://\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme else { return nil }
        // dailyos://habits has host "habits"; also accept dailyos:habits and dailyos:///habits.
        let name = url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        self.init(rawValue: name.lowercased())
    }
}
