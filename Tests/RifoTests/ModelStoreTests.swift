// AppKit rather than Foundation: importing Foundation next to Testing pulls in an overlay
// module that the Command Line Tools ship without its module files.
import AppKit
import Testing

@testable import Rifo

struct ModelStoreTests {
    private let session = "this login"

    private func temporaryStore() -> ModelStore {
        let path = NSTemporaryDirectory() + "rifo-test-\(UUID().uuidString)/state.json"
        return ModelStore(path: path, session: session)
    }

    private func remove(_ store: ModelStore) throws {
        try FileManager.default.removeItem(
            atPath: (store.path as NSString).deletingLastPathComponent)
    }

    @Test func aModelSurvivesASaveAndALoad() throws {
        var model = TabModel()
        model.syncOrder(with: ["a", "b", "c"], insertingAfter: nil)
        _ = model.split("a", with: "b", isStacked: true)
        model.sendToScratchpad("c")
        model.adopt("f", floats: true)
        model.fill("f", returningTo: CGRect(x: 10, y: 20, width: 300, height: 200))
        model.place("a", on: 1)
        #expect(!model.order.ids.contains("c"))
        let store = temporaryStore()
        try store.save(model)
        #expect(store.load() == model)
        try remove(store)
    }

    // Window ids start over at each boot and login.
    @Test func aModelFromAnotherSessionIsIgnored() throws {
        let store = temporaryStore()
        try store.save(TabModel())
        #expect(ModelStore(path: store.path, session: "another login").load() == nil)
        try remove(store)
    }

    @Test func aMissingFileIsNoModel() {
        let store = ModelStore(path: "/nonexistent/rifo/state.json", session: session)
        #expect(store.load() == nil)
    }

    // Damaged files and invariant violations are ignored instead of crashing layout.
    @Test func aDamagedFileIsNoModel() throws {
        let split = #"{"ids":["a"],"isStacked":false,"ratio":0.5}"#
        let cases = [
            "not json",
            makeSaved(splits: split),
            makeSaved(order: #"["a","a"]"#),
            makeSaved(
                splits: #"{"ids":["a","b"],"isStacked":false,"ratio":0.5},"#
                    + #"{"ids":["b","c"],"isStacked":false,"ratio":0.5}"#),
            makeSaved(
                splits: #"{"ids":["a","b"],"isStacked":false,"ratio":0.5}"#,
                floating: #"["a"]"#),
            makeSaved(floating: #"["a"]"#, scratchpad: #"["a","a"]"#),
            makeSaved(scratchpad: #"["a"]"#),
            makeSaved(
                filled: #"["a"]"#,
                framesBeforeFill: #"{"a":[[0,0],[100,100]]}"#),
            makeSaved(
                floating: #"["a"]"#,
                framesBeforeFill: #"{"a":[[0,0],[100,100]]}"#),
            makeSaved(order: #"["a"]"#, floating: #"["a"]"#),
        ]
        let store = temporaryStore()
        try store.save(TabModel())
        for content in cases {
            try Data(content.utf8).write(to: URL(fileURLWithPath: store.path))
            #expect(store.load() == nil)
        }
        try remove(store)
    }

    @Test func decodingRejectsFloatingWindowInOrder() {
        let json =
            #"{"order":{"ids":["a"]},"splits":[],"floating":["a"],"filled":[],"#
            + #""framesBeforeFill":{},"scratchpad":[],"screens":{}}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(TabModel.self, from: Data(json.utf8))
        }
    }

    private func makeSaved(
        order: String = "[]",
        splits: String = "",
        floating: String = "[]",
        filled: String = "[]",
        framesBeforeFill: String = "{}",
        scratchpad: String = "[]"
    ) -> String {
        let model =
            #"{"order":{"ids":"# + order + #"},"splits":["# + splits + #"],"floating":"#
            + floating + #","filled":"# + filled + #","framesBeforeFill":"# + framesBeforeFill
            + #","scratchpad":"# + scratchpad + #","screens":{}}"#
        return #"{"session":"this login","model":"# + model + "}"
    }
}
