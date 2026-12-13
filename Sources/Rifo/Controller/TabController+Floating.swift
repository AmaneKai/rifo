import CoreGraphics

extension TabController {
    // ⌥⇧Space: out of the tabs to float freely, shrunk so it visibly floats, or back in right
    // after the tab it floated over.
    func toggleFloat() {
        guard let id = focused, let entry = windows[id] else { return }
        guard !model.isFloating(id) else {
            return model.sink(id, after: focus.previous, on: displayOf(id)?.id)
        }
        let display = displayOf(id)
        model.float(id)
        placement.forget(id)
        guard let display else { return }
        entry.window.setFrame(display.centered(scale: settings.floatScale))
    }

    // ⌥M: the window takes its screen's whole tab area, over everything there, until pressed
    // again. A floating window then goes back to where it was.
    func toggleFill() {
        guard let id = focused, let entry = windows[id] else { return }
        placement.forget(id)
        guard !model.isFilled(id) else {
            guard let frame = model.unfill(id) else { return }
            return entry.window.setFrame(frame)
        }
        model.fill(id, returningTo: entry.window.frame)
        entry.window.raise()
    }

    // Resize mode: a split's divider moves, or a floating window's edge. Tabs on their own
    // always fill the screen, so there is nothing to resize.
    func resizeFocused(_ command: Command) {
        guard let id = focused, let direction = command.resizeChange, let entry = windows[id] else {
            return
        }
        let step = CGFloat(settings.resizeStep)
        let change = (width: direction.width * step, height: direction.height * step)
        guard !model.isFloating(id) else {
            return resizeFloating(entry.window, by: change)
        }
        guard let area = displayOf(id)?.tileArea else { return }
        let points = model.split(containing: id)?.isStacked == true ? change.height : change.width
        model.resizeSplit(containing: id, by: points, in: area)
    }

    // Never below one step on either side, so a window cannot be shrunk out of reach.
    private func resizeFloating(_ window: AXWindow, by change: (width: CGFloat, height: CGFloat)) {
        guard !model.isFilled(window.id), let frame = window.frame else { return }
        let size = CGSize(
            width: max(frame.width + change.width, settings.resizeStep),
            height: max(frame.height + change.height, settings.resizeStep))
        window.setFrame(CGRect(origin: frame.origin, size: size))
    }
}
