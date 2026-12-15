import AppKit

// One screen in the CoreGraphics coordinates that window frames use: origin at the top left
// of the primary screen, y growing downward. AppKit measures from the bottom left instead.
struct Display: Equatable {
    let id: CGDirectDisplayID
    // 1-based index into NSScreen.screens, which is how the tab bars are keyed.
    let number: Int
    let frame: CGRect
    // Below the menu bar and the bar height given, clear of the Dock: where tabs are laid out.
    let tileArea: CGRect

    static func current(barHeight: CGFloat) -> [Display] {
        let screens = NSScreen.screens
        guard let primaryHeight = screens.first?.frame.height else { return [] }
        return screens.enumerated().compactMap { index, screen in
            guard let id = screen.displayID else { return nil }
            let visible = flip(screen.visibleFrame, primaryHeight: primaryHeight)
            let band = min(max(barHeight, 0), visible.height)
            let area = visible.divided(atDistance: band, from: .minYEdge).remainder
            return Display(
                id: id, number: index + 1,
                frame: flip(screen.frame, primaryHeight: primaryHeight), tileArea: area)
        }
    }

    // Left to right, then top to bottom: the order the screen keys step through.
    static func ordered(_ displays: [Display]) -> [Display] {
        displays.sorted { lhs, rhs in
            lhs.frame.minX != rhs.frame.minX
                ? lhs.frame.minX < rhs.frame.minX : lhs.frame.minY < rhs.frame.minY
        }
    }

    // The screen holding most of a window: the one under its centre, else the nearest.
    static func containing(_ frame: CGRect, in displays: [Display]) -> Display? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        if let match = displays.first(where: { $0.frame.contains(center) }) { return match }
        return displays.min { lhs, rhs in
            distance(from: center, to: lhs.frame) < distance(from: center, to: rhs.frame)
        }
    }

    // A floating window's frame, centred on the area at the given share of its size.
    // A scale outside 0 to 1 is taken as the nearest end, so the frame never leaves the area.
    func centered(scale: CGFloat) -> CGRect {
        let scale = scale.isFinite ? min(max(scale, 0), 1) : 1
        let width = (tileArea.width * scale).rounded()
        let height = (tileArea.height * scale).rounded()
        return CGRect(
            x: tileArea.midX - width / 2, y: tileArea.midY - height / 2,
            width: width, height: height)
    }

    private static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }
}

extension NSScreen {
    private static let displayIDKey = NSDeviceDescriptionKey("NSScreenNumber")

    var displayID: CGDirectDisplayID? {
        (deviceDescription[Self.displayIDKey] as? NSNumber)
            .map { CGDirectDisplayID($0.uint32Value) }
    }
}
