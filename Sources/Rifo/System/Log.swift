import Foundation

enum Log {
    static func error(_ message: String) {
        FileHandle.standardError.write(Data("rifo: \(message)\n".utf8))
    }
}
