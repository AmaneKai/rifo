import AppKit
import Testing

@testable import Rifo

struct TabOrderTests {
    @Test func initDeduplicatesKeepingFirstOccurrence() {
        let order = TabOrder(ids: ["a", "b", "a", "c", "b"])
        #expect(order.ids == ["a", "b", "c"])
    }

    @Test func syncDropsGoneAndInsertsNewAfterAnchorInOrder() {
        var order = TabOrder(ids: ["a", "b", "c"])
        order.sync(with: ["a", "x", "c", "y"], insertingAfter: "a")
        #expect(order.ids == ["a", "x", "y", "c"])
    }

    @Test func syncWithMissingAnchorAppendsNewAtEnd() {
        var order = TabOrder(ids: ["a", "b"])
        order.sync(with: ["a", "b", "c", "d"], insertingAfter: "missing")
        #expect(order.ids == ["a", "b", "c", "d"])
    }

    @Test func insertMovesExistingIDAfterAnchor() {
        var order = TabOrder(ids: ["a", "b", "c"])
        order.insert("c", after: "a")
        #expect(order.ids == ["a", "c", "b"])
        order.insert("a", after: nil)
        #expect(order.ids == ["c", "b", "a"])
    }

    @Test func removeAllFiltersMatchingIDs() {
        var order = TabOrder(ids: ["a", "b", "c", "d"])
        order.removeAll { $0 == "b" || $0 == "d" }
        #expect(order.ids == ["a", "c"])
    }

    @Test func moveReordersForwardAndBackward() {
        var order = TabOrder(ids: ["a", "b", "c", "d"])
        order.move(["a"], past: ["b", "c"], forward: true)
        #expect(order.ids == ["b", "c", "a", "d"])
        order.move(["a", "d"], past: ["b", "c"], forward: false)
        #expect(order.ids == ["a", "d", "b", "c"])
    }

    @Test func moveDeduplicatesAndIgnoresEmptyOrOverlappingTargets() {
        var order = TabOrder(ids: ["a", "b", "c"])
        order.move([], past: ["b"], forward: true)
        #expect(order.ids == ["a", "b", "c"])
        order.move(["a", "b"], past: ["b", "c"], forward: true)
        #expect(order.ids == ["a", "b", "c"])
        order.move(["a", "a"], past: ["b"], forward: true)
        #expect(order.ids == ["b", "a", "c"])
    }

    @Test func moveAppendsWhenTargetIsMissing() {
        var order = TabOrder(ids: ["a", "b", "c"])
        order.move(["a"], past: ["missing"], forward: false)
        #expect(order.ids == ["b", "c", "a"])
    }

    @Test func codableRejectsDuplicatesAndRoundTripsValidOrder() throws {
        let valid = TabOrder(ids: ["a", "b", "c"])
        let data = try JSONEncoder().encode(valid)
        #expect(try JSONDecoder().decode(TabOrder.self, from: data) == valid)

        let duplicateJSON = #"{"ids":["a","b","a"]}"#
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(TabOrder.self, from: Data(duplicateJSON.utf8))
        }
    }
}
