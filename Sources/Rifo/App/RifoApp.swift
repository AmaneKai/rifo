import AppKit

@main
enum RifoApp {
    static func main() {
        if let argument = CommandLine.arguments.dropFirst().first { Launch.send(argument) }
        // Another instance already owns the menu bar; leaving quietly lets login hooks rerun.
        guard Launch.acquireLock() else { exit(EXIT_SUCCESS) }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let controller = TabController()
        controller.start()
        let hotKeys = HotKeyCenter(bindings: HotKey.defaults) { controller.handle($0) }
        hotKeys.register()
        withExtendedLifetime((controller, hotKeys)) { app.run() }
    }
}
