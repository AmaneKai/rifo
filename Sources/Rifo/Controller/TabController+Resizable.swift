import Foundation

// Fixed-size windows float, but an app that is busy, as many are at login, may not say whether
// its window is one. Until it does, the window is left where it is and the app asked again.
extension TabController {
    func adoptBySize(_ window: AXWindow, at now: Date) {
        let answer = isResizable(window)
        Log.debug("window \(window.id) resizable=\(answer.map(String.init) ?? "no answer")")
        if answer == nil { undecidedSizes[window.id] = now + Config.sizeAnswerTime }
        model.adopt(window.id, floats: answer == false)
    }

    // A window whose app never answers in time stays a tab, as most windows are.
    func decideSizes(at now: Date) {
        for (id, deadline) in undecidedSizes {
            // Closed, or floated by hand in the meantime.
            guard isTabbed(id), let entry = windows[id] else {
                undecidedSizes[id] = nil
                continue
            }
            let answer = isResizable(entry.window)
            guard answer != nil || now >= deadline else { continue }
            undecidedSizes[id] = nil
            if answer == false { model.float(id) }
        }
        if !undecidedSizes.isEmpty { scheduleRecheck() }
    }
}
