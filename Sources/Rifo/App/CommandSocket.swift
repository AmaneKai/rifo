import Darwin
import Foundation

// How `rifo <command>` reaches the running copy: a socket only this user can open. A sandboxed
// app cannot reach it, unlike a distributed notification, and the sender gets an answer.
enum CommandSocket {
    enum Reply: String {
        case done = "ok"
        case notReady = "rifo is waiting for Accessibility permission"
        case unknown = "unknown command"
    }

    // Longer than any command; whatever sends more is not rifo.
    private static let messageLimit = 64
    private static let timeout = timeval(tv_sec: 2, tv_usec: 0)
    private static let backlog: Int32 = 8
    private static let ownerOnlyDirectory = 0o700
    private static let ownerOnlySocket: mode_t = 0o600

    // Only the holder of the lock may call this: it removes the socket an earlier run left.
    static func listen(
        at path: String, handle: @escaping (Command) -> Reply
    ) -> DispatchSourceRead? {
        let directory = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes(
            [.posixPermissions: ownerOnlyDirectory], ofItemAtPath: directory)
        unlink(path)
        guard let server = open(path, then: bind) else { return nil }
        guard chmod(path, ownerOnlySocket) == 0, Darwin.listen(server, backlog) == 0 else {
            close(server)
            return nil
        }
        // Off the main thread, so a sender that says nothing cannot stall the hotkeys.
        let source = DispatchSource.makeReadSource(
            fileDescriptor: server, queue: DispatchQueue(label: "dev.rifo.commands"))
        source.setEventHandler { serve(server, handle: handle) }
        source.setCancelHandler { close(server) }
        source.resume()
        return source
    }

    // Nil when no rifo answers.
    static func send(_ command: Command, to path: String) -> String? {
        guard let client = open(path, then: connect) else { return nil }
        defer { close(client) }
        guard writeLine(command.rawValue, to: client) else { return nil }
        return readLine(from: client)
    }

    private static func serve(_ server: Int32, handle: @escaping (Command) -> Reply) {
        let client = accept(server, nil, nil)
        guard client >= 0 else { return }
        defer { close(client) }
        var user: uid_t = 0
        var group: gid_t = 0
        guard getpeereid(client, &user, &group) == 0, user == getuid() else { return }
        limit(client)
        guard let line = readLine(from: client) else { return }
        guard let command = Command(rawValue: line) else {
            _ = writeLine(Reply.unknown.rawValue, to: client)
            return
        }
        let reply = DispatchQueue.main.sync { handle(command) }
        _ = writeLine(reply.rawValue, to: client)
    }

    private static func open(
        _ path: String,
        then attach: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32
    ) -> Int32? {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        // One byte is left for the terminating zero.
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        _ = fcntl(descriptor, F_SETFD, FD_CLOEXEC)
        limit(descriptor)
        let size = socklen_t(MemoryLayout<sockaddr_un>.size)
        let status = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                attach(descriptor, $0, size)
            }
        }
        guard status == 0 else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    private static func limit(_ descriptor: Int32) {
        var limit = timeout
        let size = socklen_t(MemoryLayout<timeval>.size)
        setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &limit, size)
        setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &limit, size)
    }

    private static func writeLine(_ line: String, to descriptor: Int32) -> Bool {
        let bytes = Array((line + "\n").utf8)
        return write(descriptor, bytes, bytes.count) == bytes.count
    }

    private static func readLine(from descriptor: Int32) -> String? {
        var bytes: [UInt8] = []
        var byte: UInt8 = 0
        while bytes.count < messageLimit, read(descriptor, &byte, 1) == 1 {
            if byte == UInt8(ascii: "\n") { return String(bytes: bytes, encoding: .utf8) }
            bytes.append(byte)
        }
        return nil
    }
}
