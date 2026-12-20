import CoreGraphics
import Foundation

extension TabController {
    // A tab stays on its screen until moved with a key. A window seen for the first time, or
    // whose screen went away, joins the screen it is on, which macOS picks when a display goes.
    func assignScreens() {
        guard !displays.isEmpty else { return }
        let liveDisplays = Set(displays.map(\.id))
        for window in onScreen where isTabbed(window.id) {
            if let display = model.screen(of: window.id), liveDisplays.contains(display) {
                continue
            }
            model.place(window.id, on: Display.containing(window.frame, in: displays)?.id)
        }
        alignSplitScreens(liveDisplays: liveDisplays)
    }

    // A tab's screen is the one it was given; a floating window's is the one it is on.
    func displayOf(_ id: WindowID) -> Display? {
        if isTabbed(id), let display = displays.first(where: { $0.id == model.screen(of: id) }) {
            return display
        }
        if model.isFloating(id), let hint = pendingFloatingDisplay[id], Date() < hint.until,
            let display = displays.first(where: { $0.id == hint.display })
        {
            return display
        }
        guard let frame = onScreen.first(where: { $0.id == id })?.frame else { return nil }
        return Display.containing(frame, in: displays)
    }

    // Every present tab fills its screen's tab area: a split shares it, and a filled window
    // takes it whole. Floating windows are left where they are, unless filled.
    func applyLayout() {
        let now = Date()
        var needsRecheck = false
        var laidOut: Set<WindowID> = []
        // A window held by the mouse is being dragged or resized: it is judged once let go.
        if isMouseDown() {
            placement.keepAttempts(for: [])
            return scheduleRecheck()
        }
        for window in onScreen {
            guard let entry = windows[window.id], !fullScreenIDs.contains(window.id),
                let target = target(for: window.id)
            else { continue }
            laidOut.insert(window.id)
            guard placement.needsMove(window.id, to: target, from: window.frame, at: now)
            else { continue }
            Log.debug("move window \(window.id) from \(window.frame) to \(target)")
            entry.window.setFrame(target)
            needsRecheck = true
        }
        placement.keepAttempts(for: laidOut)
        if needsRecheck || placement.hasPendingAttempt { scheduleRecheck() }
    }

    // An app that ignores a move sends no event, so rifo looks again itself.
    private func scheduleRecheck() {
        guard !recheckPending else { return }
        recheckPending = true
        let delay = Placement.settleTime + Config.refreshDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.recheckPending = false
            self?.refresh()
        }
    }

    // Every tab shares one frame and relies on z-order, so focusing one half of a split leaves
    // the other half behind whatever was on top before. Focusing the other half first brings
    // the whole split forward; raisedSplit stops the focus changes this causes from
    // triggering it again.
    func raiseFocusedSplit() {
        // Focus on no window, as for a moment under Spotlight, changes nothing.
        guard let focusedID = focused else { return }
        // A zoomed half covers the other, which then has no need to come forward.
        guard !model.isFilled(focusedID), let display = displayOf(focusedID),
            let split = model.split(containing: focusedID), isWhole(split, on: display.id)
        else {
            raisedSplit = []
            return
        }
        guard Set(split.ids) != raisedSplit else { return }
        raisedSplit = Set(split.ids)
        for id in split.ids where id != focusedID { windows[id]?.window.focus() }
        windows[focusedID]?.window.focus()
        focus.requested(focusedID, trustedUntil: Date() + Config.focusSettleTime)
    }

    private func target(for id: WindowID) -> CGRect? {
        guard windows.contains(id), let display = displayOf(id) else { return nil }
        let area = display.tileArea
        if model.isFilled(id) { return area }
        guard isTabbed(id) else { return nil }
        guard let split = model.split(containing: id), isWhole(split, on: display.id) else {
            return area
        }
        return split.frame(of: id, in: area)
    }

    // Both halves showing on the same screen; otherwise each fills the area on its own.
    func isWhole(_ split: Split, on display: CGDirectDisplayID) -> Bool {
        split.ids.allSatisfy { isPresent($0) && model.screen(of: $0) == display }
    }

    private func alignSplitScreens(liveDisplays: Set<CGDirectDisplayID>) {
        for split in model.splits {
            guard let target = liveScreen(for: split, liveDisplays: liveDisplays) else { continue }
            for id in split.ids where model.screen(of: id) != target {
                model.place(id, on: target)
            }
        }
    }

    // The focused half decides, then a half that is showing, then either.
    private func liveScreen(
        for split: Split, liveDisplays: Set<CGDirectDisplayID>
    ) -> CGDirectDisplayID? {
        let preferred = split.ids.filter { $0 == focused } + split.ids.filter(isPresent)
        let candidates = preferred + split.ids
        return candidates.compactMap(model.screen).first(where: liveDisplays.contains)
    }
}
