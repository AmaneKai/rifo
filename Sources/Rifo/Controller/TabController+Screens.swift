import CoreGraphics
import Foundation

extension TabController {
    // ⌥⇧, and ⌥⇧.: the focused tab, split and all, moves to the next screen, wrapping around.
    // A floating window moves too, centred on that screen's tab area.
    func moveFocusedToScreen(by offset: Int) {
        guard let id = movableFocus()?.id, let current = displayOf(id) else { return }
        let ordered = Display.ordered(displays)
        guard ordered.count > 1, let index = ordered.firstIndex(of: current),
            let target = ordered.element(wrapping: index + offset)
        else { return }
        guard isTabbed(id) else { return moveFloating(id, to: target) }
        model.moveTab(of: id, to: target.id)
        focusedDisplay = target.id
        raisedSplit = []
    }

    private func moveFloating(_ id: WindowID, to target: Display) {
        guard let entry = windows[id] else { return }
        if model.isFilled(id) {
            model.moveReturnFrame(of: id, to: centeredFloatingFrame(on: target))
            placement.forget(id)
            entry.window.setFrame(target.tileArea)
        } else {
            entry.window.setFrame(
                centeredFloatingFrame(on: target, size: entry.window.frame?.size))
        }
        pendingFloatingDisplay[id] = (display: target.id, until: Date() + Config.displayHintTime)
        focusedDisplay = target.id
    }
}
