import Foundation

// After a restart, the windows remembered from before. Apps that are slow to answer at launch
// are retried for a few seconds, and their windows keep their places meanwhile; after the
// deadline, whatever has not come back is given up.
struct RestoreWait {
    private(set) var ids: Set<WindowID> = []
    private var deadline = Date.distantPast

    var isWaiting: Bool { !ids.isEmpty }

    mutating func begin(remembering ids: Set<WindowID>, until deadline: Date) {
        self.ids = ids
        self.deadline = deadline
    }

    func remembers(_ id: WindowID) -> Bool { ids.contains(id) }

    // A remembered window not found yet, while there is still time.
    func awaits(_ id: WindowID, at now: Date, isFound: Bool) -> Bool {
        !isFound && ids.contains(id) && now < deadline
    }

    // True once, when the wait has just run out.
    mutating func endIfDue(at now: Date) -> Bool {
        guard isWaiting, now >= deadline else { return false }
        ids = []
        return true
    }
}
