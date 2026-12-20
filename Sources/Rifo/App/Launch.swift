import Foundation

enum LockStatus {
    case acquired
    case alreadyRunning
    case failed
}

enum Launch {
    static func acquireLock() -> LockStatus {
        let path = Config.lockPath
        let directory = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: directory,
            withIntermediateDirectories: true)
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, Config.lockFileMode)
        guard descriptor >= 0 else {
            let reason = String(cString: strerror(errno))
            Log.error("cannot open \(path): \(reason)")
            Log.flush()
            return .failed
        }
        // The descriptor stays open for the life of the process: closing it releases the lock.
        if lockf(descriptor, F_TLOCK, 0) != 0 {
            let lockError = errno
            close(descriptor)
            if lockError == EACCES || lockError == EAGAIN {
                return .alreadyRunning
            }
            let reason = String(cString: strerror(lockError))
            Log.error("cannot lock \(path): \(reason)")
            Log.flush()
            return .failed
        }
        return .acquired
    }

    static func fail(_ message: String) -> Never {
        try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
        exit(EXIT_FAILURE)
    }

    // Commands go to the running instance, which owns the menu bar and the tab order.
    static func send(_ argument: String) -> Never {
        guard let command = Command(rawValue: argument) else {
            let usage = Command.allCases.map(\.rawValue).joined(separator: "|")
            fail("usage: rifo [\(usage)]")
        }
        guard let reply = CommandSocket.send(command, to: Config.socketPath) else {
            fail("rifo is not running, or did not answer")
        }
        guard reply == CommandSocket.Reply.done.rawValue else { fail(reply) }
        exit(EXIT_SUCCESS)
    }
}
