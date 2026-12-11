extension TabController {
    // Focus is read fresh because it may have changed outside rifo since the last refresh.
    func step(_ command: Command) {
        focused = AeroSpace.focusedWindowID()
        guard let focusedID = focused else { return }
        if !visibleWindows().contains(where: { $0.id == focusedID }) { reload() }
        let tabs = visibleTabs()
        guard let current = tabs.firstIndex(where: { $0.contains(focusedID) }) else { return }
        if command.movesWindow {
            move(focusedID, in: tabs, from: current, by: command.offset)
        } else {
            focusNeighbour(of: focusedID, in: tabs, from: current, by: command.offset)
        }
    }

    func focusNeighbour(of focusedID: WindowID, in tabs: [Tab], from current: Int, by offset: Int) {
        if let sibling = tabs[current].sibling(of: focusedID, offset: offset) {
            focusWindow(sibling)
            return
        }
        if !tabs.indices.contains(current + offset), crossMonitor(by: offset) { return }
        guard tabs.count > 1, let target = tabs.element(wrapping: current + offset),
            let entryID = target.entryID(movingBy: offset)
        else { return }
        focusWindow(entryID)
    }

    // Like i3, focus leaves the screen at the workspace's edge and only wraps on the last
    // screen. next/prev rather than left/right, so monitors stacked vertically are crossed too.
    func crossMonitor(by offset: Int) -> Bool {
        guard AeroSpace.focusMonitor(forward: offset > 0) else { return false }
        reload()
        let tabs = visibleTabs()
        let entryTab = offset > 0 ? tabs.first : tabs.last
        if let entryID = entryTab?.entryID(movingBy: offset) { focusWindow(entryID) }
        return true
    }

    func focusWindow(_ id: WindowID) {
        AeroSpace.focus(id)
        focused = id
        noteFocus(id)
    }

    // Back to the previous window, wherever it is: AeroSpace switches workspace or screen as
    // needed, and pressing it again returns, like cmd+tab does for apps.
    func focusRecent() {
        reload()
        guard let recentID, windows.contains(where: { $0.id == recentID }) else { return }
        focusWindow(recentID)
    }

    // Moving never wraps: carrying a tab from the last slot to the first would jump the bar.
    func move(_ focusedID: WindowID, in tabs: [Tab], from current: Int, by offset: Int) {
        let tab = tabs[current]
        if let sibling = tab.sibling(of: focusedID, offset: offset) {
            AeroSpace.moveFocused(Direction.along(stacked: tab.isStacked, forward: offset > 0))
            order.swap(focusedID, sibling)
            return
        }
        let targetIndex = current + offset
        guard tabs.indices.contains(targetIndex) else { return }
        order.move(tab.ids, past: tabs[targetIndex].ids, forward: offset > 0)
    }
}
