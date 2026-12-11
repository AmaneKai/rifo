import Foundation

struct ServerAnswer: Decodable {
    let exitCode: Int32
    let stdout: String
}

// A client for AeroSpace's documented socket protocol (the "Socket protocol" section of its
// guide): a 4-byte version handshake, then little-endian length-prefixed JSON frames. One
// connection is kept open and reused, which avoids starting the `aerospace` CLI per call.
final class AeroSpaceSocket {
    private static let protocolVersion: UInt32 = 1
    private static let path = "/tmp/bobko.aerospace-\(NSUserName()).sock"
    private static let lengthSize = MemoryLayout<UInt32>.size
    // Guards against a corrupt length prefix asking for an absurd allocation.
    private static let maxFrameLength: UInt32 = 64 * 1024 * 1024
    private static let microsecondsPerSecond: Double = 1_000_000

    private let receiveTimeout: TimeInterval?
    private let lock = NSLock()
    private var descriptor: Int32?

    // A timeout keeps a hung AeroSpace from freezing the caller; event streams pass nil.
    init(receiveTimeout: TimeInterval?) {
        self.receiveTimeout = receiveTimeout
    }

    deinit {
        disconnect()
    }

    // One request, one answer; nil when AeroSpace cannot be reached. A connection that went
    // stale, for example after AeroSpace restarted, fails once and is reopened.
    func request(_ arguments: [String]) -> ServerAnswer? {
        lock.lock()
        defer { lock.unlock() }
        if let answer = attempt(arguments) { return answer }
        disconnect()
        return attempt(arguments)
    }

    // Sends one request, then hands every frame the server streams back to `onFrame` until
    // the connection ends. Used for `subscribe`.
    func stream(_ arguments: [String], onFrame: (Data) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        guard let descriptor = connectedDescriptor(),
            Self.writeRequest(arguments, to: descriptor)
        else {
            disconnect()
            return
        }
        while let frame = Self.readFrame(from: descriptor) { onFrame(frame) }
        disconnect()
    }

    private func attempt(_ arguments: [String]) -> ServerAnswer? {
        guard let descriptor = connectedDescriptor(),
            Self.writeRequest(arguments, to: descriptor),
            let frame = Self.readFrame(from: descriptor)
        else { return nil }
        return try? JSONDecoder().decode(ServerAnswer.self, from: frame)
    }

    private func connectedDescriptor() -> Int32? {
        if let descriptor { return descriptor }
        descriptor = Self.makeConnection(receiveTimeout: receiveTimeout)
        return descriptor
    }

    private func disconnect() {
        guard let descriptor else { return }
        close(descriptor)
        self.descriptor = nil
    }

    private static func makeConnection(receiveTimeout: TimeInterval?) -> Int32? {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return nil }
        configure(descriptor, receiveTimeout: receiveTimeout)
        guard connect(descriptor), writeUInt32(protocolVersion, to: descriptor),
            readUInt32(from: descriptor) == protocolVersion
        else {
            close(descriptor)
            return nil
        }
        return descriptor
    }

    private static func configure(_ descriptor: Int32, receiveTimeout: TimeInterval?) {
        // A write to a closed connection must fail with an error, not kill rifo with SIGPIPE.
        var enabled: Int32 = 1
        setsockopt(
            descriptor, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size))
        guard let receiveTimeout else { return }
        let wholeSeconds = receiveTimeout.rounded(.down)
        var timeout = timeval(
            tv_sec: Int(wholeSeconds),
            tv_usec: Int32((receiveTimeout - wholeSeconds) * microsecondsPerSecond))
        setsockopt(
            descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    }

    private static func connect(_ descriptor: Int32) -> Bool {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8)
        // The path must leave room for the terminating zero already in the zeroed buffer.
        guard pathBytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in buffer.copyBytes(from: pathBytes)
        }
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                Darwin.connect(
                    descriptor, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        return result == 0
    }

    private static func writeRequest(_ arguments: [String], to descriptor: Int32) -> Bool {
        let request: [String: Any] = [
            "args": arguments, "stdin": "", "windowId": NSNull(), "workspace": NSNull(),
        ]
        guard let payload = try? JSONSerialization.data(withJSONObject: request),
            let length = UInt32(exactly: payload.count)
        else { return false }
        return writeUInt32(length, to: descriptor) && writeAll(payload, to: descriptor)
    }

    private static func readFrame(from descriptor: Int32) -> Data? {
        guard let length = readUInt32(from: descriptor), length <= maxFrameLength else {
            return nil
        }
        return readExactly(Int(length), from: descriptor)
    }

    private static func writeUInt32(_ value: UInt32, to descriptor: Int32) -> Bool {
        withUnsafeBytes(of: value.littleEndian) { bytes in writeAll(Data(bytes), to: descriptor) }
    }

    private static func readUInt32(from descriptor: Int32) -> UInt32? {
        guard let data = readExactly(lengthSize, from: descriptor) else { return nil }
        let raw = data.withUnsafeBytes { bytes in bytes.loadUnaligned(as: UInt32.self) }
        return UInt32(littleEndian: raw)
    }

    private static func writeAll(_ data: Data, to descriptor: Int32) -> Bool {
        data.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { return buffer.isEmpty }
            var sent = 0
            while sent < buffer.count {
                let result = write(descriptor, base + sent, buffer.count - sent)
                if result < 0, errno == EINTR { continue }
                guard result > 0 else { return false }
                sent += result
            }
            return true
        }
    }

    // nil on end of stream, error or timeout.
    private static func readExactly(_ count: Int, from descriptor: Int32) -> Data? {
        var data = Data(count: count)
        let complete = data.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress else { return count == 0 }
            var received = 0
            while received < count {
                let result = read(descriptor, base + received, count - received)
                if result < 0, errno == EINTR { continue }
                guard result > 0 else { return false }
                received += result
            }
            return true
        }
        return complete ? data : nil
    }
}
