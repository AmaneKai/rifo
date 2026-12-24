import AppKit

// One tab bar per screen, rebuilt whenever screens are added, removed or rearranged.
// Main thread only.
final class TabStrip {
    private struct ScreenSignature: Equatable {
        let displayID: CGDirectDisplayID?
        let frame: CGRect
        let visibleFrame: CGRect

        init(_ screen: NSScreen) {
            displayID = screen.displayID
            frame = screen.frame
            visibleFrame = screen.visibleFrame
        }
    }

    var onSelect: ((WindowID) -> Void)?
    // Keyed by screen number, which counts NSScreen.screens from 1.
    private var panels: [Int: StripPanel] = [:]
    private var screenSignatures: [ScreenSignature] = []
    private(set) var latest: [ScreenTabs] = []
    private var latestMode: String?
    private var latestFullScreen: Set<Int> = []
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil,
            queue: .main
        ) { [weak self] _ in
            // Also posted when nothing about the screens changed, such as on waking; new bars
            // would then come forward over whatever covers them.
            guard let self, NSScreen.screens.map(ScreenSignature.init) != self.screenSignatures
            else { return }
            self.rebuild()
        }
        rebuild()
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        panels.values.forEach { $0.orderOut(nil) }
    }

    func show(_ screens: [ScreenTabs], mode: String?, fullScreen: Set<Int>) {
        let currentSignatures = NSScreen.screens.map(ScreenSignature.init)
        let screensChanged = currentSignatures != screenSignatures
        // Most refreshes change nothing on screen, and a redraw costs a few ms of main thread.
        guard
            screensChanged || screens != latest || mode != latestMode
                || fullScreen != latestFullScreen
        else { return }
        latest = screens
        latestMode = mode
        latestFullScreen = fullScreen
        if screensChanged { rebuild() } else { apply() }
    }

    // Drops the menu from the window's own tab; false when that tab is not shown anywhere.
    func present(_ menu: NSMenu, under id: WindowID) -> Bool {
        for panel in panels.values {
            panel.contentView?.layoutSubtreeIfNeeded()
            guard let point = panel.control.anchorPoint(for: id) else { continue }
            menu.popUp(positioning: nil, at: point, in: panel.control)
            return true
        }
        return false
    }

    private func rebuild() {
        panels.values.forEach { $0.orderOut(nil) }
        panels = [:]
        let screens = NSScreen.screens
        screenSignatures = screens.map(ScreenSignature.init)
        for (index, screen) in screens.enumerated() {
            let panel = StripPanel(screen: screen)
            panel.control.onSelect = { [weak self] id in self?.onSelect?(id) }
            panels[index + 1] = panel
        }
        apply()
        panels.values.forEach { $0.orderFrontRegardless() }
    }

    private func apply() {
        for (screenNumber, panel) in panels {
            if latestFullScreen.contains(screenNumber) {
                panel.show(nil, mode: nil)
            } else {
                panel.show(latest.first { $0.screenNumber == screenNumber }, mode: latestMode)
            }
        }
    }
}
