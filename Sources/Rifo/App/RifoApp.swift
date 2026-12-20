import AppKit

@main
enum RifoApp {
    // How often to look again while waiting for Accessibility permission.
    private static let permissionPollInterval: TimeInterval = 1
    // Kept for the life of the process, or the signal sources are cancelled.
    nonisolated(unsafe) private static var signalSources: [DispatchSourceSignal] = []
    nonisolated(unsafe) private static var commandSource: DispatchSourceRead?
    // False until Accessibility permission is granted.
    nonisolated(unsafe) private static var isReady = false

    static func main() {
        // A closed pipe or socket is an error to handle, not a reason to die.
        signal(SIGPIPE, SIG_IGN)
        // LaunchServices may add a process serial number, which is not a command.
        let arguments = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-psn_") }
        if arguments.count > 1 { Launch.fail("rifo takes one command at a time") }
        if let argument = arguments.first { Launch.send(argument) }
        switch Launch.acquireLock() {
        case .acquired:
            break
        case .alreadyRunning:
            // Another instance already runs the tabs; leaving quietly lets login hooks rerun.
            exit(EXIT_SUCCESS)
        case .failed:
            exit(EXIT_FAILURE)
        }
        // What rifo starts should not sit in `/`, where launchd leaves it.
        FileManager.default.changeCurrentDirectoryPath(NSHomeDirectory())
        AX.configure()
        let session = SessionMarker(path: Config.sessionPath)
        startDiagnostics(session)

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = TabController()
        let hotKeys = HotKeyCenter { [weak controller] in controller?.handle($0) }
        // Each needs the other, so both directions are wired here, once, before either starts.
        controller.onResizeMode = { [weak hotKeys] in hotKeys?.setResizeMode($0) }
        controller.onSettingsChange = { [weak hotKeys] in
            hotKeys?.bind(keys: $0.keys, resizeKeys: $0.resizeKeys)
        }
        listenForCommands(controller)
        startWhenTrusted(controller, hotKeys)
        withExtendedLifetime((controller, hotKeys)) { app.run() }
    }

    private static func listenForCommands(_ controller: TabController) {
        commandSource = CommandSocket.listen(at: Config.socketPath) { [weak controller] command in
            guard isReady, let controller else { return .notReady }
            controller.handle(command)
            return .done
        }
        if commandSource == nil { Log.error("cannot listen on \(Config.socketPath)") }
    }

    private static func startDiagnostics(_ session: SessionMarker) {
        CrashReporter.install(logPath: Config.logPath)
        Log.info("started, pid \(getpid())")
        if let started = session.begin(at: Date()) {
            Log.warning(
                "the run started \(started) ended without quitting: a crash or a forced kill. "
                    + "Look above for a stack trace, or in Console › Crash Reports.")
        }
        // Quitting, logging out and `launchctl bootout` are not crashes: launchd and the
        // system send SIGTERM (and terminals send SIGINT/SIGHUP) for an orderly end.
        signalSources = [SIGTERM, SIGINT, SIGHUP].map { sig in
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                stop(session)
                exit(EXIT_SUCCESS)
            }
            source.resume()
            return source
        }
        // Quit through AppKit, as at logout, which sends no SIGTERM first.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in stop(session) }
    }

    private static func stop(_ session: SessionMarker) {
        session.end()
        Log.info("stopped")
        Log.flush()
    }

    // Moving other apps' windows needs Accessibility permission. The first launch asks for it,
    // and rifo starts as soon as it is granted, without a restart.
    private static func startWhenTrusted(_ controller: TabController, _ hotKeys: HotKeyCenter) {
        let prompt = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        if AXIsProcessTrustedWithOptions(prompt as CFDictionary) {
            start(controller, hotKeys)
            return
        }
        Log.error("waiting for Accessibility permission: System Settings › Privacy & Security")
        Timer.scheduledTimer(withTimeInterval: permissionPollInterval, repeats: true) { timer in
            guard AXIsProcessTrusted() else { return }
            timer.invalidate()
            start(controller, hotKeys)
        }
    }

    private static func start(_ controller: TabController, _ hotKeys: HotKeyCenter) {
        hotKeys.register()
        controller.start()
        isReady = true
    }
}
