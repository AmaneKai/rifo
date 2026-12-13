import CoreGraphics

extension TabController {
    // ⌥⇧, and ⌥⇧.: the focused tab, split and all, moves to the next screen, wrapping around.
    // A floating window moves too, centred on that screen's tab area.
    func moveFocusedToScreen(by offset: Int) {
        guard let id = focused, let current = displayOf(id) else { return }
        let ordered = Display.ordered(displays)
        guard ordered.count > 1, let index = ordered.firstIndex(of: current),
            let target = ordered.element(wrapping: index + offset)
        else { return }
        guard isTabbed(id) else { return moveFloating(id, to: target) }
        model.moveTab(of: id, to: target.id)
        focusedDisplay = target.id
    }

    private func moveFloating(_ id: WindowID, to target: Display) {
        guard let entry = windows[id] else { return }
        let size = entry.window.frame?.size ?? target.centered(scale: settings.floatScale).size
        let origin = CGPoint(
            x: target.tileArea.midX - size.width / 2, y: target.tileArea.midY - size.height / 2)
        entry.window.setFrame(CGRect(origin: origin, size: size))
    }
}
