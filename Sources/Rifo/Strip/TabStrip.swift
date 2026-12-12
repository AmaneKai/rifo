import AppKit

// One tab bar per screen, rebuilt whenever screens are added, removed or rearranged.
// Main thread only.
final class TabStrip {
    var onSelect: ((WindowID) -> Void)?
    // Keyed by screen number, which counts NSScreen.screens from 1.
    private var panels: [Int: StripPanel] = [:]
    private var latest: [ScreenTabs] = []
    private var latestMode: String?
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil,
            queue: .main
        ) { [weak self] _ in self?.rebuild() }
        rebuild()
    }

    func show(_ screens: [ScreenTabs], mode: String?) {
        let screensChanged = panels.count != NSScreen.screens.count
        // Most refreshes change nothing on screen, and a redraw costs a few ms of main thread.
        guard screensChanged || screens != latest || mode != latestMode else { return }
        latest = screens
        latestMode = mode
        if screensChanged { rebuild() } else { apply() }
    }

    // Drops the menu from the window's own tab; false when that tab is not shown anywhere.
    func present(_ menu: NSMenu, under id: WindowID) -> Bool {
        for panel in panels.values {
            guard let point = panel.control.anchorPoint(for: id) else { continue }
            menu.popUp(positioning: nil, at: point, in: panel.control)
            return true
        }
        return false
    }

    private func rebuild() {
        panels.values.forEach { $0.orderOut(nil) }
        panels = [:]
        for (index, screen) in NSScreen.screens.enumerated() {
            let panel = StripPanel(screen: screen)
            panel.control.onSelect = { [weak self] id in self?.onSelect?(id) }
            panel.orderFrontRegardless()
            panels[index + 1] = panel
        }
        apply()
    }

    private func apply() {
        for (screenNumber, panel) in panels {
            panel.show(latest.first { $0.screenNumber == screenNumber }, mode: latestMode)
        }
    }
}
