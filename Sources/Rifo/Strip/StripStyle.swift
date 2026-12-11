import AppKit

enum StripStyle {
    // AeroSpace's gaps.outer.top must equal this, so windows start right below the strip.
    static let height: CGFloat = 36
    static let margin = NSSize(width: 6, height: 3)
    static let iconSize: CGFloat = 16
    static let splitSeparator = " │ "
    // Strips on screens without focus recede, like the menu bar on an inactive display.
    static let unfocusedAlpha: CGFloat = 0.6
}
