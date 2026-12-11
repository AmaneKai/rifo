import CoreGraphics

struct SplitChoice {
    let anchorID: WindowID
    let partnerID: WindowID
    let layout: WindowLayout
}

extension TabController {
    // Split halves follow their on-screen position so h/l match what is visible. Positions are
    // only trusted while the split is focused: AeroSpace parks hidden windows in a corner.
    func alignSplitWithScreen() {
        let members = visibleWindows().filter(\.layout.isTiles)
        guard members.count > 1, let first = members.first,
            members.contains(where: { $0.id == focused })
        else { return }
        let origins = Screen.windowOrigins()
        guard members.allSatisfy({ origins[$0.id] != nil }) else { return }
        let stacked = first.layout.isStacked
        let position: (WindowID) -> CGFloat = { id in
            let origin = origins[id] ?? .zero
            return stacked ? origin.y : origin.x
        }
        let sorted = members.enumerated().sorted { lhs, rhs in
            let lhsPosition = position(lhs.element.id)
            let rhsPosition = position(rhs.element.id)
            guard lhsPosition != rhsPosition else { return lhs.offset < rhs.offset }
            return lhsPosition < rhsPosition
        }
        order.reorder(sorted.map(\.element.id))
    }

    // One key per orientation does everything: outside a split it opens the picker; on a
    // split of the other orientation it turns it; pressed again on its own split it undoes it.
    func toggleSplit(_ command: Command) {
        guard let layout = command.splitLayout else { return }
        reload()
        guard let focusedID = focused,
            let split = visibleTabs().first(where: { $0.isSplit && $0.contains(focusedID) })
        else {
            openSplitPicker(layout)
            return
        }
        if split.isStacked == layout.isStacked {
            AeroSpace.flattenFocusedWorkspace()
            AeroSpace.setLayout(.hAccordion, of: focusedID)
        } else {
            AeroSpace.setLayout(layout, of: focusedID)
        }
        reload()
    }

    // AeroSpace's join-with only pairs tree neighbours and its tree order is hidden, so both
    // windows are first swapped to the front of a flattened tree to make them neighbours.
    func split(_ choice: SplitChoice) {
        reload()
        let liveIDs = Set(visibleWindows().map(\.id))
        guard liveIDs.contains(choice.anchorID), liveIDs.contains(choice.partnerID) else { return }
        AeroSpace.flattenFocusedWorkspace()
        AeroSpace.setLayout(.hAccordion, of: choice.anchorID)
        moveToTreeFront(choice.partnerID, maxSteps: liveIDs.count)
        moveToTreeFront(choice.anchorID, maxSteps: liveIDs.count)
        AeroSpace.join(choice.anchorID, with: .right)
        AeroSpace.setLayout(choice.layout, of: choice.anchorID)
        AeroSpace.focus(choice.anchorID)
        reload()
    }

    // The accordion stacks every window in one frame and relies on z-order, so focusing one
    // half of a split leaves the other half behind whatever was on top before. Focusing the
    // other halves first brings the whole split forward; raisedSplit stops the focus changes
    // this causes from triggering it again.
    func raiseFocusedSplit() {
        guard let focusedID = focused,
            let split = visibleTabs().first(where: { $0.isSplit && $0.contains(focusedID) })
        else {
            raisedSplit = []
            return
        }
        guard Set(split.ids) != raisedSplit else { return }
        raisedSplit = Set(split.ids)
        for id in split.ids where id != focusedID { AeroSpace.focus(id) }
        AeroSpace.focus(focusedID)
    }

    private func moveToTreeFront(_ id: WindowID, maxSteps: Int) {
        var steps = 0
        while steps < maxSteps, AeroSpace.swapTowardFront(id) {
            steps += 1
        }
    }
}
