import AppKit

// One tab bar per screen, rebuilt whenever screens are added, removed or rearranged.
// Main thread only.
final class TabStrip {
    var onSelect: ((WindowID) -> Void)?
    // Keyed by AeroSpace's screen number, which counts NSScreen.screens from 1.
    private var panels: [Int: StripPanel] = [:]
    private var latest: [ScreenTabs] = []
    private var screenObserver: NSObjectProtocol?
    // Per screen, the fit seen on the last check and the last one warned about.
    private var lastFit: [Int: BarFit] = [:]
    private var reportedFit: [Int: BarFit] = [:]

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil,
            queue: .main
        ) { [weak self] _ in self?.rebuild() }
        rebuild()
    }

    func show(_ screens: [ScreenTabs]) {
        let screensChanged = panels.count != NSScreen.screens.count
        // Most refreshes change nothing on screen, and a redraw costs a few ms of main thread.
        guard screensChanged || screens != latest else { return }
        latest = screens
        if screensChanged { rebuild() } else { apply() }
    }

    // Warns when the windows under a bar do not start at its bottom edge. A fit counts only
    // once two checks in a row agree: windows pass over the bar for a moment while AeroSpace
    // lays out a display change.
    func checkFit(of windows: [Window], onScreen: [OnScreenWindow]) {
        guard let primaryTop = NSScreen.screens.first?.frame.maxY else { return }
        let frames = Dictionary(
            onScreen.map { ($0.id, $0.frame) }, uniquingKeysWith: { first, _ in first })
        for (screenNumber, panel) in panels {
            let tops = windows.filter { window in
                window.screenNumber == screenNumber && window.layout != .floating
                    && !window.isFullscreen
            }.compactMap { frames[$0.id]?.minY }
            // CoreGraphics measures y down from the top of the primary screen.
            let barBottom = primaryTop - panel.frame.minY
            guard let fit = BarFit.check(barBottom: barBottom, windowTops: tops) else { continue }
            defer { lastFit[screenNumber] = fit }
            guard fit == lastFit[screenNumber], fit != reportedFit[screenNumber] else { continue }
            reportedFit[screenNumber] = fit
            if let advice = fit.advice(screenNumber: screenNumber) { Log.warning(advice) }
        }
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
            panel.show(latest.first { $0.screenNumber == screenNumber })
        }
    }
}
