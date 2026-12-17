import CoreGraphics
import Foundation

extension TabController {
    // A floating window has no tab of its own, so the keys then start from the tab showing.
    func step(_ command: Command) {
        let tabs = visibleTabs()
        guard let anchorID = currentTabWindow(in: tabs),
            let current = tabs.firstIndex(where: { $0.contains(anchorID) })
        else {
            if !command.movesWindow, command.offset != 0, tabs.isEmpty {
                _ = crossScreen(by: command.offset)
            }
            return
        }
        if command.movesWindow {
            move(anchorID, in: tabs, from: current, by: command.offset)
        } else {
            focusNeighbour(of: anchorID, in: tabs, from: current, by: command.offset)
        }
    }

    // Inside a split, first to its other half; at either end, on to the next screen with tabs,
    // and only around when there is none.
    func focusNeighbour(of focusedID: WindowID, in tabs: [Tab], from current: Int, by offset: Int) {
        guard tabs.indices.contains(current) else { return }
        if let sibling = tabs[current].sibling(of: focusedID, offset: offset) {
            return focusWindow(sibling)
        }
        if !tabs.indices.contains(current + offset), crossScreen(by: offset) { return }
        guard tabs.count > 1, let target = tabs.element(wrapping: current + offset),
            let entryID = target.entryID(movingBy: offset)
        else { return }
        focusWindow(entryID)
    }

    // Like i3, focus leaves the screen at the edge of its tabs. Screens without tabs are
    // passed over; false when there is no screen with tabs that way.
    func crossScreen(by offset: Int) -> Bool {
        let ordered = Display.ordered(displays)
        guard offset != 0, let start = ordered.firstIndex(where: { $0.id == focusedDisplay })
        else { return false }
        for index in stride(from: start + offset, to: offset > 0 ? ordered.count : -1, by: offset) {
            let tabs = Tab.group(tabWindows(on: ordered[index].id), splits: model.splits)
            let entryTab = offset > 0 ? tabs.first : tabs.last
            guard let entryID = entryTab?.entryID(movingBy: offset) else { continue }
            focusWindow(entryID)
            return true
        }
        return false
    }

    // ⌥, and ⌥.: the tab showing on the next screen that has tabs, wrapping around.
    func focusScreen(by offset: Int) {
        let ordered = Display.ordered(displays)
        for displayID in Self.screenCandidateOrder(
            in: ordered, focusedDisplay: focusedDisplay, offset: offset)
        {
            guard let shown = shownWindow(on: displayID) else { continue }
            return focusWindow(shown)
        }
    }

    // ⌥1 … ⌥9.
    func focusTab(at index: Int) {
        let tabs = visibleTabs()
        guard tabs.indices.contains(index),
            let entryID = Self.targetMember(
                of: tabs[index], focused: focused, frontToBack: onScreen.map(\.id))
        else { return }
        focusWindow(entryID)
    }

    static func screenCandidateOrder(
        in ordered: [Display], focusedDisplay: CGDirectDisplayID?, offset: Int
    ) -> [CGDirectDisplayID] {
        guard ordered.count > 1, offset != 0 else { return [] }
        let current = ordered.firstIndex { $0.id == focusedDisplay }
        let start = current ?? 0
        let steps = current == nil ? 0..<ordered.count : 1..<ordered.count
        return steps.compactMap { ordered.element(wrapping: start + offset * $0)?.id }
    }

    static func targetMember(
        of tab: Tab, focused: WindowID?, frontToBack: [WindowID]
    ) -> WindowID? {
        if let focused, tab.contains(focused) { return focused }
        let frontmost = frontToBack.first { tab.contains($0) }
        return tab.shownMember(selectedID: frontmost)?.id
    }

    // Back to the previous window, wherever it is; pressing it again returns, like cmd+tab
    // does for apps.
    func focusRecent() {
        guard let previous = focus.previous, let entry = windows[previous],
            !entry.window.isMinimized
        else { return }
        focusWindow(previous)
    }

    // Moving never wraps: carrying a tab from the last slot to the first would jump the bar.
    // Inside a split, the halves swap.
    func move(_ focusedID: WindowID, in tabs: [Tab], from current: Int, by offset: Int) {
        guard tabs.indices.contains(current) else { return }
        let tab = tabs[current]
        if tab.sibling(of: focusedID, offset: offset) != nil {
            return model.swapSplitHalves(containing: focusedID)
        }
        let targetIndex = current + offset
        guard tabs.indices.contains(targetIndex) else { return }
        let moving = model.split(containing: focusedID)?.ids ?? tab.ids
        let target = tabs[targetIndex]
        let past = target.ids.first.flatMap { model.split(containing: $0)?.ids } ?? target.ids
        model.moveTab(moving, past: past, forward: offset > 0)
    }

    // The focused window when it is a tab here, otherwise the one showing in front.
    func currentTabWindow(in tabs: [Tab]) -> WindowID? {
        if let focused, tabs.contains(where: { $0.contains(focused) }) { return focused }
        return shownWindow(on: focusedDisplay)
    }

    func shownWindow(on display: CGDirectDisplayID?) -> WindowID? {
        let ids = Set(tabWindows(on: display).map(\.id))
        return onScreen.first { ids.contains($0.id) }?.id
    }
}
