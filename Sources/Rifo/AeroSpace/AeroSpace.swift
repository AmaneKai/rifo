import Foundation

// Every call blocks on the aerospace CLI, so callers stay off the main thread.
enum AeroSpace {
    private static let executablePath = "/opt/homebrew/bin/aerospace"
    private static let fieldSeparator: Character = "|"
    // Free-text fields go last: they are the only ones that can contain the separator.
    private static let windowFormat = [
        "%{window-id}", "%{window-layout}", "%{workspace-is-focused}", "%{app-bundle-id}",
        "%{app-name}",
    ].joined(separator: String(fieldSeparator))
    private static let titleFormat = ["%{window-id}", "%{window-title}"]
        .joined(separator: String(fieldSeparator))

    private enum WindowField: Int, CaseIterable {
        case id, layout, workspaceIsFocused, bundleID, app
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

    static func focusedWorkspaceTitles() -> [WindowID: String] {
        let lines = output(["list-windows", "--workspace", "focused", "--format", titleFormat])
            .split(separator: "\n")
        var titles: [WindowID: String] = [:]
        for line in lines {
            let fields = line.split(
                separator: fieldSeparator, maxSplits: 1,
                omittingEmptySubsequences: false)
            guard fields.count > 1, let id = fields.first, let title = fields.last else { continue }
            titles[String(id)] = String(title)
        }
        return titles
    }

    static func focus(_ id: WindowID) {
        run(["focus", "--window-id", id])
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
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            Log.error("cannot run \(executablePath): \(error.localizedDescription)")
            return (false, "")
        }
        // Reading before waiting keeps a full pipe from blocking the child forever.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let succeeded = process.terminationStatus == EXIT_SUCCESS
        if !succeeded, !failureExpected {
            Log.error("aerospace \(arguments.joined(separator: " ")) failed")
        }
        return (succeeded, String(decoding: data, as: UTF8.self))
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
        guard let layout = WindowLayout(rawValue: fields[WindowField.layout.rawValue]) else {
            return nil
        }
        return Window(
            id: fields[WindowField.id.rawValue],
            layout: layout,
            workspaceIsFocused: fields[WindowField.workspaceIsFocused.rawValue] == "true",
            bundleID: fields[WindowField.bundleID.rawValue],
            app: fields[WindowField.app.rawValue])
    }
}
