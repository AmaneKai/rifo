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
        guard axWindowNumber(element, &number) == .success, number != 0 else { return nil }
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

    static func set(_ element: AXUIElement, _ attribute: String, point: CGPoint) {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return }
        AXUIElementSetAttributeValue(element, attribute as CFString, value)
    }

    static func set(_ element: AXUIElement, _ attribute: String, size: CGSize) {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(element, attribute as CFString, value)
    }

    static func close(_ element: AXUIElement) {
        guard let button = Self.element(element, kAXCloseButtonAttribute) else { return }
        AXUIElementPerformAction(button, kAXPressAction as CFString)
    }

    private static func raw(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
        else { return nil }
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
    var isFullScreen: Bool { AX.value(element, AX.fullScreenAttribute) ?? false }

    var isMinimized: Bool { AX.value(element, kAXMinimizedAttribute) ?? false }

    // Fixed-size windows, such as Calculator's, cannot fill a tab and float instead.
    var isResizable: Bool {
        var settable: DarwinBoolean = false
        let status = AXUIElementIsAttributeSettable(
            element, kAXSizeAttribute as CFString, &settable)
        return status == .success && settable.boolValue
    }

    var frame: CGRect? {
        guard let origin = AX.point(element, kAXPositionAttribute),
            let size = AX.size(element, kAXSizeAttribute)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    // Size first, so a window moving to a smaller screen fits before it moves, then again
    // after the move, because macOS limits a window's size to the screen it is on.
    func setFrame(_ frame: CGRect) {
        AX.set(element, kAXSizeAttribute, size: frame.size)
        AX.set(element, kAXPositionAttribute, point: frame.origin)
        AX.set(element, kAXSizeAttribute, size: frame.size)
    }

    func raise() {
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
    }

    func focus() {
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        raise()
        NSRunningApplication(processIdentifier: pid)?.activate()
    }

    // To the Dock and back: how scratchpad windows hide, since a hidden window that rifo
    // moved off screen would be stranded there if rifo stopped.
    func setMinimized(_ minimized: Bool) {
        let value: CFBoolean = minimized ? kCFBooleanTrue : kCFBooleanFalse
        AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, value)
    }

    func close() {
        AX.close(element)
    }
}
