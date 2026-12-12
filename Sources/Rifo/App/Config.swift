import Foundation

enum Config {
    static let notificationPrefix = "dev.rifo."
    static let lockPath = NSHomeDirectory() + "/.cache/rifo.lock"
    static let lockFileMode: mode_t = 0o644
    static let logPath = NSHomeDirectory() + "/Library/Logs/rifo.log"
    // One display frame: long enough to fold the burst of events one key press causes into a
    // single redraw, short enough that the strip still updates on the next frame.
    static let refreshDelay: TimeInterval = 1.0 / 60
    static let maxSubtitleLength = 48
    static let pickerIconSize: CGFloat = 20
    static let pickerShortcutCount = 9
}
