import AppKit

// Main thread only: the cache is not synchronised.
enum AppIcons {
    private struct SizeKey: Hashable {
        let bundleID: String
        let size: CGFloat
    }

    private static var baseCache: [String: NSImage?] = [:]
    private static var sizedCache: [SizeKey: NSImage] = [:]

    // Pre-sized per (bundleID, size) so callers never mutate a shared image or copy repeatedly.
    static func icon(for bundleID: String, size: CGFloat) -> NSImage? {
        guard !bundleID.isEmpty, size > 0, size.isFinite else { return nil }
        let key = SizeKey(bundleID: bundleID, size: size)
        if let cached = sizedCache[key] { return cached }
        guard let copy = icon(for: bundleID)?.copy() as? NSImage else { return nil }
        copy.size = NSSize(width: size, height: size)
        sizedCache[key] = copy
        return copy
    }

    private static func icon(for bundleID: String) -> NSImage? {
        if let cached = baseCache[bundleID] { return cached }
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
            baseCache.updateValue(nil, forKey: bundleID)
            return nil
        }
        let icon = workspace.icon(forFile: url.path)
        baseCache[bundleID] = icon
        return icon
    }
}
