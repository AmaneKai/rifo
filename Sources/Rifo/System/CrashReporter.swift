import Darwin
import Foundation

// On a crash, writes the stack trace into rifo's log, then lets the crash go on, so macOS still
// writes its full report (Console › Crash Reports). Swift reports a failed precondition, an
// index out of range or a nil unwrapped by trapping, which only says "trace/BPT trap" in a
// terminal; this says where.
//
// A signal handler may only use async-signal-safe calls, so everything it needs, the file,
// the message and the frame buffer, is made before any crash, and the handler only writes.
// Symbols come out mangled; `./dev crash` shows the last trace demangled.
enum CrashReporter {
    private static let fatalSignals = [SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE]
    // Enough to see from the crash back to the run loop.
    fileprivate static let maxFrames: Int32 = 128
    // A stack overflow leaves no stack to run the handler on, so it gets one of its own.
    private static let alternateStackSize = Int(SIGSTKSZ) * 4

    static func install(logPath: String) {
        guard crashLog < 0 else { return }
        let directory = (logPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true)
        crashLog = open(
            logPath, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, Config.logFileMode)
        guard crashLog >= 0 else { return }
        crashHeader = strdup("\n=== rifo crashed; stack trace, innermost first ===\n")
        crashFooter = strdup("=== end of stack trace ===\n")
        crashFrames = .allocate(capacity: Int(maxFrames))
        installAlternateStack()
        for signal in fatalSignals { catchSignal(signal) }
    }

    private static func installAlternateStack() {
        var stack = stack_t()
        stack.ss_sp = UnsafeMutableRawPointer.allocate(
            byteCount: alternateStackSize, alignment: MemoryLayout<Int>.alignment)
        stack.ss_size = alternateStackSize
        stack.ss_flags = 0
        sigaltstack(&stack, nil)
    }

    private static func catchSignal(_ signal: Int32) {
        var action = sigaction()
        action.__sigaction_u.__sa_handler = handleCrash
        action.sa_flags = SA_ONSTACK | SA_RESETHAND
        sigemptyset(&action.sa_mask)
        for fatal in fatalSignals { sigaddset(&action.sa_mask, fatal) }
        sigaction(signal, &action, nil)
    }
}

// Globals rather than static properties: the handler is a C function and cannot capture, and a
// lazily initialised static could allocate inside it.
private var crashLog: Int32 = -1
private var crashHeader: UnsafeMutablePointer<CChar>?
private var crashFooter: UnsafeMutablePointer<CChar>?
private var crashFrames: UnsafeMutablePointer<UnsafeMutableRawPointer?>?

private let crashTimeLimit: UInt32 = 5

// Writes the trace, puts the signal back to its default and raises it again: the process then
// dies as it would have, with the same signal, and macOS records the crash.
private func handleCrash(_ signal: Int32) {
    // Reading symbols can wait on a lock the crash left held. SIGALRM then ends the process, so
    // it never hangs holding the hotkeys.
    alarm(crashTimeLimit)
    if let crashHeader { write(crashLog, crashHeader, strlen(crashHeader)) }
    if let crashFrames {
        let count = backtrace(crashFrames, CrashReporter.maxFrames)
        backtrace_symbols_fd(crashFrames, count, crashLog)
    }
    if let crashFooter { write(crashLog, crashFooter, strlen(crashFooter)) }
    Darwin.signal(signal, SIG_DFL)
    raise(signal)
}
