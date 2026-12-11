import Foundation

enum Command: String, CaseIterable {
    case refresh, next, prev, recent
    case moveNext = "move-next"
    case movePrev = "move-prev"
    case splitSideBySide = "split-side-by-side"
    case splitStacked = "split-stacked"

    var offset: Int {
        switch self {
        case .next, .moveNext: 1
        case .prev, .movePrev: -1
        case .refresh, .recent, .splitSideBySide, .splitStacked: 0
        }
    }

    var splitLayout: WindowLayout? {
        switch self {
        case .splitSideBySide: .hTiles
        case .splitStacked: .vTiles
        default: nil
        }
    }

    var movesWindow: Bool { self == .moveNext || self == .movePrev }

    var notificationName: Notification.Name {
        Notification.Name(Config.notificationPrefix + rawValue)
    }
}
