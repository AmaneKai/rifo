import AppKit

// Main thread only: the cache is not synchronised.
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(for bundleID: String) -> NSImage? {
        if let cached = cache[bundleID] { return cached }
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let icon = workspace.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }
}
