import Foundation

enum Launch {
    static func acquireLock() -> Bool {
        let directory = (Config.lockPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: directory,
            withIntermediateDirectories: true)
        let descriptor = open(Config.lockPath, O_CREAT | O_RDWR, Config.lockFileMode)
        guard descriptor >= 0 else {
            Log.error("cannot open \(Config.lockPath)")
            return false
        }
        // The descriptor stays open for the life of the process: closing it releases the lock.
        return lockf(descriptor, F_TLOCK, 0) == 0
    }

    // Commands go to the running instance, which owns the menu bar and the tab order.
    static func send(_ argument: String) -> Never {
        guard let command = Command(rawValue: argument) else {
            let usage = Command.allCases.map(\.rawValue).joined(separator: "|")
            Log.error("usage: rifo [\(usage)]")
            exit(EXIT_FAILURE)
        }
        DistributedNotificationCenter.default().postNotificationName(
            command.notificationName, object: nil, userInfo: nil, deliverImmediately: true)
        exit(EXIT_SUCCESS)
    }
}
