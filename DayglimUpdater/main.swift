import CryptoKit
import Foundation
import Security

/// Installs an update over the app this service lives in.
///
/// Dayglim itself is sandboxed, so it can't replace itself, and macOS marks every file it saves as
/// downloaded. This service isn't, does only this, and takes nothing on trust: it only fetches from Dayglim's
/// own releases, only replaces the app around it, and only with a newer version of the same app.
/// The app has a copy of this protocol, in `UpdateInstaller.swift`.
@objc(DayglimUpdateInstalling)
protocol UpdateInstalling {
    /// Answers `nil` once the new version is in place, or what went wrong.
    func install(from url: URL, size: Int, digest: String, version: String, reply: @escaping @Sendable (String?) -> Void)
}

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

final class Service: NSObject, UpdateInstalling, NSXPCListenerDelegate {
    private static let repositories = ["uxshihab/dayglim", "uxshihab/dailyos", "uxshihab/dailyos-releases"]

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: UpdateInstalling.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func install(from url: URL, size: Int, digest: String, version: String, reply: @escaping @Sendable (String?) -> Void) {
        Task.detached {
            do {
                try await Self.install(from: url, size: size, digest: digest, version: version)
                reply(nil)
            } catch {
                reply("\(error)")
            }
        }
    }

    private static func install(from url: URL, size: Int, digest: String, version: String) async throws {
        // Dayglim.app/Contents/XPCServices/DayglimUpdater.xpc
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard app.pathExtension == "app", let current = Info(app) else { throw Problem("Not inside an app: \(app.path)") }
        guard !app.path.contains("/AppTranslocation/"), !app.path.hasPrefix("/Volumes/") else { throw Problem("Opened from where it was downloaded") }
        guard url.scheme == "https", url.host == "github.com", url.user == nil, !url.path.contains(".."),
              repositories.contains(where: { url.path.lowercased().hasPrefix("/\($0)/releases/download/") }) else { throw Problem("Not one of Dayglim's releases") }
        guard current.isOlder(than: version) else { throw Problem("\(version) isn't newer than \(current.version)") }

        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("DayglimUpdate-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        let (temporary, response) = try await URLSession(configuration: configuration).download(from: url)
        let image = folder.appendingPathComponent("Dayglim.dmg")
        try files.moveItem(at: temporary, to: image)
        let data = try Data(contentsOf: image, options: .mappedIfSafe)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count == size else { throw Problem("The download is incomplete") }
        let found = "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard found == digest.lowercased() else { throw Problem("The download isn't what was published") }

        // Beside the app, on the same disk, so the two can trade places at once.
        let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: staging) }
        let staged = staging.appendingPathComponent("Dayglim.app", isDirectory: true)
        let mount = folder.appendingPathComponent("mount", isDirectory: true)
        try files.createDirectory(at: mount, withIntermediateDirectories: true)
        try run("/usr/bin/hdiutil", "attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path)
        do {
            defer { try? run("/usr/bin/hdiutil", "detach", mount.path, "-force") }
            try run("/usr/bin/ditto", mount.appendingPathComponent("Dayglim.app").path, staged.path)
        }

        guard let new = Info(staged), new.identifier == current.identifier, new.version == version else { throw Problem("The disk image holds something else") }
        try checkSignature(of: staged)
        guard renamex_np(staged.path, app.path, UInt32(RENAME_SWAP)) == 0 else { throw Problem("Couldn't replace \(app.path): \(String(cString: strerror(errno)))") }
        // Finder and the Dock look again when the folder's date changes.
        try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: app.path)
    }

    /// Every file is as it was signed.
    private static func checkSignature(of app: URL) throws {
        var code: SecStaticCode?
        var status = SecStaticCodeCreateWithPath(app as CFURL, [], &code)
        if status == errSecSuccess, let code {
            status = SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate), nil)
        }
        guard status == errSecSuccess else { throw Problem("The new version's signature is broken (\(status))") }
    }

    private static func run(_ tool: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Problem("\(tool) \(arguments.first ?? "") failed (\(process.terminationStatus))") }
    }

    /// Read from the file each time: `Bundle` remembers what was there before.
    private struct Info {
        let identifier, version: String

        init?(_ app: URL) {
            guard let values = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
                  let identifier = values["CFBundleIdentifier"] as? String, let version = values["CFBundleShortVersionString"] as? String else { return nil }
            (self.identifier, self.version) = (identifier, version)
        }

        func isOlder(than other: String) -> Bool { version.compare(other, options: .numeric) == .orderedAscending }
    }
}

let service = Service()
let listener = NSXPCListener.service()
listener.delegate = service
listener.resume()
