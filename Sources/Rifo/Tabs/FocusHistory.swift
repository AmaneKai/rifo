import Foundation

// Which window has focus, which had it before, for ⌥Tab, and a window rifo has just focused.
// Apps take a moment to come forward, and until then macOS still reports the old focus, which
// would flick the bar back for a frame; a window rifo focused is trusted until `until`.
struct FocusHistory {
    private struct Request {
        let id: WindowID
        let until: Date
        // What to go back to if the focus never gets there.
        var last: WindowID?
        var previous: WindowID?
    }

    private(set) var current: WindowID?
    // The last window to hold focus, which stays when focus goes to no window at all.
    private(set) var last: WindowID?
    // The window focused before `last`: where ⌥Tab goes.
    private(set) var previous: WindowID?
    private var request: Request?

    mutating func requested(_ id: WindowID, trustedUntil until: Date) {
        request = Request(
            id: id, until: until, last: request.map(\.last) ?? last,
            previous: request.map(\.previous) ?? previous)
        settle(on: id)
    }

    // Rifo focused a window and macOS has not reported it since.
    var isUnconfirmed: Bool { request != nil }

    // A window rifo focused is still on its way to the front.
    func isSettling(at now: Date) -> Bool {
        request.map { now < $0.until } ?? false
    }

    // What macOS reports now. `exists` says whether a window is still there.
    mutating func reported(_ id: WindowID?, at now: Date, exists: (WindowID) -> Bool) {
        if let request, id != request.id {
            let isThere = exists(request.id)
            if isThere, now < request.until {
                current = request.id
                return
            }
            last = request.last
            previous = request.previous
            if !isThere { forget(request.id) }
        }
        request = nil
        settle(on: id)
    }

    // A window that closed can no longer be gone back to.
    mutating func forget(_ id: WindowID) {
        // It never got the focus it was asked for, so what was there before still stands.
        if let request, request.id == id {
            last = request.last
            previous = request.previous
            self.request = nil
        }
        if request?.last == id { request?.last = nil }
        if request?.previous == id { request?.previous = nil }
        if current == id { current = nil }
        if last == id { last = nil }
        if previous == id { previous = nil }
    }

    private mutating func settle(on id: WindowID?) {
        current = id
        guard let id, id != last else { return }
        if let last {
            previous = last
        } else if previous == id {
            previous = nil
        }
        last = id
    }
}
