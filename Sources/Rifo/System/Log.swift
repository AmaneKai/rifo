import Foundation

// Messages go to stderr and to ~/Library/Logs/rifo.log, which Console.app shows: rifo is
// started in the background, where stderr is usually thrown away.
enum Log {
    // Started afresh past this size, so a message repeated for days cannot fill the disk.
    private static let maxFileSize = 1024 * 1024
    private static let queue = DispatchQueue(label: "dev.rifo.log")
    private static let file: FileHandle? = openFile()

    static func error(_ message: String) {
        write("rifo: \(message)")
    }

    static func warning(_ message: String) {
        write("rifo: warning: \(message)")
    }

    private static func write(_ line: String) {
        let stamped = "\(ISO8601DateFormatter().string(from: Date())) \(line)\n"
        queue.async {
            FileHandle.standardError.write(Data("\(line)\n".utf8))
            file?.write(Data(stamped.utf8))
        }
    }

    private static func openFile() -> FileHandle? {
        let path = Config.logPath
        let manager = FileManager.default
        let size = (try? manager.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        if size > maxFileSize { try? manager.removeItem(atPath: path) }
        if !manager.fileExists(atPath: path) {
            try? manager.createDirectory(
                atPath: (path as NSString).deletingLastPathComponent,
                withIntermediateDirectories: true)
            manager.createFile(atPath: path, contents: nil)
        }
        let handle = FileHandle(forWritingAtPath: path)
        handle?.seekToEndOfFile()
        return handle
    }
}
