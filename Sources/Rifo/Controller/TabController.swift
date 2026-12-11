import AppKit

// AeroSpace calls run on `queue`; the strip is only touched on the main thread.
final class TabController: NSObject {
    let queue = DispatchQueue(label: "dev.rifo.tab-controller")
    let strip = TabStrip()
    var order = TabOrder()
    var windows: [Window] = []
    var focused: WindowID?
    var lastFocused: WindowID?
    var raisedSplit: Set<WindowID> = []
    private var refreshPending = false
    private var events: AeroSpaceEvents?

    func start() {
        let center = DistributedNotificationCenter.default()
        for command in Command.allCases {
            center.addObserver(forName: command.notificationName, object: nil, queue: .main) {
                [weak self] _ in self?.handle(command)
            }
        }
        strip.onSelect = { [weak self] id in self?.select(id) }
        events = AeroSpaceEvents { [weak self] in self?.scheduleRefresh() }
        events?.start()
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

    // One key press emits several AeroSpace events; they are folded into a single refresh.
    func scheduleRefresh() {
        queue.async {
            guard !self.refreshPending else { return }
            self.refreshPending = true
            self.queue.asyncAfter(deadline: .now() + Config.refreshDelay) {
                self.refreshPending = false
                self.reload()
                self.render()
            }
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

    func render() {
        let screens = ScreenTabs.build(
            order.arrange(windows.filter(\.workspaceIsVisible)), focusedID: focused,
            frontToBack: Screen.windowOrder())
        DispatchQueue.main.async { self.strip.show(screens) }
    }

    func select(_ id: WindowID) {
        queue.async {
            AeroSpace.focus(id)
            self.reload()
            self.render()
        }
    }

    // The focused workspace: what alt+h/l and the split picker act on.
    func visibleWindows() -> [Window] {
        order.arrange(windows.filter(\.workspaceIsFocused))
    }

    func visibleTabs() -> [Tab] {
        Tab.group(visibleWindows())
    }
}
