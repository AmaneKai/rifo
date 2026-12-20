import CoreGraphics
import Foundation

// One on-screen window as the window server sees it. CoreGraphics coordinates: the origin is
// the top-left of the primary screen and y grows downward.
struct OnScreenWindow: Equatable {
    let id: WindowID
    let frame: CGRect
}

// The window server's list: cheap, covers every app at once, and needs no permission. It holds
// exactly the windows on the current space that are not minimised and whose app is not
// hidden, including windows covered by others.
enum WindowServer {
    private static let normalWindowLayer = 0

    // Every window that exists, on any space, minimised or hidden; nil when the list cannot
    // be read, which must not be taken to mean there are none.
    static func allIDs() -> Set<WindowID>? {
        let options: CGWindowListOption = [.excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
            !list.isEmpty
        else { return nil }
        return Set(list.compactMap { ($0[kCGWindowNumber as String] as? Int).map(String.init) })
    }

    // Front to back. Every tab on a screen shares one frame, so the frontmost of them is the
    // one actually showing.
    static func windows() -> [OnScreenWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return list.compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == normalWindowLayer,
                let number = info[kCGWindowNumber as String] as? Int, number > 0,
                let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsInfo)
            else { return nil }
            return OnScreenWindow(id: String(number), frame: bounds)
        }
    }
}
