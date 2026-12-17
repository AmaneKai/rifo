struct Tab: Equatable {
    private static let splitSeparator = " │ "

    let members: [Window]
    var isStacked = false

    var ids: [WindowID] { members.map(\.id) }
    var isSplit: Bool { members.count > 1 }

    var title: String { members.map(\.app).joined(separator: Self.splitSeparator) }

    // The member a tab shows: the selected one, or its first when another tab is selected.
    func shownMember(selectedID: WindowID?) -> Window? {
        members.first { $0.id == selectedID } ?? members.first
    }

    // Clicking a tab focuses it; clicking the focused split switches halves, while clicking
    // an unfocused split focuses whichever half it is already showing.
    func clickTarget(selectedID: WindowID?, isFocused: Bool = true) -> WindowID? {
        guard isFocused else { return shownMember(selectedID: selectedID)?.id ?? members.first?.id }
        guard let selectedID, contains(selectedID) else { return members.first?.id }
        return sibling(of: selectedID, offset: 1) ?? members.first?.id
    }

    func contains(_ id: WindowID) -> Bool {
        members.contains { $0.id == id }
    }

    func sibling(of id: WindowID, offset: Int) -> WindowID? {
        guard offset != 0, let index = members.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        let target = index + offset
        guard members.indices.contains(target) else { return nil }
        return members[target].id
    }

    // Entering a split from the left lands on its first half, from the right on its last.
    func entryID(movingBy offset: Int) -> WindowID? {
        offset >= 0 ? members.first?.id : members.last?.id
    }

    // Windows in their tab order become one tab each, except that a split's halves share
    // one, in the split's own order, at the place of whichever half comes first. A split
    // missing a half, such as a minimised one, shows the other half as a tab of its own.
    static func group(_ windows: [Window], splits: [Split]) -> [Tab] {
        let present = Dictionary(
            windows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var placed = Set<WindowID>()
        var tabs: [Tab] = []
        for window in windows where !placed.contains(window.id) {
            if let split = splits.first(where: { $0.contains(window.id) }) {
                let members = split.ids.compactMap { present[$0] }
                if members.count > 1 {
                    tabs.append(Tab(members: members, isStacked: split.isStacked))
                    placed.formUnion(members.map(\.id))
                    continue
                }
            }
            tabs.append(Tab(members: [window]))
            placed.insert(window.id)
        }
        return tabs
    }
}
