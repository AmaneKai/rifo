struct SplitChoice {
    let anchorID: WindowID
    let partnerID: WindowID
    let isStacked: Bool
}

extension TabController {
    // One key per orientation does everything: outside a split it opens the picker; on a
    // split of the other orientation it turns it; pressed again on its own split it undoes it.
    func toggleSplit(_ command: Command) {
        guard let isStacked = command.splitIsStacked, let focusedID = focused else { return }
        guard model.pressSplitKey(on: focusedID, isStacked: isStacked) == .notInSplit else {
            return
        }
        openSplitPicker(isStacked: isStacked)
    }

    func split(_ choice: SplitChoice) {
        let ids = [choice.anchorID, choice.partnerID]
        guard ids.allSatisfy({ isTabbed($0) && isPresent($0) }),
            model.split(choice.anchorID, with: choice.partnerID, isStacked: choice.isStacked)
        else { return }
        raisedSplit = []
        focusWindow(choice.anchorID)
        refresh()
    }
}
