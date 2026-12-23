import Foundation

/// Naming rules for the App Group that DailyOS shares with its widgets.
enum AppGroup {
    static let suffix = "com.dailyos.DailyOS"

    /// `ABCDE12345.com.dailyos.DailyOS` yes; `com.dailyos.DailyOS` (an ad-hoc build, where
    /// Xcode's team prefix is empty) no.
    static func isTeamPrefixed(_ group: String) -> Bool {
        let parts = group.split(separator: ".", maxSplits: 1)
        guard parts.count == 2, parts[1] == suffix, parts[0].count == 10 else { return false }
        return parts[0].allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
    }
}
