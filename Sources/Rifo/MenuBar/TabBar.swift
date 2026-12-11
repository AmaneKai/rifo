import AppKit

// AeroSpace calls run on `queue`; status items are only touched on the main thread.
final class TabBar: NSObject {
    let queue = DispatchQueue(label: "dev.rifo.tab-bar")
    var statusItems: [NSStatusItem] = []
    var shownTargets: [WindowID] = []
    var focusedItemIndex: Int?
    var order = TabOrder()
    var windows: [Window] = []
    var focused: WindowID?
    var lastFocused: WindowID?
    var raisedSplit: Set<WindowID> = []

    func start() {
        let center = DistributedNotificationCenter.default()
        for command in Command.allCases {
            center.addObserver(forName: command.notificationName, object: nil, queue: .main) {
                [weak self] _ in self?.handle(command)
            }
        }
        handle(.refresh)
    }

    func handle(_ command: Command) {
        queue.async {
            switch command {
            case .refresh: self.reload()
            case .splitSideBySide, .splitStacked: self.openSplitPicker(command)
            default: self.step(command)
            }
            self.render()
        }
    }

    func reload() {
        windows = AeroSpace.allWindows()
        focused = AeroSpace.focusedWindowID()
        order.sync(with: windows.map(\.id), insertingAfter: lastFocused)
        if let focused { lastFocused = focused }
        alignSplitWithScreen()
        raiseFocusedSplit()
    }

    func visibleWindows() -> [Window] {
        order.arrange(windows.filter(\.workspaceIsFocused))
    }

    func visibleTabs() -> [Tab] {
        Tab.group(visibleWindows())
    }
}
