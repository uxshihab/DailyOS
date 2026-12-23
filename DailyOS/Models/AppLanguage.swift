import Foundation

/// The language DailyOS shows. macOS reads the choice when an app starts, so a change takes
/// effect the next time DailyOS opens.
enum AppLanguage: String, CaseIterable, Identifiable {
    /// Whatever System Settings → Language & Region says.
    case system
    case english = "en"
    case bangla = "bn"

    /// Where macOS keeps an app's own language order.
    private static let systemKey = "AppleLanguages"
    /// Where macOS keeps an app's own region and digits.
    private static let localeKey = "AppleLocale"

    var id: String { rawValue }
    /// Languages are named in themselves, so anyone can find theirs.
    var title: String {
        switch self {
        case .system: String(localized: "Same as this Mac")
        case .english: "English"
        case .bangla: "বাংলা"
        }
    }

    static func saved(in store: UserDefaults = .standard) -> AppLanguage {
        AppLanguage(rawValue: store.string(forKey: Prefs.language) ?? "") ?? .system
    }

    func save(in store: UserDefaults = .standard) {
        store.set(rawValue, forKey: Prefs.language)
        if self == .system {
            store.removeObject(forKey: Self.systemKey)
        } else {
            store.set([rawValue], forKey: Self.systemKey)
        }
        if self == .bangla {
            // Outside Bangladesh and India macOS writes Bangla with English digits, unless told.
            store.set("bn_\(Self.region)@numbers=beng", forKey: Self.localeKey)
        } else {
            store.removeObject(forKey: Self.localeKey)
        }
    }

    /// The Mac's own region, which decides things like the first day of the week.
    private static var region: String {
        let mac = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[localeKey] as? String
        return (mac.flatMap { Locale(identifier: $0).region } ?? Locale.current.region)?.identifier ?? "BD"
    }
}
