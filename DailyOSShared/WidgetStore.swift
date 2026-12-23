import Foundation
import OSLog
import Security

/// The folder DailyOS and its widget extension share (an App Group container): the widget
/// snapshot, plus a queue of widget button presses for DailyOS to apply.
///
/// The App Group is `<TeamID>.com.dailyos.DailyOS`. macOS lets a sandboxed app use a group
/// prefixed with its own team ID without asking, so widgets work once the app is signed
/// with a team (a free Apple ID in Xcode is enough). An ad-hoc signed build has no team,
/// so `WidgetStore.shared` is `nil` there and DailyOS says widgets are unavailable.
struct WidgetStore {
    let groupID: String
    let directory: URL
    private var snapshotURL: URL { directory.appendingPathComponent("widget-snapshot.json") }
    private var inboxURL: URL { directory.appendingPathComponent("WidgetInbox", isDirectory: true) }
    /// Darwin notification posted after queueing an action; sandboxed processes may use
    /// names prefixed with their App Group.
    var actionNotificationName: String { groupID + ".widget-action" }

    private static let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "Widgets")

    /// `nil` when this build isn't signed with a team, so there's no usable App Group.
    static let shared: WidgetStore? = {
        guard let groupID = signedGroupID(),
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else { return nil }
        let directory = container.appendingPathComponent("Library/Application Support/DailyOS", isDirectory: true)
        return WidgetStore(groupID: groupID, directory: directory)
    }()

    /// Why widgets are unavailable, for Settings; `nil` when they're available.
    static var unavailableReason: String? {
        shared == nil ? String(localized: "Widgets need DailyOS to be signed with your Apple ID team.") : nil
    }

    init(groupID: String, directory: URL) {
        self.groupID = groupID
        self.directory = directory
    }

    /// The App Group from this process's entitlements, if it carries a team ID prefix.
    static func signedGroupID() -> String? {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil),
              let groups = value as? [String] else { return nil }
        return groups.first { AppGroup.isTeamPrefixed($0) }
    }

    // MARK: Snapshot

    func readSnapshot() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return WidgetSnapshot.decode(data)
    }

    func write(_ snapshot: WidgetSnapshot) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try snapshot.encoded().write(to: snapshotURL, options: .atomic)
        } catch {
            Self.logger.error("Couldn't write widget snapshot: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Action queue

    /// Queues an action as its own file, so writers never overwrite each other.
    func enqueue(_ action: WidgetAction) {
        do {
            try FileManager.default.createDirectory(at: inboxURL, withIntermediateDirectories: true)
            let name = "\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString).json"
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .secondsSince1970
            try encoder.encode(action).write(to: inboxURL.appendingPathComponent(name), options: .atomic)
        } catch {
            Self.logger.error("Couldn't queue widget action: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Removes and returns queued actions, oldest first.
    func drainInbox() -> [WidgetAction] {
        let files = (try? FileManager.default.contentsOfDirectory(at: inboxURL, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        var actions: [WidgetAction] = []
        for file in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if let data = try? Data(contentsOf: file), let action = try? decoder.decode(WidgetAction.self, from: data) {
                actions.append(action)
            }
            try? FileManager.default.removeItem(at: file)
        }
        return actions
    }

    func postActionNotification() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(actionNotificationName as CFString), nil, nil, true)
    }
}
