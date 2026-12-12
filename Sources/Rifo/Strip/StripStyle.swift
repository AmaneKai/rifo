import AppKit

enum StripStyle {
    // Tabs are laid out right below the bar, so this is also where the windows start.
    static let height: CGFloat = 36
    static let margin = NSSize(width: 6, height: 3)
    static let iconSize: CGFloat = 16
    static let modeLabelPadding: CGFloat = 10
    // Tab bars on screens without focus recede, like the menu bar on an inactive display.
    static let unfocusedAlpha: CGFloat = 0.6
}
