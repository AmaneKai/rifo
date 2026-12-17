import CoreGraphics
import Foundation

// Decides when a window needs moving to where its tab puts it. Some apps refuse an exact
// size, such as terminals that round to whole character cells, and asking them again would
// loop forever; a window dragged away is still put back. Apps also take a while to move, so a
// window is only judged to refuse after it has had time, and been asked twice.
struct Placement {
    static let tolerance: CGFloat = 2
    // How long a window has to reach a frame before it is asked again.
    static let settleTime: TimeInterval = 0.5
    static let maxAttempts = 2

    private struct Attempt {
        let target: CGRect
        let at: Date
        let count: Int
    }

    private struct Refusal {
        let target: CGRect
        let actual: CGRect
    }

    // Moves asked for since the window last matched.
    private var attempts: [WindowID: Attempt] = [:]
    private var refusals: [WindowID: Refusal] = [:]

    var hasPendingAttempt: Bool { !attempts.isEmpty }

    // True to move the window now. After a true, look again once `settleTime` has passed: an
    // app that ignored the move reports nothing that would bring another look.
    mutating func needsMove(
        _ id: WindowID, to target: CGRect, from actual: CGRect, at now: Date
    ) -> Bool {
        if Self.matches(actual, target) {
            forget(id)
            return false
        }
        if let refusal = refusals[id], refusal.target == target,
            Self.matches(refusal.actual, actual)
        {
            return false
        }
        guard let attempt = attempts[id], attempt.target == target else {
            return ask(id, target, count: 1, at: now)
        }
        guard now.timeIntervalSince(attempt.at) >= Self.settleTime else { return false }
        guard attempt.count < Self.maxAttempts else {
            refusals[id] = Refusal(target: target, actual: actual)
            attempts[id] = nil
            return false
        }
        return ask(id, target, count: attempt.count + 1, at: now)
    }

    // Moves asked of windows no longer being laid out, such as one minimised part way, are
    // dropped: nothing would ever settle them. Refusals are kept for when they come back.
    mutating func keepAttempts(for ids: Set<WindowID>) {
        attempts = attempts.filter { ids.contains($0.key) }
    }

    mutating func forget(_ id: WindowID) {
        attempts[id] = nil
        refusals[id] = nil
    }

    static func matches(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) <= tolerance && abs(lhs.minY - rhs.minY) <= tolerance
            && abs(lhs.width - rhs.width) <= tolerance
            && abs(lhs.height - rhs.height) <= tolerance
    }

    private mutating func ask(_ id: WindowID, _ target: CGRect, count: Int, at now: Date) -> Bool {
        attempts[id] = Attempt(target: target, at: now, count: count)
        refusals[id] = nil
        return true
    }
}
