import AppKit

// Follows the windows of every regular app through the Accessibility API and reports what
// changes. Main thread only: the observers deliver on the main run loop.
final class WindowWatcher {
    enum Event {
        case appeared(AXWindow, NSRunningApplication)
        case gone(WindowID)
        // Moved, resized, retitled, minimised, hidden, or focus moved: anything a refresh reads.
        case changed
    }

    // An app that has only just launched may not answer yet, so watching it is retried.
    private static let retryDelay: TimeInterval = 0.5
    private static let maxRetries = 10

    var onEvent: ((Event) -> Void)?
    private var apps: [pid_t: AppWatch] = [:]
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
            // Switching to an app that was given up on is another chance to watch it.
            observeApps(NSWorkspace.didActivateApplicationNotification) { [weak self] app in
                self?.watch(app, attempt: 0)
                self?.onEvent?(.changed)
            },
        ]
        for app in NSWorkspace.shared.runningApplications { watch(app, attempt: 0) }
    }

    // Also tries again to watch apps that did not answer in time when they launched.
    func rescan() {
        NSWorkspace.shared.runningApplications.forEach { watch($0, attempt: 0) }
        apps.values.forEach { $0.scan() }
        onEvent?(.changed)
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

    private func watch(_ app: NSRunningApplication, attempt: Int) {
        let pid = app.processIdentifier
        guard app.activationPolicy == .regular, pid != getpid(), apps[pid] == nil,
            !app.isTerminated
        else { return }
        let watch = AppWatch(app: app, watcher: self)
        guard watch.start() else {
            guard attempt < Self.maxRetries else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) { [weak self] in
                self?.watch(app, attempt: attempt + 1)
            }
            return
        }
        apps[pid] = watch
        watch.scan()
    }

    private func unwatch(_ pid: pid_t) {
        guard let watch = apps.removeValue(forKey: pid) else { return }
        for id in watch.windowIDs { onEvent?(.gone(id)) }
        watch.stop()
    }
}

// One app's observer and the windows it follows.
private final class AppWatch {
    private static let appNotifications = [
        kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
        kAXApplicationHiddenNotification, kAXApplicationShownNotification,
    ]
    private static let windowNotifications = [
        kAXUIElementDestroyedNotification, kAXWindowMovedNotification,
        kAXWindowResizedNotification, kAXTitleChangedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
    ]

    let app: NSRunningApplication
    private let element: AXUIElement
    private weak var watcher: WindowWatcher?
    private var observer: AXObserver?
    private var windows: [WindowID: AXWindow] = [:]

    var windowIDs: [WindowID] { Array(windows.keys) }

    init(app: NSRunningApplication, watcher: WindowWatcher) {
        self.app = app
        self.watcher = watcher
        element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, AX.messagingTimeout)
    }

    // False while the app does not answer yet.
    func start() -> Bool {
        var created: AXObserver?
        guard
            AXObserverCreate(app.processIdentifier, Self.callback, &created) == .success,
            let observer = created
        else { return false }
        let subscribed = Self.appNotifications.allSatisfy { name in
            AXObserverAddNotification(observer, element, name as CFString, refcon) == .success
        }
        guard subscribed else { return false }
        self.observer = observer
        CFRunLoopAddSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        return true
    }

    func stop() {
        guard let observer else { return }
        CFRunLoopRemoveSource(
            CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        self.observer = nil
    }

    func scan() {
        let elements: [AXUIElement] = AX.value(element, kAXWindowsAttribute) ?? []
        elements.forEach(add)
    }

    private var refcon: UnsafeMutableRawPointer {
        Unmanaged.passUnretained(self).toOpaque()
    }

    private func add(_ windowElement: AXUIElement) {
        guard let observer, let window = AXWindow(windowElement, pid: app.processIdentifier),
            windows[window.id] == nil, window.isStandard
        else { return }
        // A window that cannot report being closed would stay a tab forever.
        let destroyed = AXObserverAddNotification(
            observer, windowElement, kAXUIElementDestroyedNotification as CFString, refcon)
        guard destroyed == .success else { return }
        for name in Self.windowNotifications.dropFirst() {
            AXObserverAddNotification(observer, windowElement, name as CFString, refcon)
        }
        windows[window.id] = window
        watcher?.report(.appeared(window, app))
    }

    private func handle(_ subject: AXUIElement, _ notification: String) {
        switch notification {
        case kAXWindowCreatedNotification:
            add(subject)
            watcher?.report(.changed)
        case kAXUIElementDestroyedNotification:
            guard let id = windows.first(where: { CFEqual($0.value.element, subject) })?.key
            else { return }
            windows[id] = nil
            watcher?.report(.gone(id))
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
