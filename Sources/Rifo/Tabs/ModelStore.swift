import Foundation

// Keeps the TabModel across rifo's own restarts, such as a reinstall. Windows keep their ids
// until they close, so the saved ids match them up again; after a reboot every id is new and
// nothing matches.
struct ModelStore {
    let path: String

    // Nil when there is no file or it cannot be read as a model, such as one damaged or from
    // an older rifo: starting fresh is always safe.
    func load() -> TabModel? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONDecoder().decode(TabModel.self, from: data)
    }

    // Atomic, so a failure part way leaves the previous file whole.
    func save(_ model: TabModel) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(model).write(to: url, options: .atomic)
    }
}
