// The order of the tabs, across all screens: each bar shows its own screen's share of it.
// Never holds an id twice.
struct TabOrder: Equatable {
    private(set) var ids: [WindowID]

    init(ids: [WindowID] = []) {
        var seen = Set<WindowID>()
        self.ids = ids.filter { seen.insert($0).inserted }
    }

    // Drops ids no longer live, and adds new ones right after the anchor, the window that was
    // focused before they opened, each new one after the one before it.
    mutating func sync(with liveIDs: [WindowID], insertingAfter anchor: WindowID?) {
        let live = Set(liveIDs)
        ids.removeAll { !live.contains($0) }
        var previous = anchor
        for id in liveIDs where !ids.contains(id) {
            insert(id, after: previous)
            previous = id
        }
    }

    // Moves a tab's ids past the target tab's, after it when `forward`, else before it. A
    // target no longer in the order puts them at the end.
    mutating func move(_ movingIDs: [WindowID], past targetIDs: [WindowID], forward: Bool) {
        var seen = Set<WindowID>()
        let uniqueMoving = movingIDs.filter { seen.insert($0).inserted }
        guard !uniqueMoving.isEmpty, seen.isDisjoint(with: targetIDs) else { return }
        let targets = Set(targetIDs)
        ids.removeAll { seen.contains($0) }
        let insertionIndex =
            forward
            ? ids.lastIndex(where: { targets.contains($0) }).map { $0 + 1 }
            : ids.firstIndex(where: { targets.contains($0) })
        guard let insertionIndex else {
            ids.append(contentsOf: uniqueMoving)
            return
        }
        ids.insert(contentsOf: uniqueMoving, at: insertionIndex)
    }

    mutating func insert(_ id: WindowID, after anchor: WindowID?) {
        ids.removeAll { $0 == id }
        guard let anchor, let anchorIndex = ids.firstIndex(of: anchor) else {
            ids.append(id)
            return
        }
        ids.insert(id, at: anchorIndex + 1)
    }

    mutating func swap(_ first: WindowID, _ second: WindowID) {
        guard let from = ids.firstIndex(of: first), let to = ids.firstIndex(of: second)
        else { return }
        ids.swapAt(from, to)
    }

    mutating func removeAll(where shouldRemove: (WindowID) -> Bool) {
        ids.removeAll(where: shouldRemove)
    }
}

// A saved order that lists a window twice is damaged, and refused.
extension TabOrder: Codable {
    private enum CodingKeys: String, CodingKey {
        case ids
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let ids = try container.decode([WindowID].self, forKey: .ids)
        guard Set(ids).count == ids.count else {
            throw DecodingError.dataCorruptedError(
                forKey: .ids, in: container, debugDescription: "a window twice")
        }
        self.ids = ids
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ids, forKey: .ids)
    }
}
