import AppKit

// Not in the public SDK, but stable for over a decade and used by every macOS window manager:
// the only way to match an Accessibility window to its window-server number.
@_silgen_name("_AXUIElementGetWindow")
private func axWindowNumber(_ element: AXUIElement, _ number: UnsafeMutablePointer<CGWindowID>)
    -> AXError

enum AX {
    // A hung app must not freeze rifo, which talks to every app from the main thread.
    static let messagingTimeout: Float = 0.5
    // Not among the SDK's named attributes, though every app with a full-screen mode has it.
    static let fullScreenAttribute = "AXFullScreen"

    // How long an app that did not answer is left alone, so that one hung app costs one
    // timeout and not one for every question about each of its windows. Shorter than
    // Placement.settleTime, so a move asked again is really sent.
    private static let cooldown: TimeInterval = 0.4
    // Rifo waits for every answer on the main thread, so one slower than this can be felt.
    static let slowAnswerTime: TimeInterval = 0.05
    // Main thread only, like every call into Accessibility.
    nonisolated(unsafe) private static var silentUntil: [pid_t: Date] = [:]

    static func isSilent(_ element: AXUIElement) -> Bool {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, let until = silentUntil[pid]
        else { return false }
        if Date() < until { return true }
        silentUntil[pid] = nil
        return false
    }

    private static func note(_ status: AXError, from element: AXUIElement) {
        var pid: pid_t = 0
        guard status == .cannotComplete, AXUIElementGetPid(element, &pid) == .success
        else { return }
        silentUntil[pid] = Date() + cooldown
    }

    // Everything asked of an app goes through here, which `./dev check` enforces: an app that
    // just failed to answer is not asked again yet, and a slow one is named in the log.
    private static func ask(
        _ element: AXUIElement, _ question: String, _ call: () -> AXError
    ) -> AXError {
        guard !isSilent(element) else { return .cannotComplete }
        let status = timed(element, question, call)
        note(status, from: element)
        return status
    }

    private static func timed(
        _ element: AXUIElement, _ question: String, _ call: () -> AXError
    ) -> AXError {
        let start = ProcessInfo.processInfo.systemUptime
        let status = call()
        let duration = ProcessInfo.processInfo.systemUptime - start
        if let report = slowReport(question, took: duration, status) {
            Log.warning("\(appName(of: element)) \(report)")
        }
        return status
    }

    // Nil for an answer quick enough not to matter.
    static func slowReport(
        _ question: String, took duration: TimeInterval, _ status: AXError
    ) -> String? {
        guard duration >= slowAnswerTime else { return nil }
        let milliseconds = Int((duration * 1000).rounded())
        let outcome = status == .cannotComplete ? "did not answer" : "was slow to answer"
        return "\(outcome): \(question), \(milliseconds) ms"
    }

    private static func appName(of element: AXUIElement) -> String {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return "unknown app" }
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "pid \(pid)"
    }

    static func configure() {
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
    }

    static func value<T>(_ element: AXUIElement, _ attribute: String) -> T? {
        raw(element, attribute) as? T
    }

    static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let raw = raw(element, attribute), CFGetTypeID(raw) == AXUIElementGetTypeID()
        else { return nil }
        return unsafeBitCast(raw, to: AXUIElement.self)
    }

    static func windowID(_ element: AXUIElement) -> WindowID? {
        var number: CGWindowID = 0
        // Timed only: a window that has closed fails here too, which is not its app being silent.
        let status = timed(element, "window number") { axWindowNumber(element, &number) }
        guard status == .success, number != 0 else { return nil }
        return String(number)
    }

    // The focused window of the frontmost app: what the keys act on.
    static func focusedWindow() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
        return element(appElement, kAXFocusedWindowAttribute)
    }

    static func point(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        guard let value = axValue(element, attribute) else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value, .cgPoint, &point) ? point : nil
    }

    static func size(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        guard let value = axValue(element, attribute) else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value, .cgSize, &size) ? size : nil
    }

    @discardableResult
    static func set(_ element: AXUIElement, _ attribute: String, point: CGPoint) -> Bool {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return set(element, attribute, to: value)
    }

    @discardableResult
    static func set(_ element: AXUIElement, _ attribute: String, size: CGSize) -> Bool {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return false }
        return set(element, attribute, to: value)
    }

    // False only when the app did not answer, so a caller can give up on what would follow.
    @discardableResult
    static func set(_ element: AXUIElement, _ attribute: String, to value: CFTypeRef) -> Bool {
        let status = ask(element, "set \(attribute)") {
            AXUIElementSetAttributeValue(element, attribute as CFString, value)
        }
        return status != .cannotComplete
    }

    // Nil when the app did not answer.
    static func isSettable(_ element: AXUIElement, _ attribute: String) -> Bool? {
        var settable: DarwinBoolean = false
        let status = ask(element, "can set \(attribute)") {
            AXUIElementIsAttributeSettable(element, attribute as CFString, &settable)
        }
        guard status != .cannotComplete else { return nil }
        return status == .success && settable.boolValue
    }

    static func close(_ element: AXUIElement) {
        guard let button = Self.element(element, kAXCloseButtonAttribute) else { return }
        perform(button, kAXPressAction)
    }

    static func perform(_ element: AXUIElement, _ action: String) {
        _ = ask(element, action) { AXUIElementPerformAction(element, action as CFString) }
    }

    // `.cannotComplete` when the app did not answer, and only then is it worth another try.
    static func subscribe(
        _ observer: AXObserver, to notification: String, of element: AXUIElement,
        context: UnsafeMutableRawPointer
    ) -> AXError {
        ask(element, "subscribe to \(notification)") {
            AXObserverAddNotification(observer, element, notification as CFString, context)
        }
    }

    private static func raw(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let status = ask(element, attribute) {
            AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        }
        guard status == .success else { return nil }
        return value
    }

    private static func axValue(_ element: AXUIElement, _ attribute: String) -> AXValue? {
        guard let raw = raw(element, attribute), CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        return unsafeBitCast(raw, to: AXValue.self)
    }
}

// One window of another app. Frames are global, with the origin at the top left of the
// primary screen and y growing downward, as in CoreGraphics.
struct AXWindow {
    let element: AXUIElement
    let id: WindowID
    let pid: pid_t

    init(element: AXUIElement, id: WindowID, pid: pid_t) {
        AXUIElementSetMessagingTimeout(element, AX.messagingTimeout)
        self.element = element
        self.id = id
        self.pid = pid
    }

    init?(_ element: AXUIElement, pid: pid_t) {
        AXUIElementSetMessagingTimeout(element, AX.messagingTimeout)
        guard let id = AX.windowID(element) else { return nil }
        self.init(element: element, id: id, pid: pid)
    }

    var axTitle: String? { AX.value(element, kAXTitleAttribute) }

    var title: String { axTitle ?? "" }

    // Dialogs, sheets and palettes are left alone: only standard windows become tabs.
    var isStandard: Bool {
        AX.value(element, kAXSubroleAttribute) == kAXStandardWindowSubrole as String
    }

    // Native full screen: the window has a space of its own and must not be laid out.
    // Nil when the app did not answer, so what was last known stands.
    var isFullScreen: Bool? {
        let value: Bool? = AX.value(element, AX.fullScreenAttribute)
        return value ?? (AX.isSilent(element) ? nil : false)
    }

    var isMinimized: Bool { AX.value(element, kAXMinimizedAttribute) ?? false }

    // Fixed-size windows, such as Calculator's, cannot fill a tab and float instead.
    // Nil when the app did not answer, which says nothing about the window.
    var isResizable: Bool? { AX.isSettable(element, kAXSizeAttribute) }

    var frame: CGRect? {
        guard let origin = AX.point(element, kAXPositionAttribute),
            let size = AX.size(element, kAXSizeAttribute)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    // Size first, so a window moving to a smaller screen fits before it moves, then again
    // after the move, because macOS limits a window's size to the screen it is on.
    func setFrame(_ frame: CGRect) {
        guard AX.set(element, kAXSizeAttribute, size: frame.size),
            AX.set(element, kAXPositionAttribute, point: frame.origin)
        else { return }
        AX.set(element, kAXSizeAttribute, size: frame.size)
    }

    func raise() {
        AX.perform(element, kAXRaiseAction)
    }

    func focus() {
        guard AX.set(element, kAXMainAttribute, to: kCFBooleanTrue) else { return }
        raise()
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    // To the Dock and back: how scratchpad windows hide, since a hidden window that rifo
    // moved off screen would be stranded there if rifo stopped.
    func setMinimized(_ minimized: Bool) {
        let value: CFBoolean = minimized ? kCFBooleanTrue : kCFBooleanFalse
        AX.set(element, kAXMinimizedAttribute, to: value)
    }

    func close() {
        AX.close(element)
    }
}
