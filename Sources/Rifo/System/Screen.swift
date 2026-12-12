import CoreGraphics
import Foundation

// One on-screen window as the window server sees it. CoreGraphics coordinates: the origin is
// the top-left of the primary screen and y grows downward.
struct OnScreenWindow: Equatable {
    let id: WindowID
    let frame: CGRect
}

// AeroSpace window ids are CoreGraphics window numbers, so the two can be matched directly.
enum Screen {
    private static let normalWindowLayer = 0

    static func windowOrigins() -> [WindowID: CGPoint] {
        Dictionary(
            windows().map { ($0.id, $0.frame.origin) }, uniquingKeysWith: { first, _ in first })
    }

    // Front to back. AeroSpace's accordion stacks a workspace's windows in one frame, so the
    // frontmost of them is the one actually showing.
    static func windows() -> [OnScreenWindow] {
        normalWindows().compactMap { info in
            guard let number = info[kCGWindowNumber as String] as? Int,
                let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsInfo)
            else { return nil }
            return OnScreenWindow(id: String(number), frame: bounds)
        }
    }

    private static func normalWindows() -> [[String: Any]] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return list.filter { $0[kCGWindowLayer as String] as? Int == normalWindowLayer }
    }
}
