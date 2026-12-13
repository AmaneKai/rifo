import AppKit

// Puts TabModel's decisions on screen: follows the windows (WindowRegistry), lays them out,
// keeps focus history and draws the bars. Every rule about tabs lives in the model; this
// class only reads the world and acts on it. Main thread only, like the Accessibility
// observers feeding it.
final class TabController: NSObject {
    let strip = TabStrip()
    let watcher = WindowWatcher()
    let store = ModelStore(path: Config.statePath, session: LoginSession.id)
    var windows = WindowRegistry()
    var model = TabModel()
    var focus = FocusHistory()
    var placement = Placement()
    var restore = RestoreWait()
    var lastSaved: TabModel?
    var displays: [Display] = []
    // The window server's view, front to back: what is on the current space, and where.
    var onScreen: [OnScreenWindow] = []
    var focusedDisplay: CGDirectDisplayID?
    // The split last brought forward as a whole; see raiseFocusedSplit.
    var raisedSplit: Set<WindowID> = []
    var resizeMode = false {
        didSet {
            guard resizeMode != oldValue else { return }
            onResizeMode?(resizeMode)
        }
    }
    // The hotkeys hold resize mode's letters only while it is on; wired in RifoApp.
    var onResizeMode: ((Bool) -> Void)?
    let settingsFile = SettingsFile(path: Config.settingsPath)
    var settings = Settings()
    // The hotkeys follow the config file; wired in RifoApp.
    var onSettingsChange: ((Settings) -> Void)?
    var resizeTimeout: DispatchWorkItem?
    // A second look is due at windows just asked to move; see Placement.
    var recheckPending = false
    private var refreshPending = false
    private var observers: [NSObjectProtocol] = []

    var focused: WindowID? { focus.current }

    func start() {
        restoreLogLevel()
        loadSettings()
        observeCommands()
        observeScreens()
        strip.onSelect = { [weak self] id in self?.select(id) }
        watcher.onEvent = { [weak self] event in self?.handle(event) }
        restoreModel()
        watcher.start()
        // The wait for remembered windows ends even if nothing else happens by then.
        DispatchQueue.main.asyncAfter(deadline: .now() + Config.restoreGrace) { [weak self] in
            self?.refresh()
        }
        refresh()
    }

    func handle(_ command: Command) {
        // Before anything else, so that neither refreshes nor moves a window.
        if command == .debugLog { return toggleDebugLog() }
        if command == .dump { return dumpState() }
        Log.debug("command \(command.rawValue)")
        // A key is a fresh request: windows that refused their frame are asked again, in case
        // what stopped them, such as another window manager, has gone.
        placement = Placement()
        refresh()
        perform(command)
        refresh()
    }

    // One action makes apps send a burst of events; they are folded into a single refresh.
    func scheduleRefresh() {
        guard !refreshPending else { return }
        refreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Config.refreshDelay) { [weak self] in
            self?.refreshPending = false
            self?.refresh()
        }
    }

    // Reads the world, brings the model in line with it, then acts and draws.
    func refresh() {
        let now = Date()
        displays = Display.current(barHeight: StripStyle.height)
        onScreen = WindowServer.windows()
        let anchor = focus.last
        let report = currentFocusReport()
        focus.reported(report, at: now, exists: windows.contains)
        if focus.current != anchor {
            Log.debug("focus \(focus.current ?? "none") (macOS reports \(report ?? "none"))")
        }
        onScreen.filter { isTabbed($0.id) }.forEach { windows.refreshTitle(of: $0.id) }
        assignScreens()
        if restore.endIfDue(at: now) { model.keepOnly(Set(windows.ids)) }
        let splittable = model.windowIDs.filter { isTabbed($0) || isAwaited($0) }
        model.undoSplits(keeping: splittable)
        model.syncOrder(
            with: tabbedIDs() + model.order.ids.filter(isAwaited), insertingAfter: anchor)
        if let focused, let display = displayOf(focused) { focusedDisplay = display.id }
        applyLayout()
        raiseFocusedSplit()
        render()
        saveModel()
    }

    func select(_ id: WindowID) {
        focusWindow(id)
        refresh()
    }

    func focusWindow(_ id: WindowID) {
        windows[id]?.window.focus()
        focus.requested(id, trustedUntil: Date() + Config.focusSettleTime)
    }

    // The focused screen's tabs, which the keys act on.
    func visibleTabs() -> [Tab] {
        Tab.group(tabWindows(on: focusedDisplay), splits: model.splits)
    }

    func tabWindows(on display: CGDirectDisplayID?) -> [Window] {
        guard let display else { return [] }
        return model.order.ids.compactMap { id in
            guard model.screen(of: id) == display, isPresent(id) else { return nil }
            return windows.tabWindow(id, screenNumber: 0)
        }
    }

    // On the current space, not minimised and its app not hidden.
    func isPresent(_ id: WindowID) -> Bool {
        onScreen.contains { $0.id == id }
    }

    func isTabbed(_ id: WindowID) -> Bool {
        windows.contains(id) && !model.isFloating(id)
    }

    func isAwaited(_ id: WindowID) -> Bool {
        restore.awaits(id, at: Date(), isFound: windows.contains(id))
    }

    private func perform(_ command: Command) {
        if let index = command.tabIndex { return focusTab(at: index) }
        if command.resizeChange != nil {
            restartResizeTimeout()
            return resizeFocused(command)
        }
        if command.splitIsStacked != nil { return toggleSplit(command) }
        switch command {
        case .resize: setResizeMode(!resizeMode)
        case .resizeDone: setResizeMode(false)
        case .reloadConfig: loadSettings()
        case .scratchpad: toggleScratchpad()
        case .moveToScratchpad: moveToScratchpad()
        case .recent: focusRecent()
        case .next, .prev, .moveNext, .movePrev: step(command)
        case .newTerminal: openTerminal()
        case .close: closeFocused()
        case .toggleFloat: toggleFloat()
        case .toggleZoom: toggleFill()
        case .screenNext, .screenPrev: focusScreen(by: command.offset)
        case .moveToScreenNext, .moveToScreenPrev: moveFocusedToScreen(by: command.offset)
        default: break
        }
    }

    private func handle(_ event: WindowWatcher.Event) {
        switch event {
        case .appeared(let window, let app):
            Log.debug("window \(window.id) appeared, \(app.bundleIdentifier ?? "unknown app")")
            adopt(window, of: app)
            DispatchQueue.main.asyncAfter(deadline: .now() + Config.newWindowDelay) {
                [weak self] in self?.refresh()
            }
        case .gone(let id):
            Log.debug("window \(id) gone")
            windows.remove(id)
            model.forget(id)
            focus.forget(id)
            placement.forget(id)
        case .changed:
            break
        }
        scheduleRefresh()
    }

    private func adopt(_ window: AXWindow, of app: NSRunningApplication) {
        windows.add(window, of: app)
        // A remembered window keeps what it was, floating or not.
        guard !restore.remembers(window.id) else { return }
        let bundleID = app.bundleIdentifier ?? ""
        Log.debug("window \(window.id) resizable=\(window.isResizable)")
        model.adopt(
            window.id,
            floats: settings.floatingApps.contains(bundleID) || !window.isResizable)
    }

    func render() {
        let numbers = Dictionary(
            displays.map { ($0.id, $0.number) }, uniquingKeysWith: { first, _ in first })
        let tabWindows = model.order.ids.compactMap { id -> Window? in
            guard isPresent(id), let display = model.screen(of: id),
                let number = numbers[display]
            else { return nil }
            return windows.tabWindow(id, screenNumber: number)
        }
        let screens = ScreenTabs.build(
            tabWindows, splits: model.splits, focusedID: focused,
            focusedScreen: focusedDisplay.flatMap { numbers[$0] },
            frontToBack: onScreen.map(\.id))
        strip.show(screens, mode: resizeMode ? Config.resizeModeLabel : nil)
    }

    private func currentFocusReport() -> WindowID? {
        AX.focusedWindow().flatMap(AX.windowID).flatMap { windows.contains($0) ? $0 : nil }
    }

    // Oldest window first, so windows found together keep the order they opened in.
    private func tabbedIDs() -> [WindowID] {
        windows.ids.filter(isTabbed).sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }

    private func observeCommands() {
        let center = DistributedNotificationCenter.default()
        for command in Command.allCases {
            let observer = center.addObserver(
                forName: command.notificationName, object: nil, queue: .main
            ) { [weak self] _ in self?.handle(command) }
            observers.append(observer)
        }
    }

    // A display change asks every window for its new frame afresh.
    private func observeScreens() {
        let observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.placement = Placement()
            self?.scheduleRefresh()
        }
        observers.append(observer)
    }
}
