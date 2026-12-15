import AppKit

// The windows rifo follows right now, each with the app it belongs to and what its tab shows.
struct WindowRegistry {
    struct Entry {
        let window: AXWindow
        let bundleID: String
        let app: String
        fileprivate(set) var title: String
    }

    private var entries: [WindowID: Entry] = [:]

    var ids: Dictionary<WindowID, Entry>.Keys { entries.keys }

    subscript(id: WindowID) -> Entry? { entries[id] }

    func contains(_ id: WindowID) -> Bool { entries[id] != nil }

    // A tab's view of the window, on the given screen.
    func tabWindow(_ id: WindowID, screenNumber: Int) -> Window? {
        guard let entry = entries[id] else { return nil }
        return Window(
            id: id, bundleID: entry.bundleID, app: entry.app, title: entry.title,
            screenNumber: screenNumber)
    }

    mutating func add(_ window: AXWindow, bundleID: String, app: String, title: String) {
        entries[window.id] = Entry(
            window: window, bundleID: bundleID, app: app, title: title)
    }

    mutating func add(_ window: AXWindow, of app: NSRunningApplication) {
        let bundleID = app.bundleIdentifier ?? ""
        add(window, bundleID: bundleID, app: app.localizedName ?? bundleID, title: window.title)
    }

    mutating func remove(_ id: WindowID) {
        entries[id] = nil
    }

    // Titles change as people work, such as a browser's on every page, so tabs read them again.
    // Transient AX failures return nil and must not wipe the cached title.
    mutating func refreshTitle(of id: WindowID) {
        refreshTitle(of: id) { $0.axTitle }
    }

    mutating func refreshTitle(of id: WindowID, titleOf: (AXWindow) -> String?) {
        guard let entry = entries[id], let title = titleOf(entry.window) else { return }
        entries[id]?.title = title
    }
}
