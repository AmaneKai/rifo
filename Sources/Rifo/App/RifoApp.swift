import AppKit

@main
enum RifoApp {
    // How often to look again while waiting for Accessibility permission.
    private static let permissionPollInterval: TimeInterval = 1

    static func main() {
        if let argument = CommandLine.arguments.dropFirst().first { Launch.send(argument) }
        // Another instance already runs the tabs; leaving quietly lets login hooks rerun.
        guard Launch.acquireLock() else { exit(EXIT_SUCCESS) }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = TabController()
        let hotKeys = HotKeyCenter(main: HotKey.defaults, resizeMode: HotKey.resizeMode) {
            controller.handle($0)
        }
        // Each needs the other, so both directions are wired here, once, before either starts.
        controller.onResizeMode = { hotKeys.setResizeMode($0) }
        startWhenTrusted(controller, hotKeys)
        withExtendedLifetime((controller, hotKeys)) { app.run() }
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
    }
}
