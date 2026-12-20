import Foundation

// Keeps the TabModel across rifo's own restarts, such as a reinstall. Windows keep their ids
// until they close, so the saved ids match them up again. Ids start over at each boot and
// login, so the file records which one it was written in and is ignored in any other.
struct ModelStore {
    private struct Saved: Codable {
        let session: String
        let model: TabModel
    }

    let path: String
    let session: String

    // Nil when there is no file, it cannot be read as a model, such as one damaged or from an
    // older rifo, or it is from another session: starting fresh is always safe.
    func load() -> TabModel? {
        let size = try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int
        guard let size, size <= Config.maxStateSize,
            let data = FileManager.default.contents(atPath: path),
            let saved = try? JSONDecoder().decode(Saved.self, from: data),
            saved.session == session
        else { return nil }
        return saved.model
    }

    // Atomic, so a failure part way leaves the previous file whole.
    func save(_ model: TabModel) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let saved = Saved(session: session, model: model)
        try JSONEncoder().encode(saved).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }
}
