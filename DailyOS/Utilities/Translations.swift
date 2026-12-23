import Foundation

/// Recognises DailyOS's own texts in any of its languages, so a reminder added from a template
/// in one language is still known as that template after the language changes.
struct Translations {
    static let bundled = Translations(tables: Bundle.main.localizations.compactMap { language in
        Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language)
            .flatMap { NSDictionary(contentsOf: $0) as? [String: String] }
    })

    private let sources: [String: Set<String>]

    init(tables: [[String: String]]) {
        var sources: [String: Set<String>] = [:]
        for table in tables {
            for (source, text) in table { sources[text.lowercased(), default: []].insert(source.lowercased()) }
        }
        self.sources = sources
    }

    /// The text itself and every source text it is a translation of, lowercased.
    func identities(of text: String) -> Set<String> {
        let text = text.lowercased()
        return (sources[text] ?? []).union([text])
    }
}
