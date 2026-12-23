import Foundation

// Everything a key or `rifo <command>` can ask for. The raw values are the command-line names.
enum Command: String, CaseIterable {
    case refresh, next, prev, recent
    case moveNext = "move-next"
    case movePrev = "move-prev"
    case splitSideBySide = "split-side-by-side"
    case splitStacked = "split-stacked"
    case newTerminal = "new-terminal"
    case close
    case toggleFloat = "toggle-float"
    case toggleZoom = "toggle-zoom"
    case screenNext = "screen-next"
    case screenPrev = "screen-prev"
    case moveToScreenNext = "move-to-screen-next"
    case moveToScreenPrev = "move-to-screen-prev"
    case tab1 = "tab-1"
    case tab2 = "tab-2"
    case tab3 = "tab-3"
    case tab4 = "tab-4"
    case tab5 = "tab-5"
    case tab6 = "tab-6"
    case tab7 = "tab-7"
    case tab8 = "tab-8"
    case tab9 = "tab-9"
    case resize
    case resizeWider = "resize-wider"
    case resizeNarrower = "resize-narrower"
    case resizeTaller = "resize-taller"
    case resizeShorter = "resize-shorter"
    case resizeDone = "resize-done"
    case scratchpad
    case moveToScratchpad = "move-to-scratchpad"
    case debugLog = "debug-log"
    case dump
    case reloadConfig = "reload-config"

    var offset: Int {
        switch self {
        case .next, .moveNext, .screenNext, .moveToScreenNext: 1
        case .prev, .movePrev, .screenPrev, .moveToScreenPrev: -1
        default: 0
        }
    }

    // Whether the split key makes a stacked split; nil for every other command.
    var splitIsStacked: Bool? {
        switch self {
        case .splitSideBySide: false
        case .splitStacked: true
        default: nil
        }
    }

    // Changes only which window has focus, so it can act before the windows are asked anything.
    var onlyMovesFocus: Bool {
        switch self {
        case .next, .prev, .recent, .screenNext, .screenPrev: true
        default: tabIndex != nil
        }
    }

    var movesWindow: Bool { self == .moveNext || self == .movePrev }

    // 0-based tab for tab-1 … tab-9.
    var tabIndex: Int? {
        let tabs: [Command] = [.tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9]
        return tabs.firstIndex(of: self)
    }

    // Which way width and height change, one step each, for the resize mode's keys.
    var resizeChange: (width: CGFloat, height: CGFloat)? {
        switch self {
        case .resizeWider: (1, 0)
        case .resizeNarrower: (-1, 0)
        case .resizeTaller: (0, 1)
        case .resizeShorter: (0, -1)
        default: nil
        }
    }
}
