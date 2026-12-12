import Foundation

// Every call blocks until AeroSpace answers, so callers stay off the main thread.
enum AeroSpace {
    private static let requestTimeout: TimeInterval = 2
    private static let connection = AeroSpaceSocket(receiveTimeout: requestTimeout)
    // A tab, because unlike "|" it cannot appear in app names. Titles are free text and could
    // hold one, so the title goes last, where extra separators stay part of it.
    private static let fieldSeparator: Character = "\t"
    private static let windowFormat = [
        "%{window-id}", "%{window-layout}", "%{workspace-is-focused}",
        "%{workspace-is-visible}", "%{monitor-appkit-nsscreen-screens-id}",
        "%{window-is-fullscreen}", "%{app-bundle-id}", "%{app-name}", "%{window-title}",
    ].joined(separator: String(fieldSeparator))
    private enum WindowField: Int, CaseIterable {
        case id, layout, workspaceIsFocused, workspaceIsVisible, screenNumber, isFullscreen
        case bundleID, app, title
    }

    static func allWindows() -> [Window] {
        output(["list-windows", "--all", "--format", windowFormat])
            .split(separator: "\n")
            .compactMap(parseWindow)
    }

    static func focusedWindowID() -> WindowID? {
        let id = output(["list-windows", "--focused", "--format", "%{window-id}"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }

    static func focus(_ id: WindowID) {
        run(["focus", "--window-id", id])
    }

    // Fails on the first or last monitor, so callers can fall back to wrapping.
    static func focusMonitor(forward: Bool) -> Bool {
        run(["focus-monitor", forward ? "next" : "prev"], failureExpected: true).succeeded
    }

    static func flattenFocusedWorkspace() {
        run(["flatten-workspace-tree"])
    }

    static func setLayout(_ layout: WindowLayout, of id: WindowID) {
        run(["layout", "--window-id", id, layout.rawValue])
    }

    static func join(_ id: WindowID, with direction: Direction) {
        run(["join-with", "--window-id", id, direction.rawValue])
    }

    static func moveFocused(_ direction: Direction) {
        run(["move", direction.rawValue])
    }

    // Fails once the window is first in the tree, which is how callers know to stop.
    static func swapTowardFront(_ id: WindowID) -> Bool {
        run(["swap", "--window-id", id, "dfs-prev"], failureExpected: true).succeeded
    }

    @discardableResult
    private static func run(_ arguments: [String], failureExpected: Bool = false)
        -> (succeeded: Bool, output: String)
    {
        guard let answer = connection.request(arguments) else {
            Log.error("cannot reach AeroSpace for \(arguments.joined(separator: " "))")
            return (false, "")
        }
        let succeeded = answer.exitCode == EXIT_SUCCESS
        if !succeeded, !failureExpected {
            Log.error("aerospace \(arguments.joined(separator: " ")) failed")
        }
        return (succeeded, answer.stdout)
    }

    private static func output(_ arguments: [String]) -> String {
        let result = run(arguments)
        return result.succeeded ? result.output : ""
    }

    private static func parseWindow(_ line: Substring) -> Window? {
        let fieldCount = WindowField.allCases.count
        let fields = line.split(
            separator: fieldSeparator, maxSplits: fieldCount - 1,
            omittingEmptySubsequences: false
        ).map(String.init)
        guard fields.count == fieldCount else { return nil }
        let field = { (name: WindowField) in fields[name.rawValue] }
        guard let layout = WindowLayout(rawValue: field(.layout)),
            let screenNumber = Int(field(.screenNumber))
        else { return nil }
        return Window(
            id: field(.id),
            layout: layout,
            workspaceIsFocused: field(.workspaceIsFocused) == "true",
            workspaceIsVisible: field(.workspaceIsVisible) == "true",
            screenNumber: screenNumber,
            isFullscreen: field(.isFullscreen) == "true",
            bundleID: field(.bundleID),
            app: field(.app),
            title: field(.title))
    }
}
