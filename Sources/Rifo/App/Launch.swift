import Foundation

enum Launch {
    static func acquireLock() -> Bool {
        let directory = (Config.lockPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: directory,
            withIntermediateDirectories: true)
        let descriptor = open(
            Config.lockPath, O_CREAT | O_RDWR | O_CLOEXEC, Config.lockFileMode)
        guard descriptor >= 0 else {
            let reason = String(cString: strerror(errno))
            Log.error("cannot open \(Config.lockPath): \(reason)")
            Log.flush()
            return false
        }
        // The descriptor stays open for the life of the process: closing it releases the lock.
        if lockf(descriptor, F_TLOCK, 0) != 0 {
            let lockError = errno
            if lockError != EACCES, lockError != EAGAIN {
                let reason = String(cString: strerror(lockError))
                Log.error("cannot lock \(Config.lockPath): \(reason)")
                Log.flush()
            }
            close(descriptor)
            return false
        }
        return true
    }

    // Commands go to the running instance, which owns the menu bar and the tab order.
    static func send(_ argument: String) -> Never {
        guard let command = Command(rawValue: argument) else {
            let usage = Command.allCases.map(\.rawValue).joined(separator: "|")
            let message = Data("usage: rifo [\(usage)]\n".utf8)
            try? FileHandle.standardError.write(contentsOf: message)
            exit(EXIT_FAILURE)
        }
        DistributedNotificationCenter.default().postNotificationName(
            command.notificationName, object: nil, userInfo: nil, deliverImmediately: true)
        exit(EXIT_SUCCESS)
    }
}
