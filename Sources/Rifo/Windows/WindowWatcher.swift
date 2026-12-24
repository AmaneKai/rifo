import AppKit

// Follows the windows of every regular app through the Accessibility API and reports what
// changes. Main thread only: the observers deliver on the main run loop.
final class WindowWatcher {
    enum Event {
        case appeared(AXWindow, NSRunningApplication)
        case gone(WindowID)
        case retitled(WindowID)
        // Moved, resized, minimised, hidden, or focus moved: anything a refresh reads.
        case changed
    }

    // An app that has only just launched may not answer yet, so watching it is retried.
    private static let retryDelay: TimeInterval = 0.5
    private static let maxRetries = 10

    var onEvent: ((Event) -> Void)?
    private var apps: [pid_t: AppWatch] = [:]
    private var pendingRetries: [pid_t: DispatchWorkItem] = [:]
    private var observers: [NSObjectProtocol] = []

    // Once: a second start would follow every app twice.
    func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers = [
            observeApps(NSWorkspace.didLaunchApplicationNotification) { [weak self] app in
                self?.watch(app, attempt: 0)
            },
            observeApps(NSWorkspace.didTerminateApplicationNotification) { [weak self] app in
                self?.unwatch(app.processIdentifier)
            },
            // Windows on other spaces are invisible to the Accessibility API until their space
            // shows, so each space change looks for windows again.
            center.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in self?.rescan() },
            // Switching to an app that was given up on is another chance to watch it, or to pick
            // up windows that were not ready when first scanned.
            observeApps(NSWorkspace.didActivateApplicationNotification) { [weak self] app in
                self?.handleActivated(app)
            },
        ]
        for app in NSWorkspace.shared.runningApplications { watch(app, attempt: 0) }
    }

    // Also tries again to watch apps that did not answer in time when they launched.
    func rescan() {
        NSWorkspace.shared.runningApplications.forEach { watch($0, attempt: 0) }
        apps.values.forEach { $0.scan() }
        prune()
        onEvent?(.changed)
    }

    // Some apps close windows without saying so; those would be followed for ever.
    fileprivate func prune() {
        guard let existing = WindowServer.allIDs() else { return }
        for watch in apps.values { watch.drop(watch.windowIDs.filter { !existing.contains($0) }) }
    }

    fileprivate func report(_ event: Event) {
        onEvent?(event)
    }

    private func observeApps(
        _ name: Notification.Name, _ handler: @escaping (NSRunningApplication) -> Void
    ) -> NSObjectProtocol {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: name, object: nil, queue: .main
        ) { note in
            guard
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey]
                    as? NSRunningApplication
            else { return }
            handler(app)
        }
    }

    private func handleActivated(_ app: NSRunningApplication) {
        if let existing = apps[app.processIdentifier] {
            // Not now: the app is busy coming forward, and waiting for its answer would hold up
            // the next key.
            existing.scheduleDelayedScan(pruning: true)
        } else {
            watch(app, attempt: 0)
        }
        onEvent?(.changed)
    }

    private func watch(_ app: NSRunningApplication, attempt: Int) {
        let pid = app.processIdentifier
        guard app.activationPolicy == .regular, pid != getpid(), apps[pid] == nil,
            !app.isTerminated, pendingRetries[pid] == nil
        else { return }
        let watch = AppWatch(app: app, watcher: self)
        guard watch.start() else {
            guard attempt < Self.maxRetries else { return }
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingRetries.removeValue(forKey: pid)
                self.watch(app, attempt: attempt + 1)
            }
            pendingRetries[pid] = item
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay, execute: item)
            return
        }
        apps[pid] = watch
        watch.scan()
    }

    private func unwatch(_ pid: pid_t) {
        pendingRetries.removeValue(forKey: pid)?.cancel()
        guard let watch = apps.removeValue(forKey: pid) else { return }
        // Stopped first, so nothing more arrives from it while its windows are reported gone.
        let ids = watch.windowIDs
        watch.stop()
        for id in ids { onEvent?(.gone(id)) }
    }
}

// One app's observer and the windows it follows.
private final class AppWatch {
    // With each wait longer than the last, enough for an app that hangs for several seconds.
    private static let maxDelayedScans = 5
    private static let secondaryNotifications = [
        kAXFocusedWindowChangedNotification,
        kAXApplicationHiddenNotification,
        kAXApplicationShownNotification,
    ]
    // Asked of each window, besides being told when it closes.
    private static let changeNotifications = [
        kAXWindowMovedNotification, kAXWindowResizedNotification, kAXTitleChangedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]

    let app: NSRunningApplication
    private let element: AXUIElement
    private weak var watcher: WindowWatcher?
    private var observer: AXObserver?
    private var windows: [WindowID: AXWindow] = [:]
    // Windows whose app was too busy for every subscription; each scan tries again.
    private var partlyFollowed: Set<WindowID> = []
    private var pendingScan: DispatchWorkItem?
    // Asked for by any of the calls folded into the pending scan.
    private var needsPrune = false

    var windowIDs: [WindowID] { Array(windows.keys) }

    init(app: NSRunningApplication, watcher: WindowWatcher) {
        self.app = app
        self.watcher = watcher
        element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, AX.messagingTimeout)
    }

    deinit { stop() }

    // False while the app does not answer yet.
    func start() -> Bool {
        var created: AXObserver?
        guard
            AXObserverCreate(app.processIdentifier, Self.callback, &created) == .success,
            let observer = created
        else { return false }
        let primary = AX.subscribe(
            observer, to: kAXWindowCreatedNotification, of: element, context: refcon)
        guard primary == .success || primary == .notificationAlreadyRegistered else {
            return false
        }
        // An app too busy to answer is tried again as a whole, or it would stay half watched.
        guard Self.secondaryNotifications.allSatisfy({ subscribeSecondary($0, on: observer) })
        else { return false }
        self.observer = observer
        CFRunLoopAddSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        return true
    }

    func stop() {
        pendingScan?.cancel()
        pendingScan = nil
        guard let observer else { return }
        CFRunLoopRemoveSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        CFRunLoopSourceInvalidate(AXObserverGetRunLoopSource(observer))
        self.observer = nil
        windows = [:]
        partlyFollowed = []
    }

    // For windows that no longer exist, so there is nothing to unsubscribe from. Trying would
    // wait on the app, which may be busy quitting, and hold the bar up until it has.
    func drop(_ ids: [WindowID]) {
        for id in ids {
            guard windows.removeValue(forKey: id) != nil else { continue }
            partlyFollowed.remove(id)
            watcher?.report(.gone(id))
        }
    }

    func scan() {
        scanWindows()
        if AX.isSilent(element) { scheduleDelayedScan() }
    }

    private func scanWindows() {
        let elements: [AXUIElement] = AX.value(element, kAXWindowsAttribute) ?? []
        elements.forEach { _ = add($0) }
    }

    private var refcon: UnsafeMutableRawPointer {
        Unmanaged.passUnretained(self).toOpaque()
    }

    // False only when the app did not answer. Other failures are ones a retry would repeat.
    private func subscribeSecondary(_ name: String, on observer: AXObserver) -> Bool {
        let status = AX.subscribe(observer, to: name, of: element, context: refcon)
        if status == .success || status == .notificationUnsupported
            || status == .notificationAlreadyRegistered
        {
            return true
        }
        Log.debug("subscribing to \(name) failed for \(app.processIdentifier)")
        return status != .cannotComplete
    }

    @discardableResult
    private func add(_ windowElement: AXUIElement) -> Bool {
        guard let observer, let window = AXWindow(windowElement, pid: app.processIdentifier)
        else { return false }
        if let known = windows[window.id] {
            return !partlyFollowed.contains(known.id) || follow(known, on: observer)
        }
        guard window.isStandard else { return false }
        // A window that cannot report being closed would stay a tab forever.
        let destroyed = AX.subscribe(
            observer, to: kAXUIElementDestroyedNotification, of: windowElement, context: refcon)
        guard destroyed == .success || destroyed == .notificationAlreadyRegistered else {
            Log.debug(
                "subscribing to destroyed failed (\(destroyed.rawValue)) "
                    + "for \(app.processIdentifier)")
            return destroyed != .cannotComplete
        }
        let isFollowed = follow(window, on: observer)
        windows[window.id] = window
        watcher?.report(.appeared(window, app))
        return isFollowed
    }

    // Moves, titles and the like. False when the app did not answer: the window is still a tab,
    // but would miss those changes for good if a later scan did not ask again.
    private func follow(_ window: AXWindow, on observer: AXObserver) -> Bool {
        let isComplete = Self.changeNotifications.allSatisfy { name in
            AX.subscribe(observer, to: name, of: window.element, context: refcon)
                != .cannotComplete
        }
        if isComplete { partlyFollowed.remove(window.id) } else { partlyFollowed.insert(window.id) }
        return isComplete
    }

    // A scan that met silence is tried again, a few times and ever later: each try can hold
    // rifo up, so an app that hangs for long is asked less and less.
    // `pruning` also drops windows that closed without saying so.
    func scheduleDelayedScan(attempt: Int = 0, pruning: Bool = false) {
        needsPrune = needsPrune || pruning
        guard pendingScan == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.observer != nil else { return }
            self.pendingScan = nil
            self.scanWindows()
            if AX.isSilent(self.element), attempt < Self.maxDelayedScans {
                self.scheduleDelayedScan(attempt: attempt + 1)
            }
            if self.needsPrune {
                self.needsPrune = false
                self.watcher?.prune()
            }
            self.watcher?.report(.changed)
        }
        pendingScan = item
        let delay = Config.newWindowDelay * Double(attempt + 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func handle(_ subject: AXUIElement, _ notification: String) {
        switch notification {
        case kAXWindowCreatedNotification:
            if !add(subject) { scheduleDelayedScan() }
            watcher?.report(.changed)
        case kAXUIElementDestroyedNotification:
            let match = windows.first { CFEqual($0.value.element, subject) }?.key
            guard let id = match ?? AX.windowID(subject) else { return }
            drop([id])
        case kAXTitleChangedNotification:
            let match = windows.first { CFEqual($0.value.element, subject) }?.key
            watcher?.report(match.map { .retitled($0) } ?? .changed)
        default:
            watcher?.report(.changed)
        }
    }

    private static let callback: AXObserverCallback = { _, subject, notification, refcon in
        guard let refcon else { return }
        let watch = Unmanaged<AppWatch>.fromOpaque(refcon).takeUnretainedValue()
        watch.handle(subject, notification as String)
    }
}
