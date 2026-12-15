import AppKit
import Testing

@testable import Rifo

struct SupportCommandTests {
    @Test func commandTabIndexMapsTabsOneThroughNine() {
        let tabs: [Command] = [
            .tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9,
        ]
        for (expected, command) in tabs.enumerated() {
            #expect(command.tabIndex == expected)
        }
        #expect(Command.next.tabIndex == nil)
        #expect(Command.close.tabIndex == nil)
    }

    @Test func commandOffsetsAndFlags() {
        #expect(Command.next.offset == 1)
        #expect(Command.moveNext.offset == 1)
        #expect(Command.screenNext.offset == 1)
        #expect(Command.moveToScreenNext.offset == 1)
        #expect(Command.prev.offset == -1)
        #expect(Command.movePrev.offset == -1)
        #expect(Command.screenPrev.offset == -1)
        #expect(Command.moveToScreenPrev.offset == -1)
        #expect(Command.close.offset == 0)

        #expect(Command.splitSideBySide.splitIsStacked == false)
        #expect(Command.splitStacked.splitIsStacked == true)
        #expect(Command.next.splitIsStacked == nil)

        #expect(Command.moveNext.movesWindow)
        #expect(Command.movePrev.movesWindow)
        #expect(!Command.next.movesWindow)
    }

    @Test func commandResizeChangesAndNotificationNames() {
        #expect(Command.resizeWider.resizeChange?.width == 1)
        #expect(Command.resizeWider.resizeChange?.height == 0)
        #expect(Command.resizeNarrower.resizeChange?.width == -1)
        #expect(Command.resizeTaller.resizeChange?.height == 1)
        #expect(Command.resizeShorter.resizeChange?.height == -1)
        #expect(Command.resize.resizeChange == nil)
        #expect(
            Command.reloadConfig.notificationName
                == Notification.Name(Config.notificationPrefix + "reload-config"))
    }

    @Test func stringTruncatedRespectsLimits() {
        #expect("hello".truncated(to: 0) == "")
        #expect("hello".truncated(to: -3) == "")
        #expect("hello".truncated(to: 1) == "…")
        #expect("hello".truncated(to: 5) == "hello")
        #expect("hello".truncated(to: 10) == "hello")
        #expect("hello world".truncated(to: 5) == "hell…")
    }

    @Test func arrayElementWrappingHandlesEmptyAndNegativeIndices() {
        let empty: [Int] = []
        #expect(empty.element(wrapping: 0) == nil)
        #expect(empty.element(wrapping: -1) == nil)

        let items = ["a", "b", "c"]
        #expect(items.element(wrapping: 0) == "a")
        #expect(items.element(wrapping: 3) == "a")
        #expect(items.element(wrapping: -1) == "c")
        #expect(items.element(wrapping: -4) == "c")
        #expect(items.element(wrapping: 5) == "c")
    }

    @Test func loginSessionFallbackChain() {
        #expect(
            LoginSession.id(
                bootID: "boot",
                session: [
                    "CGSSessionUniqueSessionUUID": "uuid-1",
                    "kCGSSessionAuditIDKey": 42,
                    kCGSessionConsoleSetKey as String: 7,
                ],
                uid: 501) == "boot/uuid-1")
        #expect(
            LoginSession.id(
                bootID: "boot",
                session: ["kCGSSessionAuditIDKey": 42, kCGSessionConsoleSetKey as String: 7],
                uid: 501) == "boot/audit:42")
        #expect(
            LoginSession.id(
                bootID: "boot",
                session: [kCGSessionConsoleSetKey as String: 7],
                uid: 501) == "boot/console:7")
        #expect(LoginSession.id(bootID: "boot", session: nil, uid: 501) == "boot/uid:501")
    }
}
