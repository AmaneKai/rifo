import CoreGraphics

extension TabController {
    private static let minFloatingSize: CGFloat = 100

    func centeredFloatingFrame(on display: Display, size: CGSize? = nil) -> CGRect {
        guard let size else { return display.centered(scale: settings.floatScale) }
        return Self.centeredFrame(size: size, in: display.tileArea)
    }

    static func centeredFrame(size: CGSize, in area: CGRect) -> CGRect {
        let maxW = max(area.width, 0)
        let maxH = max(area.height, 0)
        let width = size.width.isFinite ? min(max(size.width, 0), maxW) : maxW
        let height = size.height.isFinite ? min(max(size.height, 0), maxH) : maxH
        let rawX = (area.midX - width / 2).rounded()
        let rawY = (area.midY - height / 2).rounded()
        let x = min(max(rawX, area.minX), area.maxX - width)
        let y = min(max(rawY, area.minY), area.maxY - height)
        return CGRect(origin: CGPoint(x: x, y: y), size: CGSize(width: width, height: height))
    }

    // ⌥⇧Space: out of the tabs to float freely, shrunk so it visibly floats, or back in right
    // after the tab it floated over.
    func toggleFloat() {
        guard let (id, entry) = movableFocus() else { return }
        guard !model.isFloating(id) else {
            return model.sink(id, after: focus.previous, on: displayOf(id)?.id)
        }
        let display = displayOf(id)
        model.float(id)
        placement.forget(id)
        guard let display else { return }
        entry.window.setFrame(centeredFloatingFrame(on: display))
    }

    // ⌥M: the window takes its screen's whole tab area, over everything there, until pressed
    // again. A floating window then goes back to where it was.
    func toggleFill() {
        guard let (id, entry) = movableFocus() else { return }
        placement.forget(id)
        guard !model.isFilled(id) else {
            guard let frame = model.unfill(id) ?? fallbackUnfillFrame(for: id) else { return }
            return entry.window.setFrame(frame)
        }
        let returnFrame = entry.window.frame ?? onScreen.first(where: { $0.id == id })?.frame
        model.fill(id, returningTo: returnFrame)
        entry.window.raise()
    }

    // Resize mode: a split's divider moves, or a floating window's edge. Tabs on their own
    // always fill the screen, so there is nothing to resize.
    // False when there was nothing to resize.
    func resizeFocused(_ command: Command) -> Bool {
        guard let (id, entry) = movableFocus(), !model.isFilled(id),
            let direction = command.resizeChange
        else { return false }
        let step = CGFloat(settings.resizeStep)
        let change = (width: direction.width * step, height: direction.height * step)
        guard !model.isFloating(id) else { return resizeFloating(entry.window, by: change) }
        // A half on its own fills the screen, with no divider to see moving.
        guard let split = model.split(containing: id), let display = displayOf(id),
            isWhole(split, on: display.id)
        else { return false }
        // Along the divider there is nothing to move.
        let points = split.isStacked ? change.height : change.width
        guard points != 0 else { return false }
        model.resizeSplit(containing: id, by: points, in: display.tileArea)
        return true
    }

    private func fallbackUnfillFrame(for id: WindowID) -> CGRect? {
        guard model.isFloating(id), let display = displayOf(id) else { return nil }
        return centeredFloatingFrame(on: display)
    }

    // Never below a reachable size on either side, so a window cannot be shrunk out of reach.
    private func resizeFloating(
        _ window: AXWindow, by change: (width: CGFloat, height: CGFloat)
    ) -> Bool {
        guard let frame = window.frame else { return false }
        let size = CGSize(
            width: max(frame.width + change.width, Self.minFloatingSize),
            height: max(frame.height + change.height, Self.minFloatingSize))
        window.setFrame(CGRect(origin: frame.origin, size: size))
        return true
    }
}
