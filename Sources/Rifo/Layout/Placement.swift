import CoreGraphics

// Decides when a window needs moving to where its tab puts it. Some apps refuse an exact
// size, such as terminals that round to whole character cells, and asking them again would
// loop forever; a window dragged away is still put back.
struct Placement {
    static let tolerance: CGFloat = 2

    private struct Refusal {
        let target: CGRect
        let actual: CGRect
    }

    // Targets set since the window last matched, so a second miss counts as a refusal.
    private var attempted: [WindowID: CGRect] = [:]
    private var refusals: [WindowID: Refusal] = [:]

    mutating func needsMove(_ id: WindowID, to target: CGRect, from actual: CGRect) -> Bool {
        if Self.matches(actual, target) {
            attempted[id] = nil
            refusals[id] = nil
            return false
        }
        if let refusal = refusals[id], refusal.target == target,
            Self.matches(refusal.actual, actual)
        {
            return false
        }
        if attempted[id] == target {
            refusals[id] = Refusal(target: target, actual: actual)
            attempted[id] = nil
            return false
        }
        attempted[id] = target
        return true
    }

    mutating func forget(_ id: WindowID) {
        attempted[id] = nil
        refusals[id] = nil
    }

    static func matches(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) <= tolerance && abs(lhs.minY - rhs.minY) <= tolerance
            && abs(lhs.width - rhs.width) <= tolerance
            && abs(lhs.height - rhs.height) <= tolerance
    }
}
