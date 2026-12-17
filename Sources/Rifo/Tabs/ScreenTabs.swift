// What one screen's tab bar shows: the tabs laid out on that screen.
struct ScreenTabs: Equatable {
    let screenNumber: Int
    let tabs: [Tab]
    let selectedID: WindowID?
    let isFocused: Bool
    let holdsFocus: Bool

    init(
        screenNumber: Int,
        tabs: [Tab],
        selectedID: WindowID?,
        isFocused: Bool,
        holdsFocus: Bool = false
    ) {
        self.screenNumber = screenNumber
        self.tabs = tabs
        self.selectedID = selectedID
        self.isFocused = isFocused
        self.holdsFocus = holdsFocus
    }

    // `windows` must already be in tab order; grouping keeps that order within each screen.
    static func build(
        _ windows: [Window], splits: [Split], focusedID: WindowID?, focusedScreen: Int?,
        frontToBack: [WindowID]
    ) -> [ScreenTabs] {
        let rank = Dictionary(
            frontToBack.enumerated().map { position, id in (id, position) },
            uniquingKeysWith: min)
        let byScreen = Dictionary(grouping: windows, by: \.screenNumber)
        // Sorted so two builds of the same state compare equal and the bar can skip redraws.
        return byScreen.sorted { $0.key < $1.key }.map { screenNumber, members in
            let frontmost = members.min { lhs, rhs in
                (rank[lhs.id] ?? Int.max) < (rank[rhs.id] ?? Int.max)
            }
            let holdsFocus = members.contains { $0.id == focusedID }
            return ScreenTabs(
                screenNumber: screenNumber,
                tabs: Tab.group(members, splits: splits),
                selectedID: holdsFocus ? focusedID : frontmost?.id,
                isFocused: screenNumber == focusedScreen,
                holdsFocus: holdsFocus)
        }
    }
}
