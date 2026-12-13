// AppKit rather than Foundation: importing Foundation next to Testing pulls in an overlay
// module that the Command Line Tools ship without its module files.
import AppKit
import Testing

@testable import Rifo

struct ModelStoreTests {
    private func temporaryStore() -> ModelStore {
        ModelStore(path: NSTemporaryDirectory() + "rifo-test-\(UUID().uuidString)/state.json")
    }

    @Test func aModelSurvivesASaveAndALoad() throws {
        var model = TabModel()
        model.syncOrder(with: ["a", "b", "c"], insertingAfter: nil)
        _ = model.split("a", with: "b", isStacked: true)
        model.sendToScratchpad("c")
        model.place("a", on: 1)
        let store = temporaryStore()
        try store.save(model)
        #expect(store.load() == model)
        try FileManager.default.removeItem(
            atPath: (store.path as NSString).deletingLastPathComponent)
    }

    @Test func aMissingFileIsNoModel() {
        #expect(ModelStore(path: "/nonexistent/rifo/state.json").load() == nil)
    }

    // A split of one window would break the layout; the file is ignored instead.
    @Test func aDamagedFileIsNoModel() throws {
        let store = temporaryStore()
        try store.save(TabModel())
        let oneWindowSplit = #"{"ids":["a"],"isStacked":false,"ratio":0.5}"#
        let damaged =
            #"{"order":{"ids":[]},"splits":["# + oneWindowSplit + #"],"#
            + #""floating":[],"filled":[],"framesBeforeFill":{},"scratchpad":[],"screens":{}}"#
        try Data(damaged.utf8).write(to: URL(fileURLWithPath: store.path))
        #expect(store.load() == nil)
    }
}
