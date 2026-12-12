struct Tab: Equatable {
    private static let splitSeparator = " │ "

    let members: [Window]

    var ids: [WindowID] { members.map(\.id) }
    var isSplit: Bool { members.count > 1 }
    var isStacked: Bool { members.first?.layout.isStacked ?? false }

    var title: String { members.map(\.app).joined(separator: Self.splitSeparator) }

    // The member a tab shows: the selected one, or its first when another tab is selected.
    func shownMember(selectedID: WindowID?) -> Window? {
        members.first { $0.id == selectedID } ?? members.first
    }

    // Clicking a tab focuses it; clicking the split that is already showing switches halves.
    func clickTarget(selectedID: WindowID?) -> WindowID? {
        guard let selectedID, contains(selectedID) else { return members.first?.id }
        return sibling(of: selectedID, offset: 1) ?? members.first?.id
    }

    func contains(_ id: WindowID) -> Bool {
        members.contains { $0.id == id }
    }

    func sibling(of id: WindowID, offset: Int) -> WindowID? {
        guard let index = members.firstIndex(where: { $0.id == id }) else { return nil }
        let target = index + offset
        guard members.indices.contains(target) else { return nil }
        return members[target].id
    }

    // Entering a split from the left lands on its first half, from the right on its last.
    func entryID(movingBy offset: Int) -> WindowID? {
        offset >= 0 ? members.first?.id : members.last?.id
    }

    // All tiled windows form one tab: splits are made one per workspace, and AeroSpace does
    // not report which container a window belongs to.
    static func group(_ windows: [Window]) -> [Tab] {
        let splitMembers = windows.filter(\.layout.isTiles)
        var tabs: [Tab] = []
        for window in windows {
            guard window.layout.isTiles else {
                tabs.append(Tab(members: [window]))
                continue
            }
            if window.id == splitMembers.first?.id { tabs.append(Tab(members: splitMembers)) }
        }
        return tabs
    }
}
