import CoreGraphics

// How the tiled windows under a tab bar meet it. They should start exactly at its bottom edge,
// which only holds while AeroSpace's gaps.outer.top equals StripStyle.height and AeroSpace
// knows the screen's current size.
enum BarFit: Equatable {
    case fits
    // Windows reach this far up over the bar.
    case covered(points: Int)
    // This much desktop shows between the bar and the windows.
    case gap(points: Int)

    // Apps such as terminals round their size to whole cells, but never their top edge, so
    // anything past a point is a real misfit.
    private static let tolerance: CGFloat = 1

    // Both in CoreGraphics coordinates, where y grows downward. Nil without windows to judge.
    static func check(barBottom: CGFloat, windowTops: [CGFloat]) -> BarFit? {
        guard let top = windowTops.min() else { return nil }
        let offset = top - barBottom
        if offset < -tolerance { return .covered(points: Int((-offset).rounded())) }
        if offset > tolerance { return .gap(points: Int(offset.rounded())) }
        return .fits
    }

    func advice(screenNumber: Int) -> String? {
        let height = Int(StripStyle.height)
        switch self {
        case .fits:
            return nil
        case .covered(let points):
            return "screen \(screenNumber): windows cover the tab bar by \(points) pt. "
                + "Right after a display change this is AeroSpace still using the old screen "
                + "size: restart AeroSpace. Otherwise set gaps.outer.top = \(height) "
                + "in aerospace.toml."
        case .gap(let points):
            return "screen \(screenNumber): \(points) pt of desktop shows between the tab bar "
                + "and the windows. Set gaps.outer.top = \(height) in aerospace.toml."
        }
    }
}
