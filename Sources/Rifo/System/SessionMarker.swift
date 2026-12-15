import Foundation

// A file that exists while rifo runs and is removed when it stops on purpose. Finding it at
// start means the last run crashed, or was killed outright: worth saying, because launchd
// restarts rifo at once and a crash loop otherwise just looks like things misbehaving.
struct SessionMarker {
    let path: String

    // Returns when the run that did not end cleanly had started, if there was one, and marks
    // this run. Reports unclean exit even if an existing marker is unreadable or non-UTF-8.
    func begin(at now: Date) -> String? {
        let existed = FileManager.default.fileExists(atPath: path)
        let contents = try? String(contentsOfFile: path, encoding: .utf8)
        let previous = existed ? (contents?.isEmpty == false ? contents : "unknown time") : nil
        try? FileManager.default.createDirectory(
            atPath: (path as NSString).deletingLastPathComponent,
            withIntermediateDirectories: true)
        let started = ISO8601DateFormatter().string(from: now)
        try? started.write(toFile: path, atomically: true, encoding: .utf8)
        return previous
    }

    func end() {
        try? FileManager.default.removeItem(atPath: path)
    }
}
