import AppKit

// `rifo debug-log` and `rifo dump`. They only read, so looking at a problem never changes it.
// Window titles are left out of both: they can hold private text.
extension TabController {
    // Remembered, so tracing stays on through the crash or restart being chased.
    func restoreLogLevel() {
        Log.isVerbose = UserDefaults.standard.bool(forKey: Config.verboseLogKey)
    }

    func toggleDebugLog() {
        Log.isVerbose.toggle()
        UserDefaults.standard.set(Log.isVerbose, forKey: Config.verboseLogKey)
        Log.info("debug log \(Log.isVerbose ? "on" : "off")")
    }

    // Everything rifo currently believes, to compare with what is on screen.
    func dumpState() {
        Log.info("=== dump ===")
        Log.info("focused=\(focused ?? "none") previous=\(focus.previous ?? "none")")
        Log.info("resizeMode=\(resizeMode) focusedDisplay=\(describe(focusedDisplay))")
        for display in displays {
            Log.info("screen \(display.number) id=\(display.id) tileArea=\(display.tileArea)")
        }
        Log.info("order=\(model.order.ids) scratchpad=\(model.scratchpad)")
        for split in model.splits {
            Log.info("split \(split.ids) stacked=\(split.isStacked) ratio=\(split.ratio)")
        }
        Self.sortedWindowIDs(windows.ids).forEach(dumpWindow)
        Log.info("=== end of dump ===")
    }

    private func dumpWindow(_ id: WindowID) {
        guard let entry = windows[id] else { return }
        let frame = onScreen.first { $0.id == id }?.frame
        let flags = [
            model.isFloating(id) ? "floating" : "tabbed",
            model.isFilled(id) ? "filled" : nil,
            isPresent(id) ? "present" : "not on screen",
        ].compactMap { $0 }.joined(separator: ",")
        Log.info(
            "window \(id) \(entry.bundleID) [\(flags)] "
                + "screen=\(describe(model.screen(of: id))) frame=\(frame.map { "\($0)" } ?? "-")")
    }

    private func describe(_ display: CGDirectDisplayID?) -> String {
        display.map(String.init) ?? "none"
    }
}
