import AppKit

// Keys that act on apps rather than on tabs.
extension TabController {
    // ⌥Q: the focused window, a dialog included, closes as its close button would.
    func closeFocused() {
        if let id = focused, let entry = windows[id] { return entry.window.close() }
        guard let element = AX.focusedWindow(), let pid = processID(of: element),
            let window = AXWindow(element, pid: pid)
        else { return }
        window.close()
    }

    // ⌥Enter.
    func openTerminal() {
        let process = Process()
        // Through env, so the config file may name a program without its full path.
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = settings.terminal.map { ($0 as NSString).expandingTildeInPath }
        do {
            try process.run()
        } catch {
            Log.error("cannot open a terminal: \(error.localizedDescription)")
        }
    }

    private func processID(of element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }
}
