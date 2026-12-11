import Foundation

enum Config {
    static let notificationPrefix = "dev.rifo."
    static let lockPath = NSHomeDirectory() + "/.cache/rifo.lock"
    static let lockFileMode: mode_t = 0o644
    // Short enough to batch the burst of events one key press causes into a single redraw.
    static let refreshDelay: TimeInterval = 0.05
    static let maxSubtitleLength = 48
    static let pickerIconSize: CGFloat = 20
    static let pickerShortcutCount = 9
}
