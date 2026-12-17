// AppKit rather than Foundation: see ModelStoreTests.
import AppKit
import Carbon.HIToolbox
import Testing

@testable import Rifo

struct SystemAppTests {
    private func temporaryDirectory() -> String {
        NSTemporaryDirectory() + "rifo-test-\(UUID().uuidString)"
    }

    private func withExternalLock(at path: String, body: () -> Void) throws {
        let process = Process()
        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let script = [
            "import fcntl, sys",
            "f = open(sys.argv[1], 'a+')",
            "fcntl.lockf(f, fcntl.LOCK_EX | fcntl.LOCK_NB)",
            "print('ready', flush=True)",
            "sys.stdin.read()",
        ].joined(separator: "; ")
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-c", script, path]
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        try process.run()
        defer {
            try? stdinPipe.fileHandleForWriting.close()
            process.waitUntilExit()
        }
        let ready = try stdoutPipe.fileHandleForReading.read(upToCount: 6)
        #expect(ready == Data("ready\n".utf8))
        body()
    }

    @Test func acquireLockSucceedsAndCreatesFile() throws {
        let directory = temporaryDirectory()
        let path = directory + "/rifo.lock"
        defer { try? FileManager.default.removeItem(atPath: directory) }

        let result = Launch.acquireLockDescriptor(path: path)
        defer {
            if let descriptor = result.descriptor { close(descriptor) }
        }
        #expect(result.status == .acquired)
        #expect(result.descriptor != nil)
        #expect(FileManager.default.fileExists(atPath: path))
    }

    @Test func acquireLockReturnsAlreadyRunningWhenHeldByAnotherProcess() throws {
        let directory = temporaryDirectory()
        let path = directory + "/rifo.lock"
        try FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }

        try withExternalLock(at: path) {
            #expect(Launch.acquireLock(path: path) == .alreadyRunning)
        }

        let afterRelease = Launch.acquireLockDescriptor(path: path)
        defer {
            if let descriptor = afterRelease.descriptor { close(descriptor) }
        }
        #expect(afterRelease.status == .acquired)
    }

    @Test func acquireLockReturnsFailedForDirectoryOrInvalidParent() throws {
        let directory = temporaryDirectory()
        try FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }

        #expect(Launch.acquireLock(path: directory) == .failed)

        let regularFile = directory + "/not-a-directory"
        try Data().write(to: URL(fileURLWithPath: regularFile))
        #expect(Launch.acquireLock(path: regularFile + "/rifo.lock") == .failed)
    }

    @Test func logVerboseGatesDebugAndFlushCompletes() {
        let previous = Log.isVerbose
        defer { Log.isVerbose = previous }

        Log.isVerbose = false
        var evaluated = false
        Log.debug(
            {
                evaluated = true
                return "suppressed"
            }())
        #expect(!evaluated)

        Log.isVerbose = true
        Log.debug(
            {
                evaluated = true
                return "emitted"
            }())
        #expect(evaluated)

        Log.isVerbose.toggle()
        #expect(!Log.isVerbose)
        Log.flush()
    }

    @Test func hotKeyCenterWithoutEventHandlerSkipsBindAndDeinitializesCleanly() {
        var center: HotKeyCenter? = HotKeyCenter { _ in }
        #expect(center?.hasEventHandler == false)
        #expect(center?.registeredCount == 0)

        let mainChord = KeyChord(keyCode: kVK_ANSI_H, modifiers: optionKey)
        let resizeChord = KeyChord(keyCode: kVK_ANSI_L, modifiers: optionKey)
        center?.bind(keys: [mainChord: .next], resizeKeys: [resizeChord: .resizeWider])
        #expect(center?.registeredCount == 0)

        center?.setResizeMode(true)
        #expect(center?.registeredCount == 0)

        center = nil
    }
}
