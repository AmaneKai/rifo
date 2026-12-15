// AppKit rather than Foundation, for Date: see ModelStoreTests.
import AppKit
import Testing

@testable import Rifo

struct RestoreWaitTests {
    private let start = Date(timeIntervalSinceReferenceDate: 100)

    @Test func awaitsRememberedWindowsUntilFoundOrExpired() {
        var wait = RestoreWait()
        let deadline = start + 10
        wait.begin(remembering: ["1", "2"], until: deadline)
        #expect(wait.isWaiting)
        #expect(wait.remembers("1") && !wait.remembers("3"))
        #expect(wait.awaits("1", at: start, isFound: false))
        #expect(!wait.awaits("1", at: start, isFound: true))
        #expect(!wait.awaits("3", at: start, isFound: false))
    }

    @Test func awaitsAndEndIfDueAgreeAcrossTheDeadline() {
        var wait = RestoreWait()
        let deadline = start + 10
        wait.begin(remembering: ["1"], until: deadline)

        let justBefore = deadline - 0.001
        let endedBefore = wait.endIfDue(at: justBefore)
        #expect(!endedBefore)
        #expect(wait.awaits("1", at: justBefore, isFound: false))

        #expect(!wait.awaits("1", at: deadline, isFound: false))
        let endedAtDeadline = wait.endIfDue(at: deadline)
        let endedAgain = wait.endIfDue(at: deadline)
        #expect(endedAtDeadline)
        #expect(!endedAgain)
        #expect(!wait.isWaiting)
        #expect(!wait.remembers("1"))
    }

    @Test func emptyWaitNeverEnds() {
        var wait = RestoreWait()
        #expect(!wait.isWaiting)
        let endedInitial = wait.endIfDue(at: start)
        #expect(!endedInitial)
        wait.begin(remembering: [], until: start + 5)
        #expect(!wait.isWaiting)
        let endedEmpty = wait.endIfDue(at: start + 10)
        #expect(!endedEmpty)
    }
}
