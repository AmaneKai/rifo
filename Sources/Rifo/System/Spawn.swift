import Darwin
import Foundation

// Starts a program that answers for itself. A plain child is charged to rifo by macOS's privacy
// checks, so a terminal started here, and everything typed into it, would hold rifo's
// Accessibility permission.
enum Spawn {
    private typealias Disclaim =
        @convention(c) (
            UnsafeMutablePointer<posix_spawnattr_t?>, Int32
        ) -> Int32

    // Not in the public SDK; debuggers and browsers use it for the same reason.
    private static let disclaimName = "responsibility_spawnattrs_setdisclaim"
    // RTLD_DEFAULT, which the headers give as a macro Swift does not import.
    private static let everywhere = -2
    // Where programs a person installs live, which launchd's PATH leaves out.
    private static let extraPaths = [
        "/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin",
    ]

    // Calls `finished` with the exit status once the program ends.
    static func run(_ arguments: [String], finished: @escaping (Int32) -> Void) throws {
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        setUp(&attributes)
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        for stream in [STDIN_FILENO, STDOUT_FILENO, STDERR_FILENO] {
            posix_spawn_file_actions_addopen(&actions, stream, "/dev/null", O_RDWR, 0)
        }
        // Through env, so the config file may name a program without its full path.
        let argv = cStrings(["/usr/bin/env"] + arguments)
        let envp = cStrings(environment().map { "\($0.key)=\($0.value)" })
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let status = posix_spawn(&pid, "/usr/bin/env", &actions, &attributes, argv, envp)
        guard status == 0 else { throw POSIXError(POSIXErrorCode(rawValue: status) ?? .EPERM) }
        reap(pid, finished: finished)
    }

    static func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let path = environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let present = path.split(separator: ":").map(String.init)
        let added = extraPaths.filter { !present.contains($0) }
        environment["PATH"] = (present + added).joined(separator: ":")
        return environment
    }

    // No inherited descriptors, and the signals rifo ignores go back to their defaults.
    private static func setUp(_ attributes: inout posix_spawnattr_t?) {
        var signals = sigset_t()
        sigemptyset(&signals)
        for signal in [SIGHUP, SIGINT, SIGTERM, SIGPIPE] { sigaddset(&signals, signal) }
        posix_spawnattr_setsigdefault(&attributes, &signals)
        posix_spawnattr_setflags(
            &attributes, Int16(POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT))
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: everywhere), disclaimName)
        else {
            Log.warning("programs rifo starts will share its Accessibility permission")
            return
        }
        _ = unsafeBitCast(symbol, to: Disclaim.self)(&attributes, 1)
    }

    private static func cStrings(_ strings: [String]) -> [UnsafeMutablePointer<CChar>?] {
        strings.map { strdup($0) } + [nil]
    }

    private static func reap(_ pid: pid_t, finished: @escaping (Int32) -> Void) {
        // Watched rather than waited for: a terminal that stays open would hold a thread.
        let exit = DispatchSource.makeProcessSource(
            identifier: pid, eventMask: .exit, queue: .global(qos: .utility))
        // The handler holds the source, which lives until it has fired.
        exit.setEventHandler {
            var status: Int32 = 0
            while waitpid(pid, &status, 0) < 0, errno == EINTR {}
            exit.cancel()
            // The exit code, or for a program killed by a signal, the signal.
            finished(status & 0x7F == 0 ? status >> 8 : status & 0x7F)
        }
        exit.resume()
    }
}
