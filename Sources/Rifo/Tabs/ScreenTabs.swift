// What one screen's strip shows: the tabs of the workspace visible on that screen.
struct ScreenTabs: Equatable {
    let screenNumber: Int
    let tabs: [Tab]
    let selectedID: WindowID?
    let isFocused: Bool

    // `windows` must already be in tab order; grouping keeps that order within each screen.
    static func build(_ windows: [Window], focusedID: WindowID?, frontToBack: [WindowID])
        -> [ScreenTabs]
    {
        let rank = Dictionary(
            frontToBack.enumerated().map { position, id in (id, position) },
            uniquingKeysWith: min)
        let byScreen = Dictionary(grouping: windows, by: \.screenNumber)
        // Sorted so two builds of the same state compare equal and the strip can skip redraws.
        return byScreen.sorted { $0.key < $1.key }.map { screenNumber, members in
            let isFocused = members.contains(where: \.workspaceIsFocused)
            let frontmost = members.min { lhs, rhs in
                (rank[lhs.id] ?? Int.max) < (rank[rhs.id] ?? Int.max)
            }
            let holdsFocus = isFocused && members.contains { $0.id == focusedID }
            return ScreenTabs(
                screenNumber: screenNumber,
                tabs: Tab.group(members),
                selectedID: holdsFocus ? focusedID : frontmost?.id,
                isFocused: isFocused)
        }
    }
}
