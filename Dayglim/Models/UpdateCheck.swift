import Foundation

/// A dotted version such as "1.2.0" or "v1.10". Missing parts count as zero, so 1.2 == 1.2.0.
struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        var trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") { trimmed.removeFirst() }
        // "1.2.0-beta" and "1.2.0 (34)" compare as 1.2.0.
        let core = trimmed.prefix { $0.isNumber || $0 == "." }
        let numbers = core.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 != nil }) else { return nil }
        var values = numbers.compactMap { $0 }
        while values.count > 1, values.last == 0 { values.removeLast() }
        parts = values
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        for index in 0..<max(lhs.parts.count, rhs.parts.count) {
            let left = index < lhs.parts.count ? lhs.parts[index] : 0
            let right = index < rhs.parts.count ? rhs.parts[index] : 0
            if left != right { return left < right }
        }
        return false
    }

    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool { !(lhs < rhs) && !(rhs < lhs) }
}

/// The parts of a GitHub release (`GET /repos/{owner}/{repo}/releases/latest`) Dayglim uses.
struct ReleaseInfo: Decodable, Equatable, Identifiable {
    struct Asset: Decodable, Equatable {
        let name: String
        let downloadURL: URL
        let size: Int
        /// GitHub's fingerprint of the file: "sha256:…".
        var digest: String?

        enum CodingKeys: String, CodingKey {
            case name, size, digest
            case downloadURL = "browser_download_url"
        }
    }

    let tag: String
    let name: String?
    let notes: String?
    let pageURL: URL
    let publishedAt: Date?
    let isDraft: Bool
    let isPrerelease: Bool
    let assets: [Asset]

    var id: String { tag }

    enum CodingKeys: String, CodingKey {
        case name, assets
        case tag = "tag_name"
        case notes = "body"
        case pageURL = "html_url"
        case publishedAt = "published_at"
        case isDraft = "draft"
        case isPrerelease = "prerelease"
    }

    var version: AppVersion? { AppVersion(tag) }
    /// The disk image to download; if there's none, the release page is opened instead.
    var diskImage: Asset? { assets.first { $0.name.lowercased().hasSuffix(".dmg") } }

    static func decode(_ data: Data) throws -> ReleaseInfo {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ReleaseInfo.self, from: data)
    }
}

enum UpdateDecision: Equatable {
    case upToDate
    case available(ReleaseInfo)
    /// Newer, but the user chose Skip This Version for it.
    case skipped(ReleaseInfo)
}

enum UpdatePolicy {
    /// While Dayglim is running it checks this often (and once at every launch).
    static let interval: TimeInterval = 6 * 3600
    /// Opening Dayglim's window looks again too, unless it just did.
    static let intervalWhenOpened: TimeInterval = 10 * 60
    /// "Remind Me Later" waits this long before showing the same version again.
    static let remindLater: TimeInterval = 24 * 3600

    /// The release to offer, from the latest one of each repository: the highest version that
    /// has a disk image. One without it was only just published and is still being built.
    static func newest(_ releases: [ReleaseInfo]) -> ReleaseInfo? {
        let ready = releases.filter { $0.diskImage != nil }
        return (ready.isEmpty ? releases : ready).max { left, right in
            guard let old = left.version, let new = right.version else { return left.version == nil && right.version != nil }
            return old < new
        }
    }

    static func decide(current: String, release: ReleaseInfo, skippedVersion: String?) -> UpdateDecision {
        guard !release.isDraft, !release.isPrerelease, release.diskImage != nil,
              let latest = release.version, let installed = AppVersion(current), installed < latest else { return .upToDate }
        if let skippedVersion, let skipped = AppVersion(skippedVersion), skipped == latest { return .skipped(release) }
        return .available(release)
    }

    static func isCheckDue(lastCheck: Date?, now: Date, interval: TimeInterval = UpdatePolicy.interval) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval || now < lastCheck
    }

    /// Whether an automatic check should show the popup for this version now.
    static func shouldPrompt(version: String, remindLaterVersion: String?, remindLaterUntil: Date?, now: Date) -> Bool {
        guard remindLaterVersion == version, let until = remindLaterUntil else { return true }
        return now >= until
    }

    /// Only files attached to a release in one of Dayglim's own repositories are downloaded.
    static func isTrustedDownload(_ url: URL, repository: String) -> Bool {
        url.scheme == "https" && url.host == "github.com" && url.user == nil && !url.path.contains("..")
            && url.path.lowercased().hasPrefix("/\(repository.lowercased())/releases/download/")
    }

    /// "owner/name", from the app's Info.plist.
    static func isValidRepository(_ text: String) -> Bool {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return parts.count == 2 && parts.allSatisfy { !$0.isEmpty && $0.unicodeScalars.allSatisfy(allowed.contains) }
    }
}

/// The simple Markdown used in release notes, split into lines for the update popup.
enum ReleaseNotes {
    enum Line: Equatable {
        case heading(String), bullet(String), text(String)
    }

    /// Everything before the "Install" section: someone updating has already installed Dayglim.
    static func lines(_ markdown: String) -> [Line] {
        var result: [Line] = []
        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                let title = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                if title.lowercased().hasPrefix("install") { break }
                result.append(.heading(title))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                result.append(.bullet(line.dropFirst(2).trimmingCharacters(in: .whitespaces)))
            } else {
                result.append(.text(line))
            }
        }
        return result
    }
}
