import CoreGraphics
import Foundation

enum Screen {
    private static let normalWindowLayer = 0

    // AeroSpace window ids are CoreGraphics window numbers, so the two can be matched directly.
    static func windowOrigins() -> [WindowID: CGPoint] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else { return [:] }
        var origins: [WindowID: CGPoint] = [:]
        for info in list where info[kCGWindowLayer as String] as? Int == normalWindowLayer {
            guard let number = info[kCGWindowNumber as String] as? Int,
                let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
                let bounds = CGRect(dictionaryRepresentation: boundsInfo)
            else { continue }
            origins[String(number)] = bounds.origin
        }
        return origins
    }
}
