import AppKit

@main
enum RifoApp {
    static func main() {
        if let argument = CommandLine.arguments.dropFirst().first { Launch.send(argument) }
        // Another instance already owns the menu bar; leaving quietly lets login hooks rerun.
        guard Launch.acquireLock() else { exit(EXIT_SUCCESS) }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let tabBar = TabBar()
        tabBar.start()
        let hotKeys = HotKeyCenter(bindings: HotKey.defaults) { tabBar.handle($0) }
        hotKeys.register()
        withExtendedLifetime((tabBar, hotKeys)) { app.run() }
    }
}
