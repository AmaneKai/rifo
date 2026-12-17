import Foundation

// Everything rifo has to say goes to ~/Library/Logs/rifo.log, which Console.app shows. The
// launch agent sends rifo's stderr there too, so crash messages from the Swift runtime and
// CrashReporter's stack traces land in the same file, in order. Messages also go to stderr
// when it is a terminal, for running rifo by hand.
enum Log {
    enum Level: String {
        case error, warning, info, debug
    }

    // Past this size, the log moves to rifo.log.1 and starts empty.
    private static let maxFileSize: Int64 = 1024 * 1024
    private static let queue = DispatchQueue(label: "dev.rifo.log")
    // Confined to `queue`.
    private static let timestampFormatter = ISO8601DateFormatter()
    nonisolated(unsafe) private static var bytesWritten: Int64 = 0
    private static let file: FileHandle? = openFile()
    private static let writesToTerminal = isatty(STDERR_FILENO) != 0
    private static let verboseLock = NSLock()
    nonisolated(unsafe) private static var _isVerbose = false

    // `rifo debug-log` turns on a trace of every key, window event, focus change and window
    // move.
    static var isVerbose: Bool {
        get { verboseLock.withLock { _isVerbose } }
        set { verboseLock.withLock { _isVerbose = newValue } }
    }

    static func error(_ message: String) { write(.error, message) }

    static func warning(_ message: String) { write(.warning, message) }

    static func info(_ message: String) { write(.info, message) }

    // Waits for everything logged so far to be written, before the process exits.
    static func flush() {
        queue.sync {}
    }

    // Not even formatted unless verbose, so tracing costs nothing when off.
    static func debug(_ message: @autoclosure () -> String) {
        guard isVerbose else { return }
        write(.debug, message())
    }

    private static func write(_ level: Level, _ message: String) {
        let timestamp = Date()
        queue.async {
            let stamp = timestampFormatter.string(from: timestamp)
            let data = Data("\(stamp) [\(level.rawValue)] \(message)\n".utf8)
            writeToFile(data)
            if writesToTerminal { try? FileHandle.standardError.write(contentsOf: data) }
        }
    }

    private static func writeToFile(_ data: Data) {
        guard let file else { return }
        guard (try? file.write(contentsOf: data)) != nil else { return }
        bytesWritten += Int64(data.count)
        rotateIfLarge(Config.logPath, file.fileDescriptor)
    }

    // Appending, never seeking: the launch agent's stderr writes to the same file, and both
    // must add to its end. Rotation renames a copy and empties the file in place, so stderr,
    // opened before rifo started, keeps pointing at the live log.
    private static func openFile() -> FileHandle? {
        let path = Config.logPath
        try? FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent,
            withIntermediateDirectories: true)
        let descriptor = open(
            path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, Config.logFileMode)
        guard descriptor >= 0 else { return nil }
        var status = stat()
        if fstat(descriptor, &status) == 0 {
            bytesWritten = Int64(status.st_size)
        }
        rotateIfLarge(path, descriptor)
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    private static func rotateIfLarge(_ path: String, _ descriptor: Int32) {
        guard bytesWritten > maxFileSize else { return }
        // Reset before attempting so a failed rotation backs off for another `maxFileSize`.
        bytesWritten = 0
        let previous = path + ".1"
        try? FileManager.default.removeItem(atPath: previous)
        guard (try? FileManager.default.copyItem(atPath: path, toPath: previous)) != nil else {
            return
        }
        _ = ftruncate(descriptor, 0)
    }
}
