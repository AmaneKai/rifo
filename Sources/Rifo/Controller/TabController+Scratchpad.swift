import CoreGraphics
import Foundation

// i3's scratchpad: windows sent away with ⌥⇧- and called back over everything with ⌥-, such as
// a quick terminal or a music player. They float, and wait minimised: a window moved off
// screen instead would be stranded there if rifo stopped.
extension TabController {
    private static let minimizeSettleTime: TimeInterval = 1.0

    // ⌥⇧-: out of the tabs and out of sight.
    func moveToScratchpad() {
        guard let (id, entry) = movableFocus() else { return }
        let wasTabbed = !model.isFloating(id)
        let display = displayOf(id)
        let wasFilled = model.isFilled(id)
        let frameBeforeFill = model.sendToScratchpad(id)
        placement.forget(id)
        pendingFloatingDisplay[id] = nil
        // A tab or a filled window has the whole area, which it should not come back with.
        let shrunk = display.map { centeredFloatingFrame(on: $0) }
        if wasTabbed || wasFilled, let frame = frameBeforeFill ?? shrunk {
            entry.window.setFrame(frame)
        }
        minimizeScratchpad(id, entry: entry)
    }

    // ⌥-: hides the scratchpad window showing when it has focus, focuses it when it has not,
    // and otherwise shows the next one in the middle of the focused screen.
    func toggleScratchpad() {
        if let shown = shownScratchpadWindow() {
            guard shown == focused else { return focusWindow(shown) }
            if let entry = windows[shown] { minimizeScratchpad(shown, entry: entry) }
            return
        }
        guard let (next, entry) = nextLiveScratchpadEntry() else { return }
        pendingMinimize[next] = nil
        let display = displays.first { $0.id == focusedDisplay } ?? displays.first
        let frame = display.map { scratchpadFrame(for: next, on: $0) }
        if let display {
            pendingFloatingDisplay[next] = (
                display: display.id, until: Date() + Config.displayHintTime
            )
            if model.isFilled(next) {
                model.moveReturnFrame(of: next, to: centeredFloatingFrame(on: display))
                placement.forget(next)
            }
        }
        // Placed before and after coming back: some apps restore their old frame as they do.
        if let frame { entry.window.setFrame(frame) }
        entry.window.setMinimized(false)
        if let frame { entry.window.setFrame(frame) }
        pendingUnminimize[next] = Date() + Self.minimizeSettleTime
        focusWindow(next)
    }

    private func scratchpadFrame(for id: WindowID, on display: Display) -> CGRect {
        model.isFilled(id)
            ? display.tileArea
            : centeredFloatingFrame(on: display, size: windows[id]?.window.frame?.size)
    }

    private func shownScratchpadWindow() -> WindowID? {
        model.scratchpad.first {
            (isPresent($0) || pendingUnminimize[$0] != nil) && pendingMinimize[$0] == nil
        }
    }

    private func minimizeScratchpad(_ id: WindowID, entry: WindowRegistry.Entry) {
        pendingMinimize[id] = Date() + Self.minimizeSettleTime
        pendingUnminimize[id] = nil
        let hadFocus = id == focused
        let back = focus.previous
        if hadFocus { focus.forget(id) }
        entry.window.setMinimized(true)
        // Focus goes back where it was, not to nothing.
        let previous = back.flatMap { isPresent($0) && $0 != id ? $0 : nil }
        if hadFocus, let next = previous ?? shownWindow(on: focusedDisplay) { focusWindow(next) }
    }

    private func nextLiveScratchpadEntry() -> (id: WindowID, entry: WindowRegistry.Entry)? {
        for _ in 0..<model.scratchpad.count {
            guard let next = model.takeNextScratchpadWindow() else { return nil }
            if let entry = windows[next] { return (next, entry) }
        }
        return nil
    }
}
