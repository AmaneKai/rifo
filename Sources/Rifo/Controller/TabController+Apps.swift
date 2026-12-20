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
        let arguments = settings.terminal.map { ($0 as NSString).expandingTildeInPath }
        do {
            try Spawn.run(arguments) { status in
                guard status != 0 else { return }
                Log.error("terminal exited with status \(status)")
            }
        } catch {
            Log.error("cannot open a terminal: \(error.localizedDescription)")
        }
    }
}
