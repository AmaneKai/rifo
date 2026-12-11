// AeroSpace does not expose its tree order, so the order of the tabs is kept here.
struct TabOrder {
    private(set) var ids: [WindowID] = []

    // New windows go right after the anchor, the window that was focused before they opened.
    mutating func sync(with liveIDs: [WindowID], insertingAfter anchor: WindowID?) {
        let live = Set(liveIDs)
        ids.removeAll { !live.contains($0) }
        var previous = anchor
        for id in liveIDs where !ids.contains(id) {
            insert(id, after: previous)
            previous = id
        }
    }

    func arrange(_ windows: [Window]) -> [Window] {
        let byID = Dictionary(windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }
    }

    mutating func move(_ movingIDs: [WindowID], past targetIDs: [WindowID], forward: Bool) {
        ids.removeAll { movingIDs.contains($0) }
        let insertionIndex =
            forward
            ? ids.lastIndex(where: { targetIDs.contains($0) }).map { $0 + 1 }
            : ids.firstIndex(where: { targetIDs.contains($0) })
        guard let insertionIndex else {
            ids.append(contentsOf: movingIDs)
            return
        }
        ids.insert(contentsOf: movingIDs, at: insertionIndex)
    }

    mutating func swap(_ firstID: WindowID, _ secondID: WindowID) {
        guard let firstIndex = ids.firstIndex(of: firstID),
            let secondIndex = ids.firstIndex(of: secondID)
        else { return }
        ids.swapAt(firstIndex, secondIndex)
    }

    // Puts the given windows into the positions they already occupy, in the new order.
    mutating func reorder(_ sortedIDs: [WindowID]) {
        let slots = sortedIDs.compactMap { ids.firstIndex(of: $0) }.sorted()
        guard slots.count == sortedIDs.count else { return }
        for (slot, id) in zip(slots, sortedIDs) { ids[slot] = id }
    }

    private mutating func insert(_ id: WindowID, after anchor: WindowID?) {
        guard let anchor, let anchorIndex = ids.firstIndex(of: anchor) else {
            ids.append(id)
            return
        }
        ids.insert(id, at: anchorIndex + 1)
    }
}
