import AppKit

// AeroSpace calls run on `queue`; the strip is only touched on the main thread.
final class TabController: NSObject {
    let queue = DispatchQueue(label: "dev.rifo.tab-controller")
    let strip = TabStrip()
    var order = TabOrder()
    var windows: [Window] = []
    var focused: WindowID?
    var lastFocused: WindowID?
    // The window focused before lastFocused, for alt+tab.
    var recentID: WindowID?
    var raisedSplit: Set<WindowID> = []
    private var refreshPending = false
    // The latest focus an event reported since the last refresh.
    private var reportedFocus: AeroSpaceEvents.FocusReport = .unchanged
    private var events: AeroSpaceEvents?

    func start() {
        let center = DistributedNotificationCenter.default()
        for command in Command.allCases {
            center.addObserver(forName: command.notificationName, object: nil, queue: .main) {
                [weak self] _ in self?.handle(command)
            }
        }
        strip.onSelect = { [weak self] id in self?.select(id) }
        events = AeroSpaceEvents { [weak self] report in self?.scheduleRefresh(report) }
        events?.start()
        handle(.refresh)
    }

    func handle(_ command: Command) {
        queue.async {
            switch command {
            case .refresh: self.reload()
            case .recent: self.focusRecent()
            case .splitSideBySide, .splitStacked: self.toggleSplit(command)
            default: self.step(command)
            }
            self.render()
        }
    }

    // One key press emits several AeroSpace events; they are folded into a single refresh.
    func scheduleRefresh(_ report: AeroSpaceEvents.FocusReport) {
        queue.async {
            if case .changed = report { self.reportedFocus = report }
            guard !self.refreshPending else { return }
            self.refreshPending = true
            self.queue.asyncAfter(deadline: .now() + Config.refreshDelay) {
                self.refreshPending = false
                let report = self.reportedFocus
                self.reportedFocus = .unchanged
                self.reload(focus: report)
                self.render()
            }
        }
    }

    // Without a report, as after rifo's own commands, focus is asked for.
    func reload(focus report: AeroSpaceEvents.FocusReport? = nil) {
        windows = AeroSpace.allWindows()
        focused = currentFocus(report)
        order.sync(with: windows.map(\.id), insertingAfter: lastFocused)
        noteFocus(focused)
        alignSplitWithScreen()
        raiseFocusedSplit()
    }

    // Each AeroSpace request costs about 10 ms, and events already report every focus change.
    private func currentFocus(_ report: AeroSpaceEvents.FocusReport?) -> WindowID? {
        switch report {
        case .changed(let id): return id
        case .unchanged where windows.contains(where: { $0.id == focused }): return focused
        default: return AeroSpace.focusedWindowID()
        }
    }

    // Called only with settled focus: the brief focus changes raiseFocusedSplit makes are
    // never read back, so they cannot pollute the history.
    func noteFocus(_ id: WindowID?) {
        guard let id, id != lastFocused else { return }
        recentID = lastFocused
        lastFocused = id
    }

    func render() {
        let visible = windows.filter(\.workspaceIsVisible)
        let onScreen = Screen.windows()
        let screens = ScreenTabs.build(
            order.arrange(visible), focusedID: focused, frontToBack: onScreen.map(\.id))
        DispatchQueue.main.async {
            self.strip.show(screens)
            self.strip.checkFit(of: visible, onScreen: onScreen)
        }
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
