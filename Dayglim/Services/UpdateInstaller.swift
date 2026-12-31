import Foundation

/// The same as in `DayglimUpdater/main.swift`.
@objc(DayglimUpdateInstalling)
protocol UpdateInstalling {
    func install(from url: URL, size: Int, digest: String, version: String, reply: @escaping @Sendable (String?) -> Void)
}

/// Asks the service inside Dayglim, which isn't sandboxed, to put a new version in this one's place.
enum UpdateInstaller {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    static func install(_ asset: ReleaseInfo.Asset, version: String) async throws {
        // Without GitHub's fingerprint there's nothing to check the download against.
        guard let digest = asset.digest, digest.hasPrefix("sha256:") else { throw Failure(errorDescription: "No fingerprint") }
        let connection = NSXPCConnection(serviceName: "com.dailyos.DailyOS.Updater")
        connection.remoteObjectInterface = NSXPCInterface(with: UpdateInstalling.self)
        defer { connection.invalidate() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let answer = Answer(continuation)
            connection.interruptionHandler = { answer.give("The updater stopped") }
            connection.invalidationHandler = { answer.give("The updater didn't start") }
            connection.resume()
            let service = connection.remoteObjectProxyWithErrorHandler { answer.give($0.localizedDescription) } as? UpdateInstalling
            service?.install(from: asset.downloadURL, size: asset.size, digest: digest, version: version) { answer.give($0) }
        }
    }

    /// Only the first answer counts.
    private final class Answer: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Void, Error>?

        init(_ continuation: CheckedContinuation<Void, Error>) { self.continuation = continuation }

        func give(_ problem: String?) {
            let waiting = lock.withLock { let waiting = continuation; continuation = nil; return waiting }
            if let problem { waiting?.resume(throwing: Failure(errorDescription: problem)) } else { waiting?.resume() }
        }
    }
}
