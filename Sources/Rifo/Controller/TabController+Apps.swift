import AppKit

// Keys that act on apps rather than on tabs.
extension TabController {
    // ⌥Q: the focused window closes as its close button would. Rifo's own record comes first,
    // since macOS can report the old focus for a moment. A dialog is not in it, so macOS is
    // asked then.
    func closeFocused() {
        if let id = focused, let entry = windows[id] { return entry.window.close() }
        guard let element = focusedElement() else { return }
        // A window on its way to the scratchpad can still hold focus, and must not close.
        if let id = AX.windowID(element), pendingMinimize[id] != nil { return }
        AXUIElementSetMessagingTimeout(element, AX.messagingTimeout)
        AX.close(element)
    }

    // ⌥Enter.
    func openTerminal() {
        let process = Process()
        // Through env, so the config file may name a program without its full path.
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = settings.terminal.map { ($0 as NSString).expandingTildeInPath }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { finished in
            guard finished.terminationStatus != 0 else { return }
            Log.error("terminal exited with status \(finished.terminationStatus)")
        }
        do {
            try process.run()
        } catch {
            Log.error("cannot open a terminal: \(error.localizedDescription)")
        }
    }
}
