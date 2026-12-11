typealias WindowID = String

// Layouts outside this set (macOS native fullscreen, minimized or hidden-app windows) are
// not part of the workspace's visible tabs, so they fail to parse and are skipped.
enum WindowLayout: String {
    case hTiles = "h_tiles"
    case vTiles = "v_tiles"
    case hAccordion = "h_accordion"
    case vAccordion = "v_accordion"
    case floating

    var isTiles: Bool { self == .hTiles || self == .vTiles }
    var isStacked: Bool { self == .vTiles || self == .vAccordion }
}

enum Direction: String {
    case left, right, up, down

    static func along(stacked: Bool, forward: Bool) -> Direction {
        switch (stacked, forward) {
        case (true, true): .down
        case (true, false): .up
        case (false, true): .right
        case (false, false): .left
        }
    }
}

struct Window {
    let id: WindowID
    let layout: WindowLayout
    let workspaceIsFocused: Bool
    let bundleID: String
    let app: String
}
