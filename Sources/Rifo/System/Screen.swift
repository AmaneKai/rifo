import CoreGraphics
import Foundation

// AeroSpace window ids are CoreGraphics window numbers, so the two can be matched directly.
enum Screen {
    private static let normalWindowLayer = 0

    static func windowOrigins() -> [WindowID: CGPoint] {
        var origins: [WindowID: CGPoint] = [:]
        for info in normalWindows() {
            guard let number = info[kCGWindowNumber as String] as? Int,
                let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsInfo)
            else { continue }
            origins[String(number)] = bounds.origin
        }
        return origins
    }

    // Front to back. AeroSpace's accordion stacks a workspace's windows in one frame, so the
    // frontmost of them is the one actually showing.
    static func windowOrder() -> [WindowID] {
        normalWindows().compactMap { info in
            (info[kCGWindowNumber as String] as? Int).map(String.init)
        }
    }

    private static func normalWindows() -> [[String: Any]] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return list.filter { $0[kCGWindowLayer as String] as? Int == normalWindowLayer }
    }
}
