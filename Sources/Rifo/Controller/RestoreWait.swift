import Foundation

// After a restart, the windows remembered from before and not found yet. Apps that are slow to
// answer at launch are retried for a few seconds. After the deadline, only windows that still
// exist are kept waiting: one on another space cannot be found until that space shows.
struct RestoreWait {
    private(set) var ids: Set<WindowID> = []
    private var deadline = Date.distantPast

    var isWaiting: Bool { !ids.isEmpty }

    mutating func begin(remembering ids: Set<WindowID>, until deadline: Date) {
        self.ids = ids
        self.deadline = deadline
    }

    func remembers(_ id: WindowID) -> Bool { ids.contains(id) }

    // It keeps its place until then.
    func awaits(_ id: WindowID, isFound: Bool) -> Bool {
        !isFound && ids.contains(id)
    }

    mutating func found(_ id: WindowID) {
        ids.remove(id)
    }

    // Past the deadline, gives up on the windows that no longer exist and returns them.
    // `existing` is asked only then, and nil means it is not known.
    mutating func giveUp(at now: Date, existing: () -> Set<WindowID>?) -> Set<WindowID> {
        guard isWaiting, now >= deadline, let existing = existing() else { return [] }
        let gone = ids.subtracting(existing)
        ids.subtract(gone)
        return gone
    }
}
