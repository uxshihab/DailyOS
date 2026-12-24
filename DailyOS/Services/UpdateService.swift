import Foundation

enum UpdateError: LocalizedError {
    case notConfigured, nothingPublished, busy, server(Int), untrustedDownload, incompleteDownload

    var errorDescription: String? {
        switch self {
        case .notConfigured: String(localized: "This build doesn't know where to look for updates.")
        case .nothingPublished: String(localized: "DailyOS couldn't find any published version. Try again later.")
        case .busy: String(localized: "GitHub is limiting requests from this network. Try again in an hour.")
        case .server(let code): String(localized: "GitHub answered with an error (\(code)). Try again later.")
        case .untrustedDownload: String(localized: "The update isn't hosted where DailyOS publishes its releases, so it wasn't downloaded.")
        case .incompleteDownload: String(localized: "The download didn't finish. Check your connection and try again.")
        }
    }
}

/// Reads DailyOS's public releases on GitHub. Requests carry no personal data, no account
/// and no identifier, and no cookies are kept.
enum UpdateService {
    /// Where releases are published. More than one, so updates keep coming if either of them
    /// is private or left behind.
    static var repositories: [String] {
        let names = Bundle.main.infoDictionary?["DailyOSUpdateRepositories"] as? [String] ?? []
        return names.filter(UpdatePolicy.isValidRepository)
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    /// The newest release in any of the repositories, or `nil` when nothing is published.
    static func latestRelease() async throws -> ReleaseInfo? {
        let repositories = repositories
        guard !repositories.isEmpty else { throw UpdateError.notConfigured }
        var found: [ReleaseInfo] = []
        var failure: Error?
        for repository in repositories {
            do {
                if let release = try await latestRelease(in: repository) { found.append(release) }
            } catch {
                failure = error
            }
        }
        // One that can't be read doesn't matter as long as another answers with a release.
        if found.isEmpty, let failure { throw failure }
        return UpdatePolicy.newest(found)
    }

    /// `nil` when nothing is published or the repository isn't public: GitHub answers both
    /// the same way.
    private static func latestRelease(in repository: String) async throws -> ReleaseInfo? {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw UpdateError.notConfigured
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("DailyOS", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return try ReleaseInfo.decode(data)
        case 404: return nil
        case 403, 429: throw UpdateError.busy
        case let code: throw UpdateError.server(code)
        }
    }

    /// Downloads the disk image to the Downloads folder.
    static func download(_ asset: ReleaseInfo.Asset, version: String) async throws -> URL {
        guard repositories.contains(where: { UpdatePolicy.isTrustedDownload(asset.downloadURL, repository: $0) }) else {
            throw UpdateError.untrustedDownload
        }
        let (temporary, response) = try await session.download(from: asset.downloadURL)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let size = try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard (response as? HTTPURLResponse)?.statusCode == 200, size == asset.size else {
            throw UpdateError.incompleteDownload
        }
        let folder = try FileManager.default.url(for: .downloadsDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        // Never replaces a file that's already there.
        var destination = folder.appendingPathComponent("DailyOS \(version).dmg")
        var copy = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appendingPathComponent("DailyOS \(version) \(copy).dmg")
            copy += 1
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }
}
