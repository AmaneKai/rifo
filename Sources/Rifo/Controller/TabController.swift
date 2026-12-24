import AppKit

// Puts TabModel's decisions on screen: follows the windows (WindowRegistry), lays them out,
// keeps focus history and draws the bars. Every rule about tabs lives in the model; this
// class only reads the world and acts on it. Main thread only, like the Accessibility
// observers feeding it.
final class TabController: NSObject {
    let strip = TabStrip()
    let watcher = WindowWatcher()
    // Without a name for this login, a fresh one: nothing saved matches it.
    var store = ModelStore(path: Config.statePath, session: LoginSession.id ?? UUID().uuidString)
    var windows = WindowRegistry()
    var model = TabModel()
    var focus = FocusHistory()
    var placement = Placement()
    var restore = RestoreWait()
    var lastSaved: TabModel?
    // So a save that keeps failing is logged once, not on every refresh.
    var saveFailed = false
    var pendingMinimize: [WindowID: Date] = [:]
    var pendingUnminimize: [WindowID: Date] = [:]
    // Floating windows moved across screens keep their target display briefly until WindowServer
    // catches up.
    var pendingFloatingDisplay: [WindowID: (display: CGDirectDisplayID, until: Date)] = [:]
    var pickerPending = false
    // Read once in each refresh, as every read is a call into another app.
    var fullScreenIDs: Set<WindowID> = []
    // Windows that said their title changed; read in the next refresh that shows them.
    var staleTitles: Set<WindowID> = []
    // Windows whose app has not said whether they can be resized, and when to stop asking.
    var undecidedSizes: [WindowID: Date] = [:]
    // Asks the app; tests stand in for it.
    var isResizable: (AXWindow) -> Bool? = { $0.isResizable }
    var isMouseDown: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 }
    // What macOS says has focus; tests stand in for it.
    var focusedElement: () -> AXUIElement? = AX.focusedWindow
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
    // Due when a window rifo focused stops being trusted to have focus.
    private var focusCheck: DispatchWorkItem?
    private var refreshPending = false
    private var started = false
    private var observers: [NSObjectProtocol] = []

    var focused: WindowID? { focus.current }

    func start() {
        guard !started else { return }
        started = true
        restoreLogLevel()
        loadSettings()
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
        // An open split menu owns the keyboard until it closes.
        guard !pickerPending else { return }
        Log.debug("command \(command.rawValue)")
        if command.onlyMovesFocus { return switchFocus(command) }
        // A key is a fresh request: windows that refused their frame are asked again, in case
        // what stopped them, such as another window manager, has gone.
        placement = Placement()
        refresh()
        if command == .refresh { return }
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
        lookAtScreen()
        pendingMinimize = pendingMinimize.filter { id, until in
            isPresent(id) && now < until
        }
        pendingUnminimize = pendingUnminimize.filter { id, until in
            !isPresent(id) && now < until
        }
        prunePendingFloatingDisplays(at: now)
        let anchor = focus.last
        let previousFocus = focus.current
        let report = currentFocusReport()
        focus.reported(report, at: now, exists: windows.contains)
        if focus.current != previousFocus {
            Log.debug("focus \(focus.current ?? "none") (macOS reports \(report ?? "none"))")
        }
        refreshTitles()
        fullScreenIDs = Set(
            onScreen.filter { !fillsTileArea($0.frame) }.map(\.id).filter(isFullScreen))
        // Resize mode's plain letters are not held over a full-screen app, where no bar says so.
        if let focused, fullScreenIDs.contains(focused) { setResizeMode(false) }
        decideSizes(at: now)
        assignScreens()
        let gone = restore.giveUp(at: now, existing: WindowServer.allIDs)
        for id in gone where !windows.contains(id) { model.forget(id) }
        let splittable = model.windowIDs.filter { isTabbed($0) || isAwaited($0) }
        model.undoSplits(keeping: splittable)
        let awaitedOrder = model.order.ids.filter(isAwaited)
        model.syncOrder(with: tabbedIDs() + awaitedOrder, insertingAfter: anchor)
        followFocusedDisplay()
        if let focused { model.unfillSiblings(of: focused) }
        applyLayout()
        raiseFocusedSplit()
        render()
        saveModel()
    }

    func select(_ id: WindowID) {
        focusWindow(id)
        followFocusedDisplay()
        render()
        scheduleRefresh()
    }

    // Asks the window server, which answers at once, unlike an app that is busy.
    func lookAtScreen() {
        displays = Display.current(barHeight: StripStyle.height)
        onScreen = WindowServer.windows()
    }

    func followFocusedDisplay() {
        if let focused, let display = displayOf(focused) {
            focusedDisplay = display.id
        } else if !displays.contains(where: { $0.id == focusedDisplay }) {
            focusedDisplay = displays.first?.id
        }
    }

    // The focused window is read every time, for apps that do not say when a title changes.
    // One that did not answer stays stale and is asked again.
    private func refreshTitles() {
        let due = staleTitles.union(focused.map { [$0] } ?? [])
        for id in due where isTabbed(id) && isPresent(id) {
            if windows.refreshTitle(of: id) { staleTitles.remove(id) }
        }
    }

    // A full-screen window covers the bar's place too, so one that fills just the tabs' area
    // need not be asked.
    func fillsTileArea(_ frame: CGRect) -> Bool {
        displays.contains { Placement.matches(frame, $0.tileArea) }
    }

    // The focused window, unless it has a full-screen space to itself, where nothing that
    // moves or hides windows applies.
    func movableFocus() -> (id: WindowID, entry: WindowRegistry.Entry)? {
        guard let id = focused, let entry = windows[id], !isFullScreen(id) else { return nil }
        return (id, entry)
    }

    private func isFullScreen(_ id: WindowID) -> Bool {
        guard let entry = windows[id] else { return false }
        return entry.window.isFullScreen ?? fullScreenIDs.contains(id)
    }

    func focusWindow(_ id: WindowID) {
        windows[id]?.window.focus()
        trustFocus(on: id)
    }

    // Reports of another focus are ignored for a moment, such as a click right after a key, and
    // nothing repeats them. So rifo looks again itself, unless macOS confirmed the focus.
    func trustFocus(on id: WindowID) {
        focus.requested(id, trustedUntil: Date() + Config.focusSettleTime)
        focusCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self, self.focus.isUnconfirmed else { return }
            self.refresh()
        }
        focusCheck = check
        let delay = Config.focusSettleTime + Config.refreshDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: check)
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
        restore.awaits(id, isFound: windows.contains(id))
    }

    func perform(_ command: Command) {
        switch command {
        case .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9:
            if let index = command.tabIndex { focusTab(at: index) }
        case .resizeWider, .resizeNarrower, .resizeTaller, .resizeShorter:
            // Only a key that did something keeps the mode on, so typing cannot.
            if resizeFocused(command) { restartResizeTimeout() }
        case .splitSideBySide, .splitStacked:
            toggleSplit(command)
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
        case .refresh, .debugLog, .dump: break
        }
    }

    func handle(_ event: WindowWatcher.Event) {
        switch event {
        case .appeared(let window, let app):
            Log.debug("window \(window.id) appeared, \(app.bundleIdentifier ?? "unknown app")")
            adopt(window, of: app)
            DispatchQueue.main.asyncAfter(deadline: .now() + Config.newWindowDelay) {
                [weak self] in self?.refresh()
            }
        case .retitled(let id):
            staleTitles.insert(id)
        case .gone(let id):
            Log.debug("window \(id) gone")
            staleTitles.remove(id)
            windows.remove(id)
            model.forget(id)
            focus.forget(id)
            placement.forget(id)
            pendingMinimize[id] = nil
            pendingUnminimize[id] = nil
            pendingFloatingDisplay[id] = nil
            undecidedSizes[id] = nil
            // Now, not in the refresh: that first asks the app in front for its focus, and one
            // that is quitting may not answer.
            render()
        case .changed:
            break
        }
        scheduleRefresh()
    }

    private func adopt(_ window: AXWindow, of app: NSRunningApplication) {
        windows.add(window, of: app)
        // A remembered window keeps what it was, floating or not.
        guard !restore.remembers(window.id) else { return restore.found(window.id) }
        let bundleID = app.bundleIdentifier ?? ""
        if !bundleID.isEmpty, settings.floatingApps.contains(bundleID) {
            return model.adopt(window.id, floats: true)
        }
        adoptBySize(window, at: Date())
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
        strip.show(
            screens, mode: resizeMode ? Config.resizeModeLabel : nil,
            fullScreen: fullScreenNumbers())
    }

    // Screens showing a native full-screen window, which get no bar. The panel's collection
    // behaviour alone does not keep it off those spaces.
    private func fullScreenNumbers() -> Set<Int> {
        let covered = onScreen.filter { fullScreenIDs.contains($0.id) }
        return Set(covered.compactMap { Display.containing($0.frame, in: displays)?.number })
    }

    private func prunePendingFloatingDisplays(at now: Date) {
        pendingFloatingDisplay = pendingFloatingDisplay.filter { id, hint in
            guard now < hint.until, model.isFloating(id), windows.contains(id),
                displays.contains(where: { $0.id == hint.display })
            else { return false }
            guard let frame = onScreen.first(where: { $0.id == id })?.frame else {
                return true
            }
            return Display.containing(frame, in: displays)?.id != hint.display
        }
    }

    func currentFocusReport() -> WindowID? {
        focusedElement().flatMap(AX.windowID).flatMap {
            windows.contains($0) && pendingMinimize[$0] == nil ? $0 : nil
        }
    }

    // Oldest window first, so windows found together keep the order they opened in.
    private func tabbedIDs() -> [WindowID] {
        Self.sortedWindowIDs(windows.ids.filter(isTabbed))
    }

    static func sortedWindowIDs(_ ids: some Sequence<WindowID>) -> [WindowID] {
        ids.sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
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
        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.setResizeMode(false) })
    }
}
