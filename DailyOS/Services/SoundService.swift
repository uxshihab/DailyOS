import AppKit
import UserNotifications
import OSLog

/// Plays reminder sounds in-app and provides matching notification sounds.
///
/// `UNNotificationSound(named:)` only finds files in the app bundle or the app's
/// `Library/Sounds` folder, so the built-in macOS alert sounds are copied there once.
final class SoundService {
    static let shared = SoundService()

    private let logger = Logger(subsystem: "com.dailyos.DailyOS", category: "Sound")
    private var current: NSSound?
    private var installed = Set<String>()

    func play(_ sound: ReminderSound, volume: Double) {
        current?.stop()
        switch sound {
        case .none:
            return
        case .system:
            NSSound.beep()
        default:
            guard let nsSound = load(sound) else { return }
            nsSound.volume = Float(min(max(volume, 0), 1))
            nsSound.play()
            current = nsSound
        }
    }

    func load(_ sound: ReminderSound) -> NSSound? {
        if let file = sound.ownFile {
            return Bundle.main.url(forResource: file, withExtension: "wav").flatMap { NSSound(contentsOf: $0, byReference: true) }
        }
        return sound.systemName.flatMap { NSSound(named: NSSound.Name($0)) }
    }

    func notificationSound(for sound: ReminderSound) -> UNNotificationSound? {
        switch sound {
        case .none:
            return nil
        case .system:
            return .default
        default:
            if let file = sound.ownFile { return UNNotificationSound(named: UNNotificationSoundName("\(file).wav")) }
            guard let name = sound.systemName, installed.contains(name) else { return .default }
            return UNNotificationSound(named: UNNotificationSoundName("\(name).aiff"))
        }
    }

    func installNotificationSounds() {
        let fileManager = FileManager.default
        guard let library = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first else { return }
        let destination = library.appendingPathComponent("Sounds", isDirectory: true)
        do {
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            logger.error("Couldn't create sounds folder: \(error.localizedDescription, privacy: .public)")
            return
        }
        for name in ReminderSound.allCases.compactMap(\.systemName) {
            let source = URL(fileURLWithPath: "/System/Library/Sounds/\(name).aiff")
            let target = destination.appendingPathComponent("\(name).aiff")
            if fileManager.fileExists(atPath: target.path) {
                installed.insert(name)
                continue
            }
            do {
                try fileManager.copyItem(at: source, to: target)
                installed.insert(name)
            } catch {
                logger.notice("Sound \(name, privacy: .public) unavailable for notifications; using default.")
            }
        }
    }
}
