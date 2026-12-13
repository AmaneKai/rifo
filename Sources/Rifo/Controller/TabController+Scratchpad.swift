// i3's scratchpad: windows sent away with ⌥⇧- and called back over everything with ⌥-, such as
// a quick terminal or a music player. They float, and wait minimised: a window moved off
// screen instead would be stranded there if rifo stopped.
extension TabController {
    // ⌥⇧-: out of the tabs and out of sight.
    func moveToScratchpad() {
        guard let id = focused, let entry = windows[id] else { return }
        let wasTabbed = !model.isFloating(id)
        let display = displayOf(id)
        model.sendToScratchpad(id)
        placement.forget(id)
        if wasTabbed, let display {
            entry.window.setFrame(display.centered(scale: settings.floatScale))
        }
        entry.window.setMinimized(true)
    }

    // ⌥-: hides the scratchpad window showing when it has focus, focuses it when it has not,
    // and otherwise shows the next one in the middle of the focused screen.
    func toggleScratchpad() {
        if let shown = model.scratchpad.first(where: isPresent) {
            guard shown == focused else { return focusWindow(shown) }
            windows[shown]?.window.setMinimized(true)
            return
        }
        guard let next = model.takeNextScratchpadWindow(), let entry = windows[next] else {
            return
        }
        let display = displays.first { $0.id == focusedDisplay } ?? displays.first
        let frame = display?.centered(scale: settings.floatScale)
        // Placed before and after coming back: some apps restore their old frame as they do.
        if let frame { entry.window.setFrame(frame) }
        entry.window.setMinimized(false)
        if let frame { entry.window.setFrame(frame) }
        focusWindow(next)
    }
}
